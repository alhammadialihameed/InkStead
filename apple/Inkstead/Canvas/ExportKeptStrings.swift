// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Strings of flow 13's kept rows (owner-kept-rows.md: Export, and Other): the notebook's export sheet, Make a copy in
/// the version history, the home-screen icon actions, filing a quick capture and Copy details on an error. They live
/// in Resources/ExportKept.xcstrings (en, nl, ar), apart from the Canvas table, and follow the in-app language.
enum XKL {
    static let table = "ExportKept"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

extension Text {
    /// A text from the ExportKept table.
    init(exportKept key: LocalizedStringKey) {
        self.init(key, tableName: XKL.table)
    }
}

// MARK: - Errors: Copy details (flow 13)

/// What "Copy details" puts on the clipboard: the error as shown, with the app's version, the system and the time, so
/// it can be pasted into a message to support.
enum ErrorDetails {
    static func text(for message: String, now: Date = Date()) -> String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        let device = UIDevice.current
        let time = ISO8601DateFormatter().string(from: now)
        return "\(message)\n\nInkstead \(version) (\(build)), \(device.systemName) \(device.systemVersion), \(device.model)\n\(time)"
    }

    @MainActor
    static func copy(_ message: String) {
        UIPasteboard.general.string = text(for: message)
    }
}

// MARK: - Home-screen icon actions (flow 13)

/// The quick actions on the app's icon: New handwritten note (a quick capture notebook, as the "Quick note" intent
/// leaves it) and New voice note (the library's Record, as "Start a recording" asks for it). Set at launch, so their
/// titles follow the in-app language.
enum HomeScreenActions {
    static let handwritten = "org.inkstead.app.newHandwrittenNote"
    static let voice = "org.inkstead.app.newVoiceNote"

    @MainActor
    static func install() {
        UIApplication.shared.shortcutItems = [
            UIApplicationShortcutItem(type: handwritten, localizedTitle: XKL.tr("New handwritten note"),
                                      localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "pencil.tip"),
                                      userInfo: nil),
            UIApplicationShortcutItem(type: voice, localizedTitle: XKL.tr("New voice note"),
                                      localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: "mic"),
                                      userInfo: nil),
        ]
    }

    /// Hands the action to the app's frame. True when it was one of ours. A handwritten note goes the way of the
    /// widget's capture (the app group request, taken when the app is active); a voice note the way of Siri's
    /// "Start a recording" (kept until the library has loaded). Both wait for the unlock while the app lock is on.
    @MainActor
    @discardableResult
    static func perform(_ item: UIApplicationShortcutItem) -> Bool {
        switch item.type {
        case handwritten:
            CaptureShared.request(kind: "notebook", via: "icon")
            NotificationCenter.default.post(name: CaptureShared.requestPosted, object: nil)
            return true
        case voice:
            AssistantRequests.post(.record)
            return true
        default:
            return false
        }
    }
}

/// The scene delegate of the app's own windows: it only takes the icon's quick actions while the app runs. A cold
/// launch from one comes through the connection options (`InksteadAppDelegate`).
final class QuickActionSceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        let handled = MainActor.assumeIsolated { HomeScreenActions.perform(shortcutItem) }
        completionHandler(handled)
    }
}

// MARK: - Quick capture: Move to a folder (flow 13)

/// After a quick capture opens, a toast says where it was saved, with "Move to…" that files it right away in the
/// library's folder picker.
@MainActor
enum QuickCaptureFiling {
    static func offer(_ entry: LibraryEntry, store: LibraryStore) {
        let folder = entry.parent.isEmpty ? XKL.tr("All notes") : LibraryPath.lastComponent(entry.parent)
        store.toast = LibraryToast(message: XKL.tr("Saved in \(folder)"), actionTitle: XKL.tr("Move to…")) {
            presentMove(entry, store: store)
        }
    }

    /// The library's Move to… sheet over whatever shows now (the capture's editor is presented over the library).
    static func presentMove(_ entry: LibraryEntry, store: LibraryStore) {
        guard let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .first(where: { $0.activationState == .foregroundActive }),
            var top = scene.keyWindow?.rootViewController else { return }
        while let next = top.presentedViewController { top = next }
        let sheet = UIHostingController(rootView: MoveSheet(entry: entry).environment(store).inkThemed())
        sheet.view.accessibilityIdentifier = "quickCapture.moveSheet"
        top.present(sheet, animated: true)
    }
}

// MARK: - Version history: Make a copy (flow 13)

/// A version history that can save a version as a new item next to the original.
protocol VersionCopying: AnyObject {
    /// The new item.
    func makeCopy(of version: NoteVersionInfo) throws -> LibraryEntry
}

/// A note's version becomes a new note in the note's folder, called "<name> (copy)". A notebook's versions are of one
/// page each, and the core has no call yet that writes a page's version into a new notebook (owner-kept rows, flow
/// 13: planned).
extension NoteVersionSource: VersionCopying {
    func makeCopy(of version: NoteVersionInfo) throws -> LibraryEntry {
        guard let folders = history as? FolderBackend else { throw CocoaError(.featureUnsupported) }
        let text = try history.versionText(path, version: version.id)
        let original = try folders.item(path)
        let entry = try folders.createNote(in: original.parent, title: XKL.tr("\(original.name) (copy)"))
        let note = try folders.openNote(entry.path)
        try note.setText(text)
        try note.save()
        return entry
    }
}
