// SPDX-License-Identifier: GPL-3.0-or-later

import Observation
import SwiftUI

/// A contextual tip (flow 11): shown at the control it is about, the first
/// time someone meets that control.
enum InkTip: String, CaseIterable, Identifiable {
    /// After the first eraser stroke in a notebook.
    case twoFingerUndo = "undo"
    /// When the lasso is first picked.
    case lasso
    /// When a notebook first opens with the pens (flow 2, Writing A2): a
    /// status line above the tray, not a bubble.
    case penSettings = "pen"
    /// When a database first opens as a table (flow 3, Views A1): a status
    /// line at the foot of the table.
    case baseCells = "baseCells"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .twoFingerUndo: L10n.tr("Tap with two fingers to undo")
        case .lasso: L10n.tr("Circle ink with the lasso, then drag it")
        case .penSettings: L10n.tr("Write on the page. Tap the active pen again for its settings.")
        case .baseCells: KL.tr("Tap a cell to change the property in the note itself")
        }
    }

    /// Shown as the dark status line above the tray, which goes by itself.
    var isStatusLine: Bool { self == .penSettings || self == .baseCells }

    var line: String {
        switch self {
        case .twoFingerUndo: L10n.tr("Works for every tool, not just the eraser. Try it now.")
        case .lasso: L10n.tr("Tap the selection for copy, color and Make flashcard.")
        case .penSettings, .baseCells: ""
        }
    }

    var systemImage: String {
        switch self {
        case .twoFingerUndo: "hand.tap"
        case .lasso: "lasso"
        case .penSettings: "pencil.tip"
        case .baseCells: "tablecells"
        }
    }

    /// Its short name in "Tips you have seen".
    var seenTitle: String {
        switch self {
        case .twoFingerUndo: AO.tr("Two-finger tap to undo")
        case .lasso: AO.tr("Lasso, then drag")
        case .penSettings: AO.tr("Tap the pen again for its settings")
        case .baseCells: AO.tr("Tap a cell to change a note")
        }
    }

    /// The tool button the bubble points at.
    var anchorID: String {
        switch self {
        case .twoFingerUndo: "tool.eraser"
        case .lasso: "tool.lasso"
        case .penSettings: "toolTray"
        case .baseCells: "base.foot"
        }
    }
}

/// Contextual tips: at most one each time the app opens, never one that
/// was seen before, and none while Settings › General › Show tips is off.
/// Kept on this device (`ui.tips`, `ui.tips.seen`); UI tests pass
/// `-ui.tips NO` so no bubble covers what they tap. Used on the main thread.
@Observable
final class Tips {
    static let shared = Tips()

    static let enabledKey = "ui.tips"
    static let seenKey = "ui.tips.seen"
    /// When each tip was seen (seconds since 1970), for "Tips you have seen".
    static let seenAtKey = "ui.tips.seenAt"

    @ObservationIgnored private let defaults: UserDefaults
    private(set) var isEnabled: Bool
    private(set) var seen: Set<InkTip>
    /// A tip was shown since the app opened.
    private(set) var shownThisOpen = false
    /// The bubble on screen.
    private(set) var current: InkTip?
    /// The short line that replaces the bubble once its gesture was used
    /// ("Undone. Works for every tool.").
    var confirmation: String?
    /// The tip the confirmation is about, so it shows at the same tool.
    private(set) var confirmationTip: InkTip?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.object(forKey: Self.enabledKey) as? Bool ?? true
        seen = Set((defaults.stringArray(forKey: Self.seenKey) ?? []).compactMap(InkTip.init(rawValue:)))
    }

    /// Shows `tip` when the rules allow it; true when it shows. Seen as
    /// soon as it shows, so it never comes back.
    @discardableResult
    func show(_ tip: InkTip, at date: Date = Date()) -> Bool {
        guard isEnabled, !seen.contains(tip), !shownThisOpen, current == nil else { return false }
        current = tip
        shownThisOpen = true
        seen.insert(tip)
        saveSeen()
        var times = defaults.dictionary(forKey: Self.seenAtKey) as? [String: Double] ?? [:]
        times[tip.rawValue] = date.timeIntervalSince1970
        defaults.set(times, forKey: Self.seenAtKey)
        return true
    }

    /// "Got it", or the editor closing.
    func dismiss() {
        current = nil
    }

    /// Puts `tip` away if it is the one on screen.
    func dismiss(_ tip: InkTip) {
        if current == tip { current = nil }
    }

    /// The person did what `tip` teaches while it was up.
    func done(_ tip: InkTip, message: String) {
        guard current == tip else { return }
        current = nil
        confirmationTip = tip
        confirmation = message
    }

    /// "Turn off tips" on the bubble.
    func turnOff() {
        confirmationTip = current
        current = nil
        setEnabled(false)
    }

    func setEnabled(_ on: Bool) {
        isEnabled = on
        defaults.set(on, forKey: Self.enabledKey)
        if !on { current = nil }
    }

    /// Settings › General › Reset tips: every tip can show again, one at a time.
    func reset() {
        seen = []
        shownThisOpen = false
        current = nil
        saveSeen()
        defaults.removeObject(forKey: Self.seenAtKey)
    }

    /// One row of "Tips you have seen" (flow 11, Settings › General).
    struct SeenRow: Identifiable, Equatable {
        let tip: InkTip
        let title: String
        /// "Today", "Yesterday" or the date; empty for a tip seen before
        /// the app kept the day.
        let when: String
        var id: String { tip.rawValue }
    }

    /// The tips seen, newest first.
    func seenList(now: Date = Date(), calendar: Calendar = .current) -> [SeenRow] {
        let times = defaults.dictionary(forKey: Self.seenAtKey) as? [String: Double] ?? [:]
        let dated = InkTip.allCases.filter(seen.contains).map { tip in
            (tip, times[tip.rawValue].map { Date(timeIntervalSince1970: $0) })
        }
        let sorted = dated.sorted { ($0.1 ?? .distantPast) > ($1.1 ?? .distantPast) }
        return sorted.map { tip, date in
            SeenRow(tip: tip, title: tip.seenTitle, when: date.map { Self.day($0, now: now, calendar: calendar) } ?? "")
        }
    }

    private static func day(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return AO.tr("Today") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return AO.tr("Yesterday")
        }
        return date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(AppSettings.shared.locale))
    }

    /// A new app open (and the unit tests).
    func appOpened() {
        shownThisOpen = false
    }

    private func saveSeen() {
        defaults.set(InkTip.allCases.filter(seen.contains).map(\.rawValue), forKey: Self.seenKey)
    }

    /// "1 of 2 tips seen. Seen tips come back one by one."
    var seenLine: String {
        L10n.tr("\(L10n.number(seen.count)) of \(L10n.number(InkTip.allCases.count)) tips seen. Seen tips come back one by one.")
    }
}

/// The first notebook made on this device (flow 11, First open): a hint on
/// its empty page, and a line in the library after leaving it unnamed.
enum FirstNotebook {
    static let doneKey = "ui.firstNotebook.done"

    /// Whether the next new notebook is the first one. Only once; the tips
    /// switch turns this off too.
    static func claim(defaults: UserDefaults = .standard) -> Bool {
        guard defaults.object(forKey: Tips.enabledKey) as? Bool ?? true,
              !defaults.bool(forKey: doneKey) else { return false }
        defaults.set(true, forKey: doneKey)
        return true
    }
}

/// The one-time line when a big library starts indexing (flow 11, Library A3).
enum IndexingHint {
    static let shownKey = "library.indexingHint"

    /// Indexing still running after this long counts as a big folder.
    static let delay: Duration = .seconds(2)

    static func claim(defaults: UserDefaults = .standard) -> Bool {
        guard !defaults.bool(forKey: shownKey) else { return false }
        defaults.set(true, forKey: shownKey)
        return true
    }

    /// "Indexing, 26%", or "Indexing" while the total isn't known yet.
    static func label(_ state: IndexState) -> String {
        guard state.total > 0 else { return L10n.tr("Indexing") }
        return L10n.tr("Indexing, \(percent(state))")
    }

    /// "26%" in the in-app language's digits and sign.
    static func percent(_ state: IndexState) -> String {
        let whole = (state.fraction * 100).rounded(.down) / 100
        return whole.formatted(.percent.precision(.fractionLength(0)).locale(AppSettings.shared.locale))
    }
}
