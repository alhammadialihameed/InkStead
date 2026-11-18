// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Settings › Sync and devices for a library in a cloud folder (#176): which
// devices use the library through iCloud Drive (or another provider) and
// when each last synced, and how to add one. The strings live in
// Resources/CloudDevices.xcstrings (en, nl, ar), apart from the main table,
// so parallel branches merge cleanly.

/// Strings of the cloud folder devices, in the in-app language.
enum CD {
    static let table = "CloudDevices"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// The list and the Add a device explanation as plain values, so they are
/// tested without a screen.
enum CloudDevicesModel {
    /// The folder the library is in: its name and, when known, the provider
    /// ("iCloud Drive").
    struct Place: Equatable {
        var name: String
        var provider: String?

        var isICloud: Bool { provider == "iCloud Drive" }

        /// The library open now, or nil when it is not in a picked folder.
        static var current: Place? {
            guard LibraryStore.isInFolder, let folder = LibraryPlace.folder else { return nil }
            return Place(name: folder.name, provider: folder.provider)
        }
    }

    /// One row of the list.
    struct Row: Identifiable, Equatable {
        var id: String
        var name: String
        var status: String
        var systemImage: String
        var isThisDevice: Bool

        /// What VoiceOver reads: the name, then when it last synced.
        var accessibilityLabel: String { "\(name), \(status)" }
    }

    /// The rows in the order the core gives them: this device first, then
    /// the one that wrote last.
    static func rows(_ devices: [CloudFolderDevice], now: Date = .now) -> [Row] {
        devices.map { row($0, now: now) }
    }

    static func row(_ device: CloudFolderDevice, now: Date = .now) -> Row {
        Row(id: device.id, name: name(device), status: status(device, now: now),
            systemImage: systemImage(device.platform), isThisDevice: device.isThisDevice)
    }

    /// The device's own name; until it wrote one, what it is.
    static func name(_ device: CloudFolderDevice) -> String {
        let name = device.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty { return name }
        switch device.platform {
        case "ipados": return CD.tr("iPad")
        case "ios": return CD.tr("iPhone")
        case "android": return CD.tr("Android device")
        case "harmonyos": return CD.tr("HarmonyOS device")
        default: return CD.tr("A device")
        }
    }

    /// "This device", "Last synced 2 min ago" or "Never synced".
    static func status(_ device: CloudFolderDevice, now: Date = .now) -> String {
        if device.isThisDevice { return CD.tr("This device") }
        guard device.lastWriteMs > 0 else { return CD.tr("Never synced") }
        let when = Date(timeIntervalSince1970: Double(device.lastWriteMs) / 1000)
        return CD.tr("Last synced \(SyncTime.relative(when, now: now).localizedLowercase)")
    }

    /// As the sync device list draws them.
    static func systemImage(_ platform: String) -> String {
        switch platform {
        case "ipados": "ipad"
        case "ios": "iphone"
        default: "rectangle.portrait"
        }
    }

    // MARK: The status card

    static func title(_ place: Place) -> String {
        place.isICloud ? CD.tr("Syncs through iCloud Drive") : CD.tr("Syncs through a cloud folder")
    }

    static func detail(_ place: Place) -> String {
        place.isICloud
            ? CD.tr("“\(place.name)” is in iCloud Drive. Every device that opens it is listed below.")
            : CD.tr("“\(place.name)” is in a folder that another app syncs. Every device that opens it is listed below.")
    }

    // MARK: Add a device

    /// "On your other iPad or iPhone:".
    static func intro(_ place: Place) -> String {
        place.isICloud ? CD.tr("On your other iPad or iPhone:") : CD.tr("On your other device:")
    }

    /// The steps, without their numbers.
    static func steps(_ place: Place) -> [String] {
        if place.isICloud {
            return [
                CD.tr("Sign in with the same Apple ID."),
                CD.tr("Turn on iCloud Drive for Inkstead."),
                CD.tr("Open Inkstead and choose this library (\(place.name)) in iCloud Drive."),
            ]
        }
        return [
            CD.tr("Sign in to the same account in the app that syncs this folder."),
            CD.tr("Open Inkstead and open this folder (\(place.name)) from Settings › Library location."),
        ]
    }

    /// When the other device's changes show up.
    static func timing(_ place: Place) -> String {
        place.isICloud
            ? CD.tr("Changes arrive when iCloud delivers the files, sometimes minutes later.")
            : CD.tr("Changes arrive when the app that syncs the folder delivers the files, sometimes minutes later.")
    }

    /// Only for iCloud Drive: what an Android or HarmonyOS device does.
    static func otherPlatforms(_ place: Place) -> String? {
        place.isICloud
            ? CD.tr("An Android or HarmonyOS device can't use iCloud: use Inkstead Sync or your own server instead.")
            : nil
    }

    /// "1. Sign in with the same Apple ID.", with the number in the in-app
    /// language's digits.
    static func numbered(_ steps: [String]) -> [String] {
        steps.enumerated().map { "\(L10n.number($0.offset + 1)). \($0.element)" }
    }
}
