// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for the ways a library syncs (M2b part 2): the server, the
// same Wi-Fi (SYN-09) and the person's own cloud storage (SYN-29). They
// mirror the UniFFI types Transport, CloudProvider, LanPeer and
// CloudAuthRequest under their own names, so they never clash with the
// generated ones. Only CoreAdapter+Transports.swift converts.

/// One way updates travel. Several can be active at once.
enum SyncTransport: String, Hashable, CaseIterable {
    case server, lan, iCloud, googleDrive, oneDrive, dropbox, webDav

    /// How the status card and the details name it.
    var label: String {
        switch self {
        case .server: L10n.tr("Server")
        case .lan: L10n.tr("Same Wi-Fi")
        case .webDav: "WebDAV"
        case .iCloud: CloudService.iCloud.name
        case .googleDrive: CloudService.googleDrive.name
        case .oneDrive: CloudService.oneDrive.name
        case .dropbox: CloudService.dropbox.name
        }
    }

    var systemImage: String {
        switch self {
        case .server: "server.rack"
        case .lan: "wifi"
        case .iCloud: "icloud"
        case .googleDrive, .oneDrive, .dropbox: "externaldrive.connected.to.line.below"
        case .webDav: "server.rack"
        }
    }

    var cloud: CloudService? {
        switch self {
        case .iCloud: .iCloud
        case .googleDrive: .googleDrive
        case .oneDrive: .oneDrive
        case .dropbox: .dropbox
        case .server, .lan, .webDav: nil
        }
    }
}

/// Cloud storage a library can sync through (SYN-29), in the order of flow 7,
/// after iCloud (M8), which needs no sign-in: the app's iCloud container is
/// a folder on the device that iCloud syncs.
enum CloudService: String, Hashable, CaseIterable, Identifiable {
    case iCloud, googleDrive, oneDrive, dropbox

    var id: String { rawValue }

    /// The provider's own name; not translated.
    var name: String {
        switch self {
        case .iCloud: "iCloud"
        case .googleDrive: "Google Drive"
        case .oneDrive: "OneDrive"
        case .dropbox: "Dropbox"
        }
    }

    var transport: SyncTransport {
        switch self {
        case .iCloud: .iCloud
        case .googleDrive: .googleDrive
        case .oneDrive: .oneDrive
        case .dropbox: .dropbox
        }
    }

    /// Where the app folder shows up for the person.
    var folderPath: String {
        switch self {
        case .iCloud: L10n.tr("A hidden app folder in your iCloud")
        case .googleDrive: L10n.tr("Hidden app data in your Google Drive")
        case .oneDrive: "OneDrive › Apps › Inkstead"
        case .dropbox: "Dropbox › Apps › Inkstead"
        }
    }

    /// Where the person can take the access away again.
    var revokeHint: String {
        switch self {
        case .iCloud: L10n.tr("Turn it off any time in Settings › your name › iCloud, under the apps that use iCloud.")
        case .googleDrive: L10n.tr("Remove access any time in your Google Account, under Security › Third-party connections.")
        case .oneDrive: L10n.tr("Remove access any time in your Microsoft account, under Privacy › App access.")
        case .dropbox: L10n.tr("Remove access any time on dropbox.com, under Settings › Connected apps.")
        }
    }

    /// The OAuth client id from the build (Info.plist), empty when this build has none.
    var clientID: String { CloudConfig.clientID(for: self) }

    /// The redirect URI registered with the provider for this build.
    var redirectURI: String { CloudConfig.redirectURI(for: self) }

    /// False when the build carries no client id (for iCloud: no container,
    /// or iCloud is off on the device): the option is shown, but can't be picked.
    var isConfigured: Bool {
        if isFolder { return ICloudContainer.isConfigured && ICloudContainer.isAvailable }
        return !clientID.isEmpty && URL(string: redirectURI)?.scheme != nil
    }

    /// iCloud is a folder on the device; the others are reached by signing in.
    var isFolder: Bool { self == .iCloud }

    /// The build has iCloud, but the device doesn't give it: the person can turn it on, so a tap on the option
    /// says where (`iCloudHelp`).
    var isICloudOff: Bool { isFolder && ICloudContainer.isConfigured && !ICloudContainer.isAvailable }

    /// The build has this provider: a tap opens it, or says how to turn iCloud on.
    var isOffered: Bool { isConfigured || isICloudOff }

    /// Why the option can't be picked, when it can't.
    var unavailableText: String {
        isICloudOff ? L10n.tr("iCloud is off on this device or for Inkstead") : L10n.tr("Not configured in this build")
    }

    /// What to check while iCloud is off. The system doesn't tell which of the three it is.
    static var iCloudHelp: String {
        L10n.tr("In the Settings app, check that you are signed in to iCloud. Then tap your name, then iCloud, and check that iCloud Drive is on and that Inkstead may use iCloud.")
    }
}

/// OAuth settings that come from the build, never from the source.
///
/// Info.plist keys (filled from build settings of the same name in project.yml):
/// - `InksteadGoogleClientID` (`INKSTEAD_GOOGLE_CLIENT_ID`): an iOS OAuth client of
///   the Google Cloud project, "123-abc.apps.googleusercontent.com".
/// - `InksteadGoogleRedirectURI` (`INKSTEAD_GOOGLE_REDIRECT_URI`): optional; the
///   default is Google's reversed client id scheme, "com.googleusercontent.apps.123-abc:/oauth2redirect".
/// - `InksteadDropboxAppKey` (`INKSTEAD_DROPBOX_APP_KEY`): the app key of a Dropbox
///   app with the "App folder" access type.
/// - `InksteadDropboxRedirectURI` (`INKSTEAD_DROPBOX_REDIRECT_URI`): optional; the
///   default is "db-<app key>://oauth", which must be added to the Dropbox app's redirect URIs.
/// - `InksteadOneDriveClientID` (`INKSTEAD_ONEDRIVE_CLIENT_ID`): the application (client) id
///   of a Microsoft Entra app registration for personal and work or school accounts.
/// - `InksteadOneDriveRedirectURI` (`INKSTEAD_ONEDRIVE_REDIRECT_URI`): optional; the default
///   is Microsoft's form for iOS apps, "msauth.<bundle id>://auth".
enum CloudConfig {
    static let googleClientIDKey = "InksteadGoogleClientID"
    static let googleRedirectKey = "InksteadGoogleRedirectURI"
    static let dropboxAppKeyKey = "InksteadDropboxAppKey"
    static let dropboxRedirectKey = "InksteadDropboxRedirectURI"
    static let oneDriveClientIDKey = "InksteadOneDriveClientID"
    static let oneDriveRedirectKey = "InksteadOneDriveRedirectURI"

    static func clientID(for service: CloudService, info: [String: Any]? = Bundle.main.infoDictionary) -> String {
        switch service {
        case .iCloud: ""
        case .googleDrive: value(googleClientIDKey, in: info)
        case .oneDrive: value(oneDriveClientIDKey, in: info)
        case .dropbox: value(dropboxAppKeyKey, in: info)
        }
    }

    static func redirectURI(for service: CloudService, info: [String: Any]? = Bundle.main.infoDictionary) -> String {
        let id = clientID(for: service, info: info)
        switch service {
        case .iCloud:
            return ""
        case .googleDrive:
            let configured = value(googleRedirectKey, in: info)
            if !configured.isEmpty { return configured }
            return googleRedirect(forClientID: id)
        case .dropbox:
            let configured = value(dropboxRedirectKey, in: info)
            if !configured.isEmpty { return configured }
            return id.isEmpty ? "" : "db-\(id)://oauth"
        case .oneDrive:
            let configured = value(oneDriveRedirectKey, in: info)
            if !configured.isEmpty { return configured }
            let bundle = (info?["CFBundleIdentifier"] as? String) ?? ""
            return id.isEmpty || bundle.isEmpty ? "" : "msauth.\(bundle)://auth"
        }
    }

    /// Google's iOS clients redirect to the reversed client id:
    /// "123-abc.apps.googleusercontent.com" → "com.googleusercontent.apps.123-abc:/oauth2redirect".
    static func googleRedirect(forClientID id: String) -> String {
        let suffix = ".apps.googleusercontent.com"
        guard id.hasSuffix(suffix) else { return "" }
        let prefix = id.dropLast(suffix.count)
        guard !prefix.isEmpty else { return "" }
        return "com.googleusercontent.apps.\(prefix):/oauth2redirect"
    }

    /// A build setting that was never set arrives as an empty string, or as
    /// an unexpanded "$(NAME)" or "${NAME}" when no value reached the build.
    private static func value(_ key: String, in info: [String: Any]?) -> String {
        let raw = (info?[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return raw.hasPrefix("$(") || raw.hasPrefix("${") ? "" : raw
    }
}

/// Another device of this library on the same network (SYN-09).
struct LanDevice: Identifiable, Hashable {
    let id: String
    var name: String
    /// True while a direct connection is open.
    var connected: Bool
}

/// The sign-in page to open, and the state that must come back with the redirect.
struct CloudSignInRequest: Equatable {
    var url: URL
    var state: String
}

/// The ways a library syncs besides its server: the same Wi-Fi and the
/// person's own cloud. Calls never wait for the network, except the ones
/// marked otherwise, which the app makes off the main thread.
protocol SyncTransportBackend: AnyObject {
    /// LAN sync (SYN-09); a per-device setting, on by default.
    func isLanEnabled() -> Bool
    func setLanEnabled(_ enabled: Bool)
    /// The other devices of this library seen on this network.
    func lanPeers() -> [LanDevice]
    /// First device, "Same Wi-Fi only": creates the keys without a server.
    func enableLanOnlySync(deviceName: String, platform: String) throws -> SyncInfo

    /// Builds the provider's sign-in URL (OAuth with PKCE, SYN-29).
    func cloudAuthStart(_ service: CloudService, clientID: String, redirectURI: String) throws -> CloudSignInRequest
    /// Exchanges the code in the redirect and starts syncing through the
    /// cloud; on a first device it also creates the keys. Waits for the network.
    func cloudAuthFinish(redirectURL: String) throws -> SyncInfo
    func disableCloudSync(_ service: CloudService) throws
    /// Syncs through a folder provider (iCloud): `folder` is the container's
    /// `Sync` folder on this device. On a first device it also creates the keys.
    func enableFolderSync(_ service: CloudService, folder: String) throws -> SyncInfo
    /// Folder sync over WebDAV or Nextcloud (SYN-19), or signing in again
    /// with a new app password. On a first device it also creates the keys.
    /// Waits for the network.
    func enableWebDavSync(_ credentials: WebDavCredentials) throws -> SyncInfo
    /// The WebDAV folder and user name this library syncs through, if any.
    func webDavSyncAccount() -> (url: String, user: String)?
    /// Folder sync over WebDAV stopped on a plain http:// address outside
    /// the person's own network (#877): show "Edit address".
    func webDavNeedsHttps() -> Bool
    func disableWebDavSync() throws
}

extension SyncInfo {
    /// The ways this device is set up to sync through, in a fixed order: the
    /// chosen ones, also while none of them is connected. What Settings lists
    /// as the way to sync; `transports` is what the status shows right now.
    var ways: [SyncTransport] {
        SyncTransport.allCases.filter { configured.contains($0) || transports.contains($0) }
    }

    /// The cloud services this library is set up to sync through, connected or not.
    var clouds: [CloudService] { ways.compactMap(\.cloud) }

    /// Whether the active ways include the same Wi-Fi.
    var isDirect: Bool { transports.contains(.lan) }

    /// The server's address; nil without a server, also for "lan" (Same Wi-Fi
    /// only, or only cloud folders).
    var realServer: String? {
        guard isEnabled, let value = server?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty, value.lowercased() != "lan" else { return nil }
        return value
    }

    /// The recovery code (SYN-08) brings a library back from its server. With
    /// no server, over Same Wi-Fi or only cloud folders, there is nothing to
    /// bring it back from, so it is not offered; it works once a server is added.
    /// Before the first unlock the keys cannot be read, and the code with them.
    var offersRecoveryCode: Bool { realServer != nil && !secretsUnavailable }

    /// Adding a device needs this device's running sync (a pairing offer).
    /// With the keys missing or not readable yet there is none.
    var canAddDevice: Bool { isEnabled && !secretsMissing && !secretsUnavailable }

    /// With this device's keys gone (`secretsMissing`, sync not running) the
    /// core still names the server from the library's sync settings: only then
    /// can a recovery code bring the library back. Without one, sync is turned
    /// off here and set up again from another device.
    var restoresWithRecoveryCode: Bool {
        guard let value = server?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return !value.isEmpty && value.lowercased() != "lan"
    }

    /// "Server · Same Wi-Fi": the active ways, in a fixed order.
    var transportSummary: String? {
        let active = SyncTransport.allCases.filter { transports.contains($0) }
        guard !active.isEmpty else { return nil }
        return active.map(\.label).joined(separator: " · ")
    }
}

/// Whether this device uses LAN sync. The core stores it too; the app keeps
/// a copy so the switch shows the right state before the core answers, and
/// hands it to the core every time a library opens.
enum LanPreference {
    static let key = "sync.lanEnabled"

    static var isEnabled: Bool {
        get { ProtectedSettings.flag(key, default: true) }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
}
