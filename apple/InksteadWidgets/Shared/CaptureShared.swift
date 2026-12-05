// SPDX-License-Identifier: GPL-3.0-or-later

import AppIntents
import Foundation

// Compiled into both the app and the widget extension (ORG-14). The two
// share an app group: the app writes what the Today widget shows, and the
// "Quick note" intent leaves a request the app picks up when it opens.

enum CaptureShared {
    static let appGroup = "group.org.inkstead.app"
    static let todayKind = "org.inkstead.app.today"
    static let captureKind = "org.inkstead.app.capture"
    static let controlKind = "org.inkstead.app.quicknote"

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    // MARK: Capture requests

    private static let requestKey = "capture.request"

    /// Posted in the app's process when the intent leaves a request while
    /// the app is already active (it opens the app before `perform`, so
    /// the scene's "became active" has passed by then).
    static let requestPosted = Notification.Name("org.inkstead.capture.request")

    /// Leaves a capture for the app: "note" or "notebook", and where it came from.
    static func request(kind: String, via: String, in defaults: UserDefaults? = defaults) {
        defaults?.set(["kind": kind, "via": via, "at": Date().timeIntervalSince1970], forKey: requestKey)
    }

    /// The waiting capture, if it is less than a minute old. Taking it clears it.
    /// One that can't be read (see GroupSettings) isn't cleared.
    static func takeRequest(
        from defaults: UserDefaults? = defaults, source: GroupSettings.Source = .group(appGroup)
    ) -> (kind: String, via: String)? {
        guard let defaults, case .value(let value) = GroupSettings.read(requestKey, from: defaults, source: source),
              let stored = value as? [String: Any] else { return nil }
        defaults.removeObject(forKey: requestKey)
        guard let kind = stored["kind"] as? String, let at = stored["at"] as? Double,
              Date().timeIntervalSince1970 - at < 60 else { return nil }
        return (kind, stored["via"] as? String ?? "intent")
    }

    // MARK: Today

    struct TodayItem: Codable, Hashable {
        var text: String
        var time: String?
        var isEvent: Bool
    }

    struct TodaySnapshot: Codable, Hashable {
        var date: String
        var items: [TodayItem]
        var openCount: Int
        /// M9: the app lock is on; the widget shows no tasks or events.
        var locked: Bool? = nil
    }

    private static let todayKey = "today.snapshot"

    static func writeToday(_ snapshot: TodaySnapshot, in defaults: UserDefaults? = defaults) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults?.set(data, forKey: todayKey)
    }

    /// What the widget shows now. The app writes only what differs from this, so an argument must not stand in for
    /// it: the widget would keep showing tasks while the app lock is on.
    static func readToday(
        from defaults: UserDefaults? = defaults, source: GroupSettings.Source = .group(appGroup)
    ) -> TodaySnapshot? {
        guard let defaults, case .value(let value) = GroupSettings.read(todayKey, from: defaults, source: source),
              let data = value as? Data else { return nil }
        return try? JSONDecoder().decode(TodaySnapshot.self, from: data)
    }
}

/// Typed or handwritten.
enum CaptureKind: String, AppEnum {
    case note, notebook

    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("Kind", table: "Knowledge"))
    static let caseDisplayRepresentations: [CaptureKind: DisplayRepresentation] = [
        .note: DisplayRepresentation(title: LocalizedStringResource("Typed note", table: "Knowledge")),
        .notebook: DisplayRepresentation(title: LocalizedStringResource("Handwritten note", table: "Knowledge")),
    ]
}

/// "Quick note": opens Inkstead on a new note in Inbox, for Shortcuts,
/// Siri, the Action button and the Control Center control.
struct QuickNoteIntent: AppIntent {
    static let title = LocalizedStringResource("Quick note", table: "Knowledge")
    static let description = IntentDescription(LocalizedStringResource("Opens a new note in the Inbox folder.", table: "Knowledge"))
    static let openAppWhenRun = true

    @Parameter(title: LocalizedStringResource("Kind", table: "Knowledge"), default: .note)
    var kind: CaptureKind

    init() {}

    init(kind: CaptureKind) {
        self.kind = kind
    }

    func perform() async throws -> some IntentResult {
        CaptureShared.request(kind: kind.rawValue, via: "intent")
        await MainActor.run { NotificationCenter.default.post(name: CaptureShared.requestPosted, object: nil) }
        return .result()
    }
}
