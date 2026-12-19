// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.CloudAuthRequest
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.DeviceDetails
import org.inkstead.app.library.DeviceFingerprintFormat
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.Handoff
import org.inkstead.app.library.LibraryChange
import org.inkstead.app.library.LanAdapter
import org.inkstead.app.library.LanPeer
import org.inkstead.app.library.LibraryObserver
import org.inkstead.app.library.LibrarySync
import org.inkstead.app.library.LibraryTransports
import org.inkstead.app.library.MoveServerResult
import org.inkstead.app.library.MoveSyncServerValidation
import org.inkstead.app.library.PairingOffer
import org.inkstead.app.library.PairingRequest
import org.inkstead.app.library.SyncNotice
import org.inkstead.app.library.SyncNoticeLevel
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.Transport
import org.inkstead.app.library.TransportText
import java.net.URLEncoder
import java.security.SecureRandom
import java.util.Timer
import kotlin.concurrent.schedule

/**
 * Sync for the stub core: a device that is always in step with a server it never talks to. It
 * lets the sync screens run without the native core. Nothing is sent anywhere. A pairing offer
 * is answered by a made-up device [pairingDelayMs] later (through [schedule]), which can then
 * be added or turned away; an added device only shows up in the device list.
 *
 * LAN and own cloud (M2b part 2): with LAN sync on it always sees one made-up device nearby,
 * which is then also in the device list, as the core only finds devices of the library on the
 * network. Signing in to a cloud succeeds for any redirect that carries the state it handed out. It
 * never uses the network or the platform's discovery.
 */
class StubSync(
    private val clock: () -> Long = System::currentTimeMillis,
    /** Runs the block after the delay in ms, on any thread. */
    private val schedule: (Long, () -> Unit) -> Unit = { delayMs, block -> timer.schedule(delayMs) { block() } },
) : LibrarySync, LibraryTransports {
    private var observer: LibraryObserver? = null
    private var status = SyncStatus.Off
    private var deviceName = ""
    private var platform = ""
    private var recovery: String? = null
    private var online = true
    private val settings = HashMap<String, String>()
    private val others = ArrayList<DeviceInfo>()
    private var joinedMs = 0L
    private val notices = ArrayDeque<SyncNotice>()
    private var nextNoticeId = 1L

    /** Tests: simulate an old-server deletion failure on the next move. */
    @Volatile
    var failOldServerDeleteMessage: String? = null

    /** Tests: simulate unmovable files on the next move. */
    @Volatile
    var stubUnmovableFiles: List<String> = emptyList()
    private var request: PairingRequest? = null

    /** Bumped by every offer, so an answer to an older offer is dropped. */
    private var offerRound = 0
    private var lanEnabled = true
    private var lanAdapter: LanAdapter? = null
    private val clouds = LinkedHashSet<CloudProvider>()

    /** Folder sync over WebDAV (SYN-19): the server and user, null when off. */
    private var webDav: Pair<String, String>? = null

    /** Tests: the running WebDAV sync stopped on plain http (#877). */
    @Volatile
    var webDavStoppedOnHttp = false
    private val authStates = HashMap<String, CloudProvider>()

    @Synchronized
    override fun setObserver(observer: LibraryObserver?) {
        this.observer = observer
    }

    private fun notifyStatus() {
        val o = synchronized(this) { observer }
        o?.onChange(LibraryChange(ChangeKind.Status, null))
    }

    @Synchronized
    override fun syncStatus(): SyncStatus = decorated()

    /** [status] with the transports and peers filled in. Call with the lock held. */
    private fun decorated(): SyncStatus {
        if (!status.isOn) return status
        val transports = buildList {
            if (TransportText.serverOf(status) != null && online) add(Transport.Server)
            if (lanEnabled) add(Transport.Lan)
            if (online) clouds.forEach { add(TransportText.transportOf(it)) }
            if (online && webDav != null) add(Transport.WebDav)
        }
        // What is set up, connected or not, as the core's configured_transports.
        val configured = buildList {
            if (TransportText.serverOf(status) != null) add(Transport.Server)
            if (lanEnabled) add(Transport.Lan)
            clouds.forEach { add(TransportText.transportOf(it)) }
            if (webDav != null) add(Transport.WebDav)
        }
        val nearby = if (lanEnabled) 1 else 0
        return status.copy(transports = transports, configured = configured, lanPeers = nearby, deviceCount = status.deviceCount + nearby)
    }

    override fun enableSync(serverUrl: String, deviceName: String, platform: String): SyncStatus {
        require(serverUrl.isNotBlank()) { "A server address is needed." }
        val result = synchronized(this) {
            this.deviceName = deviceName
            this.platform = platform
            if (joinedMs == 0L) joinedMs = clock()
            if (recovery == null) recovery = randomCode(12)
            status = SyncStatus(
                state = if (online) SyncState.Online else SyncState.Offline,
                server = serverUrl,
                pending = 0,
                lastSyncedMs = clock(),
                deviceCount = 1 + others.size,
                message = null,
            )
            decorated()
        }
        notifyStatus()
        return result
    }

    override fun disableSync() {
        synchronized(this) {
            status = SyncStatus.Off
            request = null
            offerRound++
            clouds.clear()
            webDav = null
        }
        notifyStatus()
    }

    override fun moveSyncServer(serverUrl: String, inviteToken: String?, deleteFromOldServer: Boolean): MoveServerResult {
        val result = synchronized(this) {
            val current = checkOn()
            val normalized = MoveSyncServerValidation.normalizedUrl(serverUrl)
                ?: throw IllegalArgumentException("Invalid server address.")
            if (StubWebDav.needsHttps(normalized)) {
                recordNoticeLocked(SyncNoticeLevel.Error, "move_failed", "Server must use HTTPS.", normalized)
                throw IllegalArgumentException("Use an https:// address.")
            }
            if (MoveSyncServerValidation.isSameServer(normalized, current.server)) {
                throw IllegalArgumentException("This is already your current sync server.")
            }
            val previous = current.server
            status = current.copy(
                state = if (online) SyncState.Online else SyncState.Offline,
                server = normalized,
                lastSyncedMs = clock(),
                message = null,
            )
            val deleteErr = if (deleteFromOldServer && previous != null) failOldServerDeleteMessage else null
            val deleted = deleteFromOldServer && previous != null && deleteErr == null
            if (deleteErr != null) {
                recordNoticeLocked(SyncNoticeLevel.Warning, "old_server_delete_failed", "Could not remove copy on old server.", deleteErr)
            } else {
                recordNoticeLocked(SyncNoticeLevel.Info, "server_moved", "Moved sync server to $normalized.", previous)
            }
            MoveServerResult(
                previousServer = previous,
                newServer = normalized,
                unmovableFiles = stubUnmovableFiles,
                oldServerDeleted = deleted,
                oldServerDeleteError = deleteErr,
                status = decorated(),
            )
        }
        notifyStatus()
        return result
    }

    override fun deleteOldSyncServer(oldServerUrl: String) {
        synchronized(this) {
            val current = checkOn()
            val normalized = MoveSyncServerValidation.normalizedUrl(oldServerUrl)
                ?: throw IllegalArgumentException("Invalid server address.")
            require(!MoveSyncServerValidation.isSameServer(normalized, current.server)) {
                "Cannot delete the active sync server."
            }
            failOldServerDeleteMessage?.let { msg ->
                recordNoticeLocked(SyncNoticeLevel.Warning, "old_server_delete_failed", "Could not remove copy on old server.", msg)
                throw IllegalStateException(msg)
            }
            recordNoticeLocked(SyncNoticeLevel.Info, "old_server_deleted", "Removed copy on old server.", normalized)
        }
        notifyStatus()
    }

    override fun pairingOffer(): PairingOffer {
        val (offer, round) = synchronized(this) {
            val server = checkOn().server.orEmpty()
            val payload = "inkstead://pair?v=1&s=" + URLEncoder.encode(server, "UTF-8") +
                "&p=" + randomCode(4).replace("-", "") + "&k=" + randomCode(8).replace("-", "") +
                "&f=" + randomCode(2).replace("-", "")
            // A new offer replaces the old one, and with it a device still waiting on it.
            request = null
            // Over the LAN only the QR code works, as in the core.
            val words = if (server.isEmpty()) emptyList() else randomWords()
            lastOfferWords = words
            PairingOffer(qrPayload = payload, code = randomCode(8), expiresMs = clock() + PAIRING_LIFETIME_MS, words = words) to ++offerRound
        }
        schedule(pairingDelayMs) { answerOffer(round) }
        return offer
    }

    /** The made-up new device answers offer [round], unless a newer one replaced it. */
    private fun answerOffer(round: Int) {
        synchronized(this) {
            if (round != offerRound || !status.isOn) return
            request = PairingRequest(id = StubCore.newId("req"), deviceName = STUB_NEW_DEVICE, platform = "android", confirmCode = randomDigits(6))
        }
        notifyStatus()
    }

    @Synchronized
    override fun pairingRequest(): PairingRequest? = request

    override fun answerPairing(id: String, accept: Boolean) {
        synchronized(this) {
            checkOn()
            val waiting = request?.takeIf { it.id == id } ?: throw IllegalArgumentException("No device is waiting to be added.")
            request = null
            offerRound++
            if (accept) {
                val id = StubCore.newId("d-stub")
                val now = clock()
                others += DeviceInfo(
                    id = id,
                    name = waiting.deviceName,
                    platform = waiting.platform,
                    lastSeenMs = now,
                    thisDevice = false,
                    fingerprint = DeviceFingerprintFormat.stubFingerprint(id),
                    joinedMs = now,
                )
                status = status.copy(deviceCount = 1 + others.size)
            }
        }
        notifyStatus()
    }

    @Synchronized
    override fun devices(): List<DeviceInfo> {
        if (!status.isOn) return emptyList()
        val now = clock()
        val nearby = if (lanEnabled) {
            listOf(
                DeviceInfo(
                    id = LAN_PEER,
                    name = LAN_PEER_NAME,
                    platform = "android",
                    lastSeenMs = now,
                    thisDevice = false,
                    fingerprint = DeviceFingerprintFormat.stubFingerprint(LAN_PEER),
                    joinedMs = joinedMs.takeIf { it > 0L } ?: now,
                ),
            )
        } else {
            emptyList()
        }
        return listOf(
            DeviceInfo(
                id = THIS_DEVICE,
                name = deviceName,
                platform = platform,
                lastSeenMs = now,
                thisDevice = true,
                fingerprint = DeviceFingerprintFormat.stubFingerprint(THIS_DEVICE),
                joinedMs = joinedMs.takeIf { it > 0L } ?: now,
            ),
        ) + others + nearby
    }

    @Synchronized
    override fun deviceDetails(id: String): DeviceDetails? {
        if (!status.isOn) return null
        val device = devices().firstOrNull { it.id == id } ?: return null
        val current = decorated()
        return DeviceDetails(
            id = device.id,
            name = device.name,
            platform = device.platform,
            lastSeenMs = device.lastSeenMs,
            thisDevice = device.thisDevice,
            fingerprint = device.fingerprint,
            joinedMs = device.joinedMs,
            transports = current.transports,
            pending = if (device.thisDevice) current.pending else 0,
            online = device.thisDevice || online,
        )
    }

    @Synchronized
    override fun syncNotices(): List<SyncNotice> = notices.toList()

    override fun clearSyncNotices() {
        synchronized(this) { notices.clear() }
        notifyStatus()
    }

    /** Tests: appends a notice directly so UI and formatting can be verified. */
    fun addStubNotice(level: SyncNoticeLevel, code: String, message: String, detail: String? = null) {
        synchronized(this) { recordNoticeLocked(level, code, message, detail) }
        notifyStatus()
    }

    private fun recordNoticeLocked(level: SyncNoticeLevel, code: String, message: String, detail: String?) {
        notices.addFirst(
            SyncNotice(
                id = nextNoticeId++,
                timestampMs = clock(),
                level = level,
                code = code,
                message = message,
                detail = detail,
            ),
        )
        while (notices.size > 50) notices.removeLast()
    }

    override fun revokeDevice(id: String) {
        synchronized(this) {
            checkOn()
            check(id != THIS_DEVICE) { "This device cannot revoke itself." }
            require(others.removeAll { it.id == id }) { "No device $id." }
            status = status.copy(deviceCount = 1 + others.size)
        }
        notifyStatus()
    }

    @Synchronized
    override fun recoveryCode(): String {
        checkOn()
        return recovery ?: randomCode(12).also { recovery = it }
    }

    override fun setOnline(online: Boolean) {
        val changed = synchronized(this) {
            this.online = online
            if (!status.isOn) return
            val next = status.copy(state = if (online) SyncState.Online else SyncState.Offline)
            (next != status).also { status = next }
        }
        if (changed) notifyStatus()
    }

    override fun pause() = Unit

    override fun resume() = syncNow()

    override fun syncNow() {
        val on = synchronized(this) {
            if (status.state == SyncState.Online) status = status.copy(lastSyncedMs = clock())
            status.isOn
        }
        if (on) notifyStatus()
    }

    @Synchronized
    override fun setting(key: String): String? = settings[key]

    @Synchronized
    override fun setSetting(key: String, value: String) {
        settings[key] = value
    }

    override fun setPosition(path: String, pageId: String?) = Unit

    /** There is no other device, so there is never anything to continue. */
    override fun handoff(): Handoff? = null

    // LAN and own cloud (M2b part 2)

    @Synchronized
    override fun setLanAdapter(adapter: LanAdapter?) {
        // Kept only so tests can see it was set: the stub never advertises a made-up library.
        lanAdapter = adapter
    }

    @Synchronized
    fun lanAdapter(): LanAdapter? = lanAdapter

    override fun setLanEnabled(enabled: Boolean) {
        val changed = synchronized(this) { (lanEnabled != enabled).also { lanEnabled = enabled } }
        if (changed) notifyStatus()
    }

    @Synchronized
    override fun lanPeers(): List<LanPeer> =
        if (status.isOn && lanEnabled) listOf(LanPeer(deviceId = LAN_PEER, name = LAN_PEER_NAME, connected = true)) else emptyList()

    @Synchronized
    override fun cloudAuthStart(provider: CloudProvider, clientId: String, redirectUri: String): CloudAuthRequest {
        val request = authRequest(provider, clientId, redirectUri)
        authStates[request.state] = provider
        return request
    }

    override fun cloudAuthFinish(redirectUrl: String, deviceName: String, platform: String): SyncStatus {
        val provider = synchronized(this) { takeAuth(redirectUrl) }
        return enableCloud(provider, deviceName, platform)
    }

    /** Syncs through [provider], turning sync on first when it was off. */
    internal fun enableCloud(provider: CloudProvider, deviceName: String, platform: String): SyncStatus {
        val result = synchronized(this) {
            if (!status.isOn) {
                this.deviceName = deviceName
                this.platform = platform
                if (recovery == null) recovery = randomCode(12)
                status = SyncStatus(
                    state = if (online) SyncState.Online else SyncState.Offline,
                    server = null,
                    pending = 0,
                    lastSyncedMs = clock(),
                    deviceCount = 1 + others.size,
                    message = null,
                )
            }
            clouds += provider
            decorated()
        }
        notifyStatus()
        return result
    }

    /**
     * Any server works with any password except "wrong"; plain http:// only to a server on the
     * person's own network, as in the core (#877).
     */
    override fun enableWebDavSync(url: String, user: String, password: String, deviceName: String, platform: String): SyncStatus {
        if (StubWebDav.needsHttps(url)) {
            throw org.inkstead.app.library.InsecureTransportException("Use an https:// address. Plain http:// works only for a server on your own network.")
        }
        if (password.isEmpty() || password == "wrong") throw IllegalStateException("sync: The server refused the user name or app password.")
        enableCloudlessSync(deviceName, platform)
        val result = synchronized(this) {
            webDav = url.trim() to user.trim()
            webDavStoppedOnHttp = false
            decorated()
        }
        notifyStatus()
        return result
    }

    @Synchronized
    override fun webDavSyncAccount(): Pair<String, String>? = webDav

    @Synchronized
    override fun webDavNeedsHttps(): Boolean = webDav != null && webDavStoppedOnHttp

    override fun disableWebDavSync() {
        val changed = synchronized(this) { (webDav != null).also { webDav = null; webDavStoppedOnHttp = false } }
        if (changed) notifyStatus()
    }

    /** Turns sync on without a server, as signing in to a cloud does. */
    private fun enableCloudlessSync(deviceName: String, platform: String) = synchronized(this) {
        if (!status.isOn) {
            this.deviceName = deviceName
            this.platform = platform
            if (recovery == null) recovery = randomCode(12)
            status = SyncStatus(
                state = if (online) SyncState.Online else SyncState.Offline,
                server = null,
                pending = 0,
                lastSyncedMs = clock(),
                deviceCount = 1 + others.size,
                message = null,
            )
        }
    }

    override fun disableCloudSync(provider: CloudProvider) {
        val changed = synchronized(this) { clouds.remove(provider) }
        if (changed) notifyStatus()
    }

    /** The provider a redirect belongs to; throws for a cancelled sign-in or an unknown state. */
    private fun takeAuth(redirectUrl: String): CloudProvider {
        require(TransportText.isOAuthRedirect(redirectUrl)) { "This is not a sign-in redirect." }
        val state = TransportText.queryParam(redirectUrl, "state")
        val provider = state?.let { authStates.remove(it) } ?: throw IllegalStateException("This sign-in has expired. Try again.")
        if (TransportText.isOAuthError(redirectUrl)) throw IllegalStateException("Sign-in was cancelled.")
        return provider
    }

    private fun checkOn(): SyncStatus {
        check(status.isOn) { "Sync is off." }
        return status
    }

    companion object {
        const val THIS_DEVICE = "d-stub-this"
        const val PAIRING_LIFETIME_MS = 5 * 60 * 1000L

        /** How long the made-up new device takes to answer an offer. */
        const val PAIRING_DELAY_MS = 4000L

        /**
         * The delay in use. UI tests that look at the offer itself (the QR code, the typed code)
         * make it long, so the made-up device does not answer while a slow emulator is still on
         * the way there.
         */
        @Volatile
        var pairingDelayMs = PAIRING_DELAY_MS

        /** The words of the latest offer; the stub's join refuses other words. */
        @Volatile
        var lastOfferWords: List<String> = emptyList()

        /** The core's sentence for words that do not match. */
        const val WRONG_WORDS = "These words do not match. Check them on your other device and try again."

        private val WORDS = listOf(
            "acid", "bacon", "cider", "donut", "elbow", "fable", "gecko", "hula", "icing", "jolly",
            "kiwi", "lunar", "mango", "oasis", "quiet", "seven", "tulip", "oval", "yoyo", "zoom",
        )

        /** Six words like the core's (all from its list). */
        fun randomWords(): List<String> = List(6) { WORDS[random.nextInt(WORDS.size)] }

        /** The name of the made-up new device. */
        const val STUB_NEW_DEVICE = "Galaxy Tab S9"
        const val LAN_PEER = "d-stub-nearby"
        const val LAN_PEER_NAME = "Tablet nearby"
        private const val CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
        private val random = SecureRandom()
        private val timer by lazy { Timer("inkstead-stub-sync", true) }

        /** [count] random decimal digits, as in a confirmation code. */
        fun randomDigits(count: Int): String = (0 until count).map { '0' + random.nextInt(10) }.joinToString("")

        /** A made-up sign-in page; the app opens it like a real one. */
        fun authRequest(provider: CloudProvider, clientId: String, redirectUri: String): CloudAuthRequest {
            require(clientId.isNotBlank()) { "Not configured in this build." }
            val state = randomCode(4).replace("-", "")
            val url = "https://stub.invalid/oauth?provider=" + provider.name +
                "&redirect_uri=" + URLEncoder.encode(redirectUri, "UTF-8") + "&state=" + state
            return CloudAuthRequest(url = url, state = state)
        }

        /** [groups] groups of four Crockford base32 characters, joined with "-". */
        fun randomCode(groups: Int): String =
            (0 until groups).joinToString("-") { (0 until 4).map { CROCKFORD[random.nextInt(32)] }.joinToString("") }
    }
}

/** The stub's stand-in for the core's plain-http rule (#877): http:// to a name or address that is not plainly local. */
internal object StubWebDav {
    fun needsHttps(url: String): Boolean {
        val u = runCatching { java.net.URI(url.trim()) }.getOrNull() ?: return false
        if (u.scheme?.lowercase() != "http") return false
        val host = u.host?.lowercase().orEmpty()
        val local = host == "localhost" || host.endsWith(".local") || host.startsWith("127.") ||
            host.startsWith("10.") || host.startsWith("192.168.")
        return !local
    }
}
