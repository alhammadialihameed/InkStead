// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/*
 * The app's copy of the M2b part 2 sync types: LAN sync (SYN-09) and sync through the user's own
 * cloud storage (SYN-29). Like SyncTypes, the UI only uses these, and NativeCore maps them to the
 * generated bindings. No Android imports: the helpers below are tested on the JVM.
 */

/** A way a library syncs. [SyncStatus.transports] lists the ones that are active now. */
enum class Transport {
    Server, Lan, GoogleDrive, OneDrive, Dropbox,

    /** The iCloud container of Apple devices (M8). Never offered here; shown as "iCloud". */
    ICloud,

    /** Folder sync over WebDAV or Nextcloud (SYN-19). */
    WebDav,
}

/** Cloud storage a library can sync through (SYN-29), in the order the screens list them. */
enum class CloudProvider { GoogleDrive, OneDrive, Dropbox }

/** A device of this library on the same network. */
data class LanPeer(val deviceId: String, val name: String, val connected: Boolean)

/** Where to send the browser to sign in, and the state the redirect comes back with. */
data class CloudAuthRequest(val url: String, val state: String)

/**
 * Finding devices on the local network, done by the platform (NsdManager on Android). The core
 * calls these on its own threads. [port] is a TCP port; [txt] is the DNS-SD TXT record.
 */
interface LanAdapter {
    fun startAdvertising(serviceName: String, port: Int, txt: Map<String, String>)

    fun stopAdvertising()

    fun startBrowsing()

    fun stopBrowsing()
}

/** Where a [LanAdapter] reports what it found: the open library. */
interface LanServiceSink {
    fun lanServiceFound(serviceName: String, host: String, port: Int, txt: Map<String, String>)

    fun lanServiceLost(serviceName: String)
}

/** A [LanAdapter] that can be pointed at the library that is open now. */
interface LanDiscovery : LanAdapter {
    var sink: LanServiceSink?
}

/**
 * The transport calls on an open library (M2b part 2). The defaults do nothing, so a library
 * without them still compiles; the stub and the native core override all of them.
 */
interface LibraryTransports : LanServiceSink {
    /** The platform's discovery. Null stops LAN sync until another adapter is set. */
    fun setLanAdapter(adapter: LanAdapter?) = Unit

    override fun lanServiceFound(serviceName: String, host: String, port: Int, txt: Map<String, String>) = Unit

    override fun lanServiceLost(serviceName: String) = Unit

    /** LAN sync on or off on this device. On by default. */
    fun setLanEnabled(enabled: Boolean) = Unit

    fun lanPeers(): List<LanPeer> = emptyList()

    /** Starts signing in to [provider]: open [CloudAuthRequest.url] in the browser. */
    fun cloudAuthStart(provider: CloudProvider, clientId: String, redirectUri: String): CloudAuthRequest =
        throw UnsupportedOperationException("Own cloud sync is not available in this build.")

    /**
     * Finishes signing in with the URL the browser was redirected to, and starts syncing through
     * the cloud. Turns sync on (keys and recovery code) when it was off, with [deviceName] and
     * [platform] for this device as in [LibrarySync.enableSync]. Blocks on the network.
     */
    fun cloudAuthFinish(redirectUrl: String, deviceName: String, platform: String): SyncStatus =
        throw UnsupportedOperationException("Own cloud sync is not available in this build.")

    /** Stops syncing through [provider] on this device. The folder in the cloud stays. */
    fun disableCloudSync(provider: CloudProvider) = Unit

    /**
     * Folder sync over WebDAV or Nextcloud (SYN-19), or signing in again with a new app
     * password. Turns sync on when it was off, like [cloudAuthFinish]. Blocks on the network.
     */
    fun enableWebDavSync(url: String, user: String, password: String, deviceName: String, platform: String): SyncStatus =
        throw UnsupportedOperationException("Sync over WebDAV is not available in this build.")

    /** The WebDAV folder and user name this library syncs through, or null. */
    fun webDavSyncAccount(): Pair<String, String>? = null

    /**
     * Folder sync over WebDAV stopped on a plain-http address outside the person's own network
     * (#877): Sync settings offers "Edit address".
     */
    fun webDavNeedsHttps(): Boolean = false

    /** Stops folder sync over WebDAV on this device. The folder on the server stays. */
    fun disableWebDavSync() = Unit
}

/** Pure helpers for LAN and cloud sync. */
object TransportText {
    /** The DNS-SD service type (SYN-09). NsdManager wants it without ".local". */
    const val SERVICE_TYPE = "_inkstead._tcp"

    /** The OAuth redirect for Google Drive and Dropbox, caught by OAuthRedirectActivity. */
    const val OAUTH_REDIRECT_URI = "org.inkstead.app:/oauth"

    /**
     * The redirect for OneDrive. Microsoft Entra only takes custom schemes as `scheme://`, so the
     * path form above is refused there; OAuthRedirectActivity catches both (same scheme).
     */
    const val MICROSOFT_REDIRECT_URI = "org.inkstead.app://oauth"

    private const val OAUTH_SCHEME = "org.inkstead.app"

    /** The redirect registered with [provider]'s OAuth app. */
    fun redirectUri(provider: CloudProvider): String = when (provider) {
        CloudProvider.OneDrive -> MICROSOFT_REDIRECT_URI
        CloudProvider.GoogleDrive, CloudProvider.Dropbox -> OAUTH_REDIRECT_URI
    }

    /** What `enable_sync` gets for "Same Wi-Fi only": no server, as in the QR payload `s=lan`. */
    const val LAN_ONLY_SERVER = "lan"

    /** Product names stay the same in every language. */
    fun providerName(provider: CloudProvider): String = when (provider) {
        CloudProvider.GoogleDrive -> "Google Drive"
        CloudProvider.OneDrive -> "OneDrive"
        CloudProvider.Dropbox -> "Dropbox"
    }

    fun transportOf(provider: CloudProvider): Transport = when (provider) {
        CloudProvider.GoogleDrive -> Transport.GoogleDrive
        CloudProvider.OneDrive -> Transport.OneDrive
        CloudProvider.Dropbox -> Transport.Dropbox
    }

    fun providerOf(transport: Transport): CloudProvider? = when (transport) {
        Transport.GoogleDrive -> CloudProvider.GoogleDrive
        Transport.OneDrive -> CloudProvider.OneDrive
        Transport.Dropbox -> CloudProvider.Dropbox
        Transport.Server, Transport.Lan, Transport.ICloud, Transport.WebDav -> null
    }

    /** The active transports in a fixed order, without repeats. */
    fun active(status: SyncStatus): List<Transport> =
        if (!status.isOn) emptyList() else status.transports.distinct().sortedBy { it.ordinal }

    /**
     * The ways this device is set up to sync through, in a fixed order: the chosen ones, also while none of them
     * is connected. What Settings lists as the way to sync; [active] is what the status shows right now.
     */
    fun ways(status: SyncStatus): List<Transport> =
        if (!status.isOn) emptyList() else (status.configured + status.transports).distinct().sortedBy { it.ordinal }

    /** True when the library is set up to sync through [provider], connected or not. */
    fun usesCloud(status: SyncStatus, provider: CloudProvider): Boolean = transportOf(provider) in ways(status)

    /**
     * The recovery code (SYN-08) brings a library back from its server. With no server, over Same
     * Wi-Fi or only cloud folders, there is nothing to bring it back from, so it is not offered;
     * it works once a server is added. Before the first unlock the keys cannot be read, and the
     * code with them.
     */
    fun offersRecoveryCode(status: SyncStatus): Boolean =
        status.isOn && serverOf(status) != null && !status.secretsUnavailable

    /**
     * Adding a device needs this device's running sync (a pairing offer). With the keys missing
     * or not readable yet there is none, so Add device is not offered.
     */
    fun canAddDevice(status: SyncStatus): Boolean = status.isOn && !status.secretsMissing && !status.secretsUnavailable

    /** The real server address, or null for none and for "Same Wi-Fi only". */
    fun serverOf(status: SyncStatus): String? =
        status.server?.trim()?.takeIf { it.isNotEmpty() && !it.equals(LAN_ONLY_SERVER, ignoreCase = true) }

    /** An OAuth client id from the build config counts when it is not blank. */
    fun isConfigured(clientId: String?): Boolean = !clientId.isNullOrBlank()

    /** True for the URL the browser is sent to after signing in. */
    fun isOAuthRedirect(url: String?): Boolean {
        val s = url?.trim() ?: return false
        val scheme = s.substringBefore(':', "")
        if (!scheme.equals(OAUTH_SCHEME, ignoreCase = true)) return false
        val path = s.substringAfter(':').trimStart('/').substringBefore('?').substringBefore('#').trimEnd('/')
        return path == "oauth"
    }

    /** A query parameter of [url], decoded; null when missing. Fragments count too. */
    fun queryParam(url: String, name: String): String? {
        val query = url.substringAfter('?', "").replace('#', '&')
        if (query.isEmpty()) return null
        return query.split('&')
            .firstOrNull { it.substringBefore('=') == name }
            ?.substringAfter('=', "")
            ?.let { java.net.URLDecoder.decode(it, "UTF-8") }
    }

    /** True when the provider sent the user back without a code (cancelled or refused). */
    fun isOAuthError(url: String): Boolean = queryParam(url, "error") != null && queryParam(url, "code") == null

    /** True for the type NsdManager reports for our services ("_inkstead._tcp." or with ".local."). */
    fun isInksteadServiceType(type: String?): Boolean {
        val t = type?.trim()?.trim('.')?.lowercase() ?: return false
        return t == SERVICE_TYPE || t == "$SERVICE_TYPE.local"
    }

    /**
     * The LAN peers worth showing under "Same Wi-Fi": devices of the library that are on this
     * network now. The core's `lan_peers()` lists every other device in the roster, with
     * [LanPeer.connected] true only for those with an open LAN session, so a device that is
     * elsewhere, or an old pairing that never comes back, must not show as "found". Peers are
     * also kept to the library's roster ([roster], from `devices()`) without this device, each
     * once, with the roster's name. When the roster could not be read ([roster] null), only
     * the connected check applies.
     */
    fun peersNearby(peers: List<LanPeer>, roster: List<DeviceInfo>?): List<LanPeer> {
        val nearby = peers.filter { it.connected }.distinctBy { it.deviceId }
        if (roster == null) return nearby
        val members = roster.filterNot { it.thisDevice }.associateBy { it.id }
        return nearby.mapNotNull { peer ->
            val device = members[peer.deviceId] ?: return@mapNotNull null
            if (device.name.isNotBlank() && device.name != peer.name) peer.copy(name = device.name) else peer
        }
    }

    /** A DNS-SD TXT record as strings. Keys without a value become "". Invalid UTF-8 is replaced. */
    fun txtStrings(attributes: Map<String, ByteArray?>): Map<String, String> =
        attributes.entries.associate { (k, v) -> k to (v?.toString(Charsets.UTF_8) ?: "") }
}
