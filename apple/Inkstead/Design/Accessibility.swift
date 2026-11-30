// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// What VoiceOver hears beyond the labels on the controls (UI-20): the ink
// page's description and the announcements for saved, locked and sync.
// The rules are in design/accessibility.md.

enum AL {
    static let table = "Accessibility"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// The spoken description of an ink page: where it is, and what is on it.
enum PageDescription {
    /// "Page 2 of 5".
    static func label(number: Int, count: Int) -> String {
        count > 1 ? AL.tr("Page \(number) of \(count)") : AL.tr("Page \(number)")
    }

    /// "12 strokes" and, when the core recognized the handwriting and
    /// `readsHandwriting` is on (Settings › Accessibility), what it says.
    /// The stroke count comes first: UI tests read it.
    static func value(strokes: Int, recognized: String?, readsHandwriting: Bool = true) -> String {
        let count = strokes == 0 ? AL.tr("Empty page") : CanvasL10n.format("%lld strokes", strokes)
        let text = readsHandwriting ? recognized.map { spoken($0) } ?? "" : ""
        guard strokes > 0, !text.isEmpty else { return count }
        return AL.tr("\(count). Handwriting: \(text)")
    }

    /// Lines become sentences; very long text is cut at a word, so the
    /// page doesn't read on for minutes.
    static func spoken(_ text: String, limit: Int = 600) -> String {
        let lines = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        var joined = lines.joined(separator: ". ")
        if joined.count > limit {
            let cut = joined.prefix(limit)
            joined = String(cut[..<(cut.lastIndex(of: " ") ?? cut.endIndex)]) + "…"
        }
        return joined
    }
}

/// What a page's screen reader actions do (the notebook editor).
protocol PageAccessibilityCommands: AnyObject {
    var canRecognizePage: Bool { get }
    var canUndo: Bool { get }
    var canRedo: Bool { get }
    func recognizePage()
    func undo()
    func redo()
}

/// A text box or an image on an ink page as its own element (UI-20 item 8).
struct PageObjectDescription: Equatable {
    let label: String
    let isImage: Bool

    init(label: String, isImage: Bool) {
        self.label = label
        self.isImage = isImage
    }

    /// Text boxes read their text, images their alt text; other objects
    /// stay part of the page. An empty text box is left out.
    init?(kind: InkObjectKind, text: String?, alt: String?) {
        switch kind {
        case .text:
            let spoken = PageDescription.spoken(text ?? "")
            guard !spoken.isEmpty else { return nil }
            label = AL.tr("Text box: \(spoken)")
            isImage = false
        case .image, .sticker:
            let alt = alt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            label = alt.isEmpty ? AL.tr("Image, no description") : AL.tr("Image: \(alt)")
            isImage = true
        default:
            return nil
        }
    }

    /// Indexes of `frames` in reading order: by line from the top, then from
    /// the leading side. A frame whose top is above the middle of the line's
    /// first frame joins that line.
    static func readingOrder(_ frames: [CGRect], rightToLeft: Bool) -> [Int] {
        var lines: [[Int]] = []
        var lineEnd = -CGFloat.infinity
        for index in frames.indices.sorted(by: { frames[$0].minY < frames[$1].minY }) {
            if frames[index].minY < lineEnd, !lines.isEmpty {
                lines[lines.count - 1].append(index)
            } else {
                lines.append([index])
                lineEnd = frames[index].midY
            }
        }
        return lines.flatMap { line in
            line.sorted { rightToLeft ? frames[$0].maxX > frames[$1].maxX : frames[$0].minX < frames[$1].minX }
        }
    }
}

/// The next item for a custom rotor: the first range after (or before)
/// the current position, in a list sorted by location.
enum RotorSearch {
    static func next(after location: Int?, forward: Bool, in ranges: [NSRange]) -> NSRange? {
        guard let location else { return forward ? ranges.first : ranges.last }
        return forward ? ranges.first { $0.location > location } : ranges.last { $0.location < location }
    }
}

/// When a change is worth saying out loud. Pure, so the tests check it
/// without VoiceOver.
enum AnnouncementPolicy {
    /// "Saved" at most this often: autosave runs after every pause.
    static let savedInterval: TimeInterval = 60

    static func announcesSaved(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= savedInterval
    }

    /// What the sync status says out loud, given the last one said. Only
    /// trouble and its end are news: "Sending 3 changes" is not, and
    /// neither is the Syncing that every edit starts.
    static func sync(lastSpoken: SyncHealth?, now health: SyncHealth) -> String? {
        let troubled = lastSpoken.map(isTrouble) ?? false
        switch health {
        case .off, .sending, .connecting:
            return nil
        case .upToDate:
            return troubled ? AL.tr("Sync: up to date") : nil
        case .offline:
            return lastSpoken.map(isOffline) == true ? nil : AL.tr("Sync: offline")
        case .attention(let message):
            if case .attention(let old)? = lastSpoken, old == message { return nil }
            return message.map { AL.tr("Sync needs attention: \($0)") } ?? AL.tr("Sync needs attention")
        }
    }

    /// The tool is said when it changes (UI-20 item 11), also from a
    /// pencil's double tap or squeeze or a shortcut, but not when the
    /// editor opens.
    static func announcesTool(previous: EditorTool?, next: EditorTool) -> Bool {
        guard let previous else { return false }
        return previous != next
    }

    /// "New content from …" at most this often while a page is on screen
    /// (UI-20, live changes): never once per stroke.
    static let remoteInterval: TimeInterval = 30

    static func announcesRemote(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        return now.timeIntervalSince(last) >= remoteInterval
    }

    /// "New content from Galaxy Tab", or "from another device" when the
    /// device is not known (a removed one, or a change without sync's name).
    static func remoteContent(deviceName: String?) -> String {
        let name = deviceName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? AL.tr("New content from another device") : AL.tr("New content from \(name)")
    }

    private static func isTrouble(_ health: SyncHealth) -> Bool {
        switch health {
        case .offline, .attention: true
        default: false
        }
    }

    private static func isOffline(_ health: SyncHealth) -> Bool {
        if case .offline = health { return true }
        return false
    }
}

/// Says things to VoiceOver. Quiet when VoiceOver is off.
@MainActor
enum Announcer {
    private static var lastSaved: Date?

    static func say(_ text: String, important: Bool = false) {
        // Nothing of the library is said over the lock screen, which speaks for itself.
        guard UIAccessibility.isVoiceOverRunning, !text.isEmpty, !AppLockController.shared.isLocked else { return }
        var string = AttributedString(text)
        string.accessibilitySpeechAnnouncementPriority = important ? .high : .low
        AccessibilityNotification.Announcement(string).post()
    }

    /// An autosave finished.
    static func saved(now: Date = .now) {
        guard AnnouncementPolicy.announcesSaved(last: lastSaved, now: now) else { return }
        lastSaved = now
        say(AL.tr("Saved"))
    }

    private static var lastSync: SyncHealth?

    /// The editor's tool changed (UI-20 item 11), unless Settings ›
    /// Accessibility turned it off.
    static func tool(_ tool: EditorTool, previous: EditorTool?) {
        guard AppSettings.shared.announceToolChanges,
              AnnouncementPolicy.announcesTool(previous: previous, next: tool) else { return }
        say(tool.spokenName)
    }

    /// Another device added to the page on screen; the caller keeps it to
    /// once per `AnnouncementPolicy.remoteInterval`.
    static func remoteContent(deviceName: String?) {
        guard AppSettings.shared.announceRemoteChanges else { return }
        say(AnnouncementPolicy.remoteContent(deviceName: deviceName))
    }

    /// The library's sync status changed.
    static func sync(_ health: SyncHealth) {
        guard let text = AnnouncementPolicy.sync(lastSpoken: lastSync, now: health) else { return }
        lastSync = health
        say(text)
    }
}

extension EditorTool {
    /// The tool's name as the toolbar says it, for the screen reader.
    var spokenName: String {
        switch self {
        case .pen(let pen): pen.name
        case .eraser: L10n.tr("Eraser")
        case .lasso: L10n.tr("Lasso")
        case .shape: CanvasL10n.tr("Shapes")
        case .text: CanvasL10n.tr("Text")
        case .connector: CanvasL10n.tr("Connector")
        case .space: CanvasL10n.tr("Insert space")
        case .laser: CanvasL10n.tr("Laser")
        }
    }
}

/// One line (or `lines`) at the usual text sizes; at the accessibility
/// sizes the text wraps instead of being cut off (UI-21).
private struct WrapsAtLargeSizes: ViewModifier {
    let lines: Int

    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        content.lineLimit(size.isAccessibilitySize ? nil : lines)
    }
}

extension View {
    /// `.lineLimit(lines)` that lets go at the accessibility text sizes.
    func lineLimit(wrappingAtLargeSizes lines: Int) -> some View {
        modifier(WrapsAtLargeSizes(lines: lines))
    }
}

extension View {
    /// UI-21 item 3: toolbar buttons stop growing at 1.5 times the text
    /// size, so at the accessibility sizes a long press shows the button's
    /// name large in the system's Large Content Viewer.
    func largeToolbarLabel(_ label: Text) -> some View {
        accessibilityShowsLargeContentViewer { label }
    }

    func largeToolbarLabel(_ label: String) -> some View {
        largeToolbarLabel(Text(verbatim: label))
    }
}

/// A sheet's heights: half and whole, but only whole at the accessibility text sizes, where half a screen holds a
/// line or two and the rest starts out of sight (M12h iPhone, largest text: the views' empty text, Listen's title).
private struct InkSheetDetents: ViewModifier {
    @Environment(\.dynamicTypeSize) private var size

    func body(content: Content) -> some View {
        content.presentationDetents(size.isAccessibilitySize ? [.large] : [.medium, .large])
    }
}

extension View {
    /// `.presentationDetents([.medium, .large])`, whole only at the accessibility text sizes.
    func inkSheetDetents() -> some View {
        modifier(InkSheetDetents())
    }
}
