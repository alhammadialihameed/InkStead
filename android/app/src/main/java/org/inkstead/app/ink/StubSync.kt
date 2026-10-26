// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.CloudAuthRequest
import org.inkstead.app.library.CloudProvider
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.Handoff
import org.inkstead.app.library.LibraryChange
import org.inkstead.app.library.LanAdapter
import org.inkstead.app.library.LanPeer
import org.inkstead.app.library.LibraryObserver
import org.inkstead.app.library.LibrarySync
import org.inkstead.app.library.LibraryTransports
import org.inkstead.app.library.PairingOffer
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.inkstead.app.library.Transport
import org.inkstead.app.library.TransportText
import java.net.URLEncoder
import java.security.SecureRandom

/**
 * Sync for the stub core: a single device that is always in step with a server it never talks
 * to. It lets the sync screens run without the native core. Nothing is sent anywhere, and
 * pairing offers it makes cannot be joined from another device.
 *
 * LAN and own cloud (M2b part 2): with LAN sync on it always sees one made-up device nearby,
 * and signing in to a cloud succeeds for any redirect that carries the state it handed out. It
 * never uses the network or the platform's discovery.
 */
class StubSync(
    private val clock: () -> Long = System::currentTimeMillis,
) : LibrarySync, LibraryTransports {
    private var observer: LibraryObserver? = null
    private var status = SyncStatus.Off
    private var deviceName = ""
    private var platform = ""
    private var recovery: String? = null
    private var online = true
    private val settings = HashMap<String, String>()
    private var lanEnabled = true
    private var lanAdapter: LanAdapter? = null
    private val clouds = LinkedHashSet<CloudProvider>()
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
        }
        return status.copy(transports = transports, lanPeers = if (lanEnabled) 1 else 0)
    }

    override fun enableSync(serverUrl: String, deviceName: String, platform: String): SyncStatus {
        require(serverUrl.isNotBlank()) { "A server address is needed." }
        val result = synchronized(this) {
            this.deviceName = deviceName
            this.platform = platform
            if (recovery == null) recovery = randomCode(12)
            status = SyncStatus(
                state = if (online) SyncState.Online else SyncState.Offline,
                server = serverUrl,
                pending = 0,
                lastSyncedMs = clock(),
                deviceCount = 1,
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
            clouds.clear()
        }
        notifyStatus()
    }

    @Synchronized
    override fun pairingOffer(): PairingOffer {
        val server = checkOn().server.orEmpty()
        val payload = "inkstead://pair?v=1&s=" + URLEncoder.encode(server, "UTF-8") +
            "&p=" + randomCode(4).replace("-", "") + "&k=" + randomCode(8).replace("-", "") +
            "&f=" + randomCode(2).replace("-", "")
        return PairingOffer(qrPayload = payload, code = randomCode(8), expiresMs = clock() + PAIRING_LIFETIME_MS)
    }

    @Synchronized
    override fun devices(): List<DeviceInfo> {
        if (!status.isOn) return emptyList()
        return listOf(DeviceInfo(id = THIS_DEVICE, name = deviceName, platform = platform, lastSeenMs = clock(), thisDevice = true))
    }

    override fun revokeDevice(id: String) {
        checkOn()
        // The only device the stub knows is this one, and a device cannot revoke itself.
        throw IllegalStateException("This device cannot revoke itself.")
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

    override fun cloudAuthFinish(redirectUrl: String): SyncStatus {
        val provider = synchronized(this) { takeAuth(redirectUrl) }
        return enableCloud(provider, deviceName.ifEmpty { "Android" }, platform.ifEmpty { "android" })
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
                    deviceCount = 1,
                    message = null,
                )
            }
            clouds += provider
            decorated()
        }
        notifyStatus()
        return result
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
        const val LAN_PEER = "d-stub-nearby"
        const val LAN_PEER_NAME = "Tablet nearby"
        private const val CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
        private val random = SecureRandom()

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
