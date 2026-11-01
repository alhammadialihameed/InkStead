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

    /// "12 strokes" and, when the core recognized the handwriting, what it
    /// says. The stroke count comes first: UI tests read it.
    static func value(strokes: Int, recognized: String?) -> String {
        let count = strokes == 0 ? AL.tr("Empty page") : CanvasL10n.format("%lld strokes", strokes)
        let text = recognized.map { spoken($0) } ?? ""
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
        guard UIAccessibility.isVoiceOverRunning, !text.isEmpty else { return }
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

    /// The library's sync status changed.
    static func sync(_ health: SyncHealth) {
        guard let text = AnnouncementPolicy.sync(lastSpoken: lastSync, now: health) else { return }
        lastSync = health
        say(text)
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
