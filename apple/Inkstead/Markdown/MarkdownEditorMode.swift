// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// How the editor shows a note (#184, owner decision 10A). Both edit the same plain Markdown
/// file; the mode is only how the editor shows it.
enum MarkdownEditorMode: String, CaseIterable, Identifiable {
    /// Like a notes app: no marks, a row of worded buttons.
    case simple
    /// The full editor: Live, Source and Reading, the insert menu, the full formatting bar. The
    /// default, as on Android with Lumen: Lumen's Live view is the Advanced editor.
    case advanced

    var id: String { rawValue }
}

/// Which editor a note opens in: its own choice if it has one, else the device default, else
/// Advanced. Both are app preferences on this device, keyed by the note's library path.
struct MarkdownEditorModeStore {
    static let defaultKey = "markdown.editorMode"
    /// The editor a device opens notes in before anyone chooses: Advanced, as on Android (#184).
    static let fallback = MarkdownEditorMode.advanced
    static func overrideKey(_ path: String) -> String { "markdown.editorMode." + path }

    var defaults: UserDefaults = .standard

    /// The device default from More › Editor with "Use for every note", or Settings › Markdown.
    var deviceDefault: MarkdownEditorMode {
        get { defaults.string(forKey: Self.defaultKey).flatMap(MarkdownEditorMode.init(rawValue:)) ?? Self.fallback }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.defaultKey) }
    }

    /// This note's own choice, nil when it follows the device default.
    func override(for path: String) -> MarkdownEditorMode? {
        defaults.string(forKey: Self.overrideKey(path)).flatMap(MarkdownEditorMode.init(rawValue:))
    }

    /// The mode a note opens in.
    func openMode(for path: String) -> MarkdownEditorMode {
        override(for: path) ?? deviceDefault
    }

    /// The choice from the mode sheet. With "Use for every note" on it becomes the device
    /// default and this note follows it again; with it off it holds for this note only.
    func choose(_ mode: MarkdownEditorMode, for path: String, forEveryNote: Bool) {
        if forEveryNote {
            deviceDefault = mode
            defaults.removeObject(forKey: Self.overrideKey(path))
        } else {
            defaults.set(mode.rawValue, forKey: Self.overrideKey(path))
        }
    }

    /// Settings › Markdown › Restore defaults: Advanced again; notes switched on their own keep
    /// their choice.
    func restoreDefault() {
        defaults.removeObject(forKey: Self.defaultKey)
    }

    /// Keeps a note's own choice when it gets a new path (rename, move).
    func moveOverride(from oldPath: String, to newPath: String) {
        guard oldPath != newPath, let stored = defaults.string(forKey: Self.overrideKey(oldPath)) else { return }
        defaults.set(stored, forKey: Self.overrideKey(newPath))
        defaults.removeObject(forKey: Self.overrideKey(oldPath))
    }
}

/// The text styles of the Aa button in Simple: the line's heading level or a quote, as the
/// heading control of the full bar offers them.
enum SimpleTextStyle: String, CaseIterable, Identifiable {
    case title, heading, subheading, body, quote

    var id: String { rawValue }

    /// The Markdown at the start of the line.
    var prefix: String {
        switch self {
        case .title: "# "
        case .heading: "## "
        case .subheading: "### "
        case .body: ""
        case .quote: "> "
        }
    }

    var titleKey: String.LocalizationValue {
        switch self {
        case .title: "Title"
        case .heading: "Heading"
        case .subheading: "Subheading"
        case .body: "Body"
        case .quote: "Quote"
        }
    }

    /// The style of the line at `location`.
    static func current(in text: String, at location: Int) -> SimpleTextStyle {
        let ns = text as NSString
        guard ns.length > 0 else { return .body }
        let line = ns.substring(with: MarkdownText.lineRange(in: ns, at: min(max(location, 0), ns.length)))
        return style(ofLine: line).style
    }

    /// The style of a line and the length of its marker (in UTF-16 units).
    static func style(ofLine line: String) -> (style: SimpleTextStyle, markerLength: Int) {
        if line.hasPrefix("> ") { return (.quote, 2) }
        let marks = line.prefix { $0 == "#" }.count
        guard (1...6).contains(marks), line.dropFirst(marks).first == " " else { return (.body, 0) }
        switch marks {
        case 1: return (.title, 2)
        case 2: return (.heading, 3)
        default: return (.subheading, marks + 1)
        }
    }

    /// Sets every selected line to `style`, in place of the heading or quote marker it had.
    static func edit(_ style: SimpleTextStyle, text: String, selection: NSRange) -> MarkdownFormatting.Edit {
        let ns = text as NSString
        let first = MarkdownText.lineRange(in: ns, at: min(selection.location, ns.length))
        let last = MarkdownText.lineRange(in: ns, at: min(selection.location + selection.length, ns.length))
        let block = NSRange(location: first.location, length: last.location + last.length - first.location)
        let lines = ns.substring(with: block).components(separatedBy: "\n")
        var firstDelta = 0
        let changed = lines.enumerated().map { index, line -> String in
            let marker = Self.style(ofLine: line).markerLength
            let rest = (line as NSString).substring(from: marker)
            if index == 0 { firstDelta = (style.prefix as NSString).length - marker }
            return style.prefix + rest
        }.joined(separator: "\n")
        if lines.count == 1 {
            let location = max(block.location, selection.location + firstDelta)
            return MarkdownFormatting.Edit(range: block, replacement: changed,
                                           selection: NSRange(location: location, length: selection.length))
        }
        return MarkdownFormatting.Edit(range: block, replacement: changed,
                                       selection: NSRange(location: block.location, length: (changed as NSString).length))
    }
}
