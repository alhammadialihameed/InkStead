// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.ChangeKind
import org.inkstead.app.library.DeviceInfo
import org.inkstead.app.library.Handoff
import org.inkstead.app.library.LibraryChange
import org.inkstead.app.library.LibraryObserver
import org.inkstead.app.library.LibrarySync
import org.inkstead.app.library.PairingOffer
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import java.net.URLEncoder
import java.security.SecureRandom

/**
 * Sync for the stub core: a single device that is always in step with a server it never talks
 * to. It lets the sync screens run without the native core. Nothing is sent anywhere, and
 * pairing offers it makes cannot be joined from another device.
 */
class StubSync(
    private val clock: () -> Long = System::currentTimeMillis,
) : LibrarySync {
    private var observer: LibraryObserver? = null
    private var status = SyncStatus.Off
    private var deviceName = ""
    private var platform = ""
    private var recovery: String? = null
    private var online = true
    private val settings = HashMap<String, String>()

    @Synchronized
    override fun setObserver(observer: LibraryObserver?) {
        this.observer = observer
    }

    private fun notifyStatus() {
        val o = synchronized(this) { observer }
        o?.onChange(LibraryChange(ChangeKind.Status, null))
    }

    @Synchronized
    override fun syncStatus(): SyncStatus = status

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
            status
        }
        notifyStatus()
        return result
    }

    override fun disableSync() {
        synchronized(this) { status = SyncStatus.Off }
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

    private fun checkOn(): SyncStatus {
        check(status.isOn) { "Sync is off." }
        return status
    }

    companion object {
        const val THIS_DEVICE = "d-stub-this"
        const val PAIRING_LIFETIME_MS = 5 * 60 * 1000L
        private const val CROCKFORD = "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
        private val random = SecureRandom()

        /** [groups] groups of four Crockford base32 characters, joined with "-". */
        fun randomCode(groups: Int): String =
            (0 until groups).joinToString("-") { (0 until 4).map { CROCKFORD[random.nextInt(32)] }.joinToString("") }
    }
}
