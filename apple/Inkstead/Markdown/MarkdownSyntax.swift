// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The parts of a wikilink or embed: `[[Note#Heading|alias]]`.
struct WikiLink: Equatable {
    var target: String
    var heading: String?
    var alias: String?
    var isEmbed: Bool

    /// Parses the source of a link, with or without the brackets:
    /// `[[Note]]`, `![[photo.png|300]]`, `Note#Heading|alias`.
    init?(source: String) {
        var text = source.trimmingCharacters(in: .whitespaces)
        isEmbed = text.hasPrefix("!")
        if isEmbed { text.removeFirst() }
        if text.hasPrefix("[[") { text.removeFirst(2) }
        if text.hasSuffix("]]") { text.removeLast(2) }
        guard !text.isEmpty else { return nil }

        var body = text
        if let bar = body.firstIndex(of: "|") {
            let alias = String(body[body.index(after: bar)...]).trimmingCharacters(in: .whitespaces)
            self.alias = alias.isEmpty ? nil : alias
            body = String(body[..<bar])
        } else {
            alias = nil
        }
        if let hash = body.firstIndex(of: "#") {
            let heading = String(body[body.index(after: hash)...]).trimmingCharacters(in: .whitespaces)
            self.heading = heading.isEmpty ? nil : heading
            body = String(body[..<hash])
        } else {
            heading = nil
        }
        target = body.trimmingCharacters(in: .whitespaces)
    }

    /// What the link shows in place: the alias, else the target's last name.
    var displayText: String {
        if let alias { return alias }
        let name = LibraryPath.lastComponent(target)
        if let heading { return name.isEmpty ? heading : "\(name) › \(heading)" }
        return name
    }
}

/// Small helpers on Markdown source, in UTF-16 offsets.
enum MarkdownText {
    /// The range of the line holding `location`, without its line break.
    static func lineRange(in text: NSString, at location: Int) -> NSRange {
        let clamped = min(max(0, location), text.length)
        var start = 0, end = 0, contentsEnd = 0
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: clamped, length: 0))
        return NSRange(location: start, length: contentsEnd - start)
    }

    /// The range of line `number` (0-based), or nil past the end.
    static func rangeOfLine(_ number: Int, in text: NSString) -> NSRange? {
        guard number >= 0 else { return nil }
        var location = 0
        var line = 0
        while true {
            var start = 0, end = 0, contentsEnd = 0
            text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            if line == number { return NSRange(location: start, length: contentsEnd - start) }
            if end >= text.length {
                // A final line break starts one more, empty line.
                if end > contentsEnd, line + 1 == number { return NSRange(location: text.length, length: 0) }
                return nil
            }
            location = end
            line += 1
        }
    }

    /// The 0-based line number of `location`.
    static func lineNumber(in text: NSString, at location: Int) -> Int {
        let clamped = min(max(0, location), text.length)
        var count = 0
        var index = 0
        while index < clamped {
            let c = text.character(at: index)
            if c == 0x0A { count += 1 }
            index += 1
        }
        return count
    }

    /// The text of an unfinished `[[` link right before `location`, or nil.
    /// "[[Bio" gives "Bio"; a closed link or a line break gives nil.
    static func openWikilinkQuery(in text: NSString, before location: Int) -> (query: String, start: Int)? {
        // UIKit reports the new selection before the text change reaches the
        // model, so the location can run past the end of the text it has.
        let location = min(max(0, location), text.length)
        let line = lineRange(in: text, at: location)
        let prefix = text.substring(with: NSRange(location: line.location, length: max(0, location - line.location))) as NSString
        let open = prefix.range(of: "[[", options: .backwards)
        guard open.location != NSNotFound else { return nil }
        let after = prefix.substring(from: open.location + 2)
        guard !after.contains("]]"), !after.contains("|"), !after.contains("#") else { return nil }
        return (after, line.location + open.location + 2)
    }
}

/// Edits the formatting bar makes: wrap the selection or change line prefixes.
enum MarkdownFormatting {
    struct Edit: Equatable {
        /// The range to replace, in the text before the edit.
        var range: NSRange
        var replacement: String
        /// The selection after the edit.
        var selection: NSRange
    }

    enum Action: String, CaseIterable, Identifiable {
        case heading, bold, italic, strike, highlight, code, link, wikilink, task, bullet, numbered, quote
        var id: String { rawValue }
    }

    static func edit(_ action: Action, text: String, selection: NSRange) -> Edit {
        switch action {
        case .bold: return wrap(text: text, selection: selection, marker: "**")
        case .italic: return wrap(text: text, selection: selection, marker: "*")
        case .strike: return wrap(text: text, selection: selection, marker: "~~")
        case .highlight: return wrap(text: text, selection: selection, marker: "==")
        case .code: return wrap(text: text, selection: selection, marker: "`")
        case .wikilink: return wrap(text: text, selection: selection, open: "[[", close: "]]")
        case .link: return link(text: text, selection: selection)
        case .heading: return heading(text: text, selection: selection)
        case .task: return togglePrefix(text: text, selection: selection, prefix: "- [ ] ")
        case .bullet: return togglePrefix(text: text, selection: selection, prefix: "- ")
        case .numbered: return togglePrefix(text: text, selection: selection, prefix: "1. ")
        case .quote: return togglePrefix(text: text, selection: selection, prefix: "> ")
        }
    }

    static func wrap(text: String, selection: NSRange, marker: String) -> Edit {
        wrap(text: text, selection: selection, open: marker, close: marker)
    }

    /// Wraps the selection in `open` and `close`, or removes them when the
    /// selection is already wrapped. With no selection the cursor lands
    /// between the markers.
    static func wrap(text: String, selection: NSRange, open: String, close: String) -> Edit {
        let ns = text as NSString
        let openLength = (open as NSString).length
        let closeLength = (close as NSString).length
        let selected = ns.substring(with: selection)

        // Already wrapped just outside the selection: unwrap.
        if selection.location >= openLength, selection.location + selection.length + closeLength <= ns.length {
            let before = ns.substring(with: NSRange(location: selection.location - openLength, length: openLength))
            let after = ns.substring(with: NSRange(location: selection.location + selection.length, length: closeLength))
            if before == open, after == close {
                let outer = NSRange(location: selection.location - openLength, length: selection.length + openLength + closeLength)
                return Edit(range: outer, replacement: selected,
                            selection: NSRange(location: outer.location, length: selection.length))
            }
        }
        // The selection includes the markers: unwrap.
        if selected.hasPrefix(open), selected.hasSuffix(close), (selected as NSString).length >= openLength + closeLength {
            let inner = (selected as NSString).substring(with: NSRange(location: openLength, length: (selected as NSString).length - openLength - closeLength))
            return Edit(range: selection, replacement: inner,
                        selection: NSRange(location: selection.location, length: (inner as NSString).length))
        }
        return Edit(range: selection, replacement: open + selected + close,
                    selection: NSRange(location: selection.location + openLength, length: selection.length))
    }

    static func link(text: String, selection: NSRange) -> Edit {
        let ns = text as NSString
        let selected = ns.substring(with: selection)
        if selected.isEmpty {
            return Edit(range: selection, replacement: "[](url)", selection: NSRange(location: selection.location + 1, length: 0))
        }
        let replacement = "[\(selected)](url)"
        let urlStart = selection.location + (selected as NSString).length + 3
        return Edit(range: selection, replacement: replacement, selection: NSRange(location: urlStart, length: 3))
    }

    /// Cycles the heading level of the line: none, #, ##, ###, none.
    static func heading(text: String, selection: NSRange) -> Edit {
        let ns = text as NSString
        let line = MarkdownText.lineRange(in: ns, at: selection.location)
        let content = ns.substring(with: line)
        var level = 0
        for c in content {
            if c == "#" { level += 1 } else { break }
        }
        let hasSpace = level > 0 && content.dropFirst(level).first == " "
        let currentPrefixLength = level > 0 && hasSpace ? level + 1 : 0
        let nextLevel = currentPrefixLength == 0 ? 1 : (level >= 3 ? 0 : level + 1)
        let newPrefix = nextLevel == 0 ? "" : String(repeating: "#", count: nextLevel) + " "
        let delta = (newPrefix as NSString).length - currentPrefixLength
        return Edit(
            range: NSRange(location: line.location, length: currentPrefixLength),
            replacement: newPrefix,
            selection: NSRange(location: max(line.location, selection.location + delta), length: selection.length)
        )
    }

    /// Adds `prefix` to every selected line, or removes it when all of them have it.
    static func togglePrefix(text: String, selection: NSRange, prefix: String) -> Edit {
        let ns = text as NSString
        let first = MarkdownText.lineRange(in: ns, at: selection.location)
        let last = MarkdownText.lineRange(in: ns, at: selection.location + selection.length)
        let block = NSRange(location: first.location, length: last.location + last.length - first.location)
        let lines = ns.substring(with: block).components(separatedBy: "\n")
        let allHave = lines.allSatisfy { $0.hasPrefix(prefix) }
        let changed = lines.map { line -> String in
            if allHave { return String(line.dropFirst(prefix.count)) }
            return prefix + stripListPrefix(line)
        }.joined(separator: "\n")
        let newLength = (changed as NSString).length
        if lines.count == 1 {
            let delta = newLength - block.length
            return Edit(range: block, replacement: changed,
                        selection: NSRange(location: max(block.location, selection.location + delta), length: selection.length))
        }
        return Edit(range: block, replacement: changed, selection: NSRange(location: block.location, length: newLength))
    }

    /// The line without a leading list, task or quote marker, so switching
    /// from a bullet to a task does not stack markers.
    private static func stripListPrefix(_ line: String) -> String {
        for marker in ["- [ ] ", "- [x] ", "- [X] ", "- ", "* ", "+ ", "> "] where line.hasPrefix(marker) {
            return String(line.dropFirst(marker.count))
        }
        if let match = line.range(of: #"^\d+[.)] "#, options: .regularExpression) {
            return String(line[match.upperBound...])
        }
        return line
    }

    /// What Enter inserts after a list line: the next marker, "" when the
    /// item is empty (Enter ends the list), or nil when it is not a list line.
    static func continuation(forLine line: String) -> String? {
        let indent = String(line.prefix { $0 == " " || $0 == "\t" })
        func isEmpty(after range: Range<String.Index>) -> Bool {
            line[range.upperBound...].trimmingCharacters(in: .whitespaces).isEmpty
        }
        if let range = line.range(of: #"^\s*- \[[ xX]\] "#, options: .regularExpression) {
            return isEmpty(after: range) ? "" : indent + "- [ ] "
        }
        if let range = line.range(of: #"^\s*[-*+] "#, options: .regularExpression) {
            return isEmpty(after: range) ? "" : String(line[range])
        }
        if let range = line.range(of: #"^\s*\d+[.)] "#, options: .regularExpression) {
            if isEmpty(after: range) { return "" }
            let marker = line[range].dropFirst(indent.count)
            let number = Int(marker.prefix { $0.isNumber }) ?? 0
            let close = marker.contains(")") ? ")" : "."
            return indent + "\(number + 1)" + close + " "
        }
        if let range = line.range(of: #"^> "#, options: .regularExpression) {
            return isEmpty(after: range) ? "" : "> "
        }
        return nil
    }
}

/// Search snippets mark matches with U+0002 before and U+0003 after.
enum SnippetText {
    struct Part: Equatable {
        var text: String
        var isMatch: Bool
    }

    static func parts(_ snippet: String) -> [Part] {
        var result: [Part] = []
        var current = ""
        var inMatch = false
        for scalar in snippet.unicodeScalars {
            if scalar == "\u{2}" || scalar == "\u{3}" {
                if !current.isEmpty { result.append(Part(text: current, isMatch: inMatch)) }
                current = ""
                inMatch = scalar == "\u{2}"
            } else {
                current.unicodeScalars.append(scalar)
            }
        }
        if !current.isEmpty { result.append(Part(text: current, isMatch: inMatch)) }
        return result
    }

    static func plain(_ snippet: String) -> String {
        snippet.replacingOccurrences(of: "\u{2}", with: "").replacingOccurrences(of: "\u{3}", with: "")
    }
}

/// What a note's tile shows: the first lines of the body and its tags.
enum MarkdownPreview {
    /// The text without the YAML front matter.
    static func body(_ text: String) -> String {
        guard text.hasPrefix("---\n") || text.hasPrefix("---\r\n") else { return text }
        let lines = text.components(separatedBy: "\n")
        guard let end = lines.dropFirst().firstIndex(where: {
            let line = $0.trimmingCharacters(in: .whitespaces)
            return line == "---" || line == "..."
        }) else { return text }
        return lines[(end + 1)...].joined(separator: "\n")
    }

    /// Up to `count` non-empty lines with the Markdown markers taken off.
    /// A first heading equal to `title` is skipped, since the tile shows the
    /// title already. HTML comments are left out: the editor never shows them, and Voice writes one before each
    /// message (`<!-- inkstead:text id=… -->`), which the iPad tiles showed as text (train 5).
    static func lines(_ text: String, count: Int = 3, title: String? = nil) -> [String] {
        var result: [String] = []
        var inCode = false
        var inComment = false
        var isFirst = true
        for raw in body(text).components(separatedBy: "\n") {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if !inCode, inComment || line.contains("<!--") {
                (line, inComment) = withoutComments(line, open: inComment)
                line = line.trimmingCharacters(in: .whitespaces)
            }
            if line.hasPrefix("```") || line.hasPrefix("~~~") { inCode.toggle(); isFirst = false; continue }
            if inCode || line.isEmpty { continue }
            let isHeading = line.range(of: #"^#{1,6}\s+"#, options: .regularExpression) != nil
            if line.range(of: #"^(#{1,6}|>|[-*+]|\d+[.)])\s+"#, options: .regularExpression) != nil {
                line = line.replacingOccurrences(of: #"^(#{1,6}|>|[-*+]|\d+[.)])\s+(\[[ xX]\]\s+)?"#, with: "", options: .regularExpression)
            }
            line = line.replacingOccurrences(of: #"\*\*|__|~~|==|`"#, with: "", options: .regularExpression)
            line = line.replacingOccurrences(of: #"!?\[\[([^\]|]*\|)?([^\]]*)\]\]"#, with: "$2", options: .regularExpression)
            if line.isEmpty { continue }
            defer { isFirst = false }
            if isFirst, isHeading, let title, isSameTitle(line, title) { continue }
            result.append(line)
            if result.count == count { break }
        }
        return result
    }

    /// The line without its HTML comments, and whether a comment block is still open at its end. `open`: the line
    /// starts inside a comment that an earlier line began. As in CommonMark, only a comment that starts a line
    /// runs on to later lines; an unclosed `<!--` inside a line stays text.
    private static func withoutComments(_ line: String, open: Bool) -> (String, Bool) {
        var rest = Substring(line)
        if open {
            guard let end = rest.range(of: "-->") else { return ("", true) }
            rest = rest[end.upperBound...]
        }
        var kept = ""
        while let start = rest.range(of: "<!--") {
            guard let end = rest[start.upperBound...].range(of: "-->") else {
                let startsLine = !open && kept.isEmpty && rest[..<start.lowerBound].allSatisfy(\.isWhitespace)
                if startsLine { return ("", true) }
                break
            }
            kept += rest[..<start.lowerBound]
            rest = rest[end.upperBound...]
        }
        return (kept + rest, false)
    }

    /// A heading matches the title when they differ only in case and
    /// surrounding spaces, or by trailing `#` of a closed ATX heading.
    private static func isSameTitle(_ heading: String, _ title: String) -> Bool {
        let clean = heading.replacingOccurrences(of: #"\s+#+$"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        return clean.compare(title.trimmingCharacters(in: .whitespaces), options: [.caseInsensitive]) == .orderedSame
    }

    /// The first `count` tags in the text, with `#`.
    static func tags(_ text: String, count: Int = 2) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"(?<![^\s(])#[\p{L}_/\-][\p{L}\p{N}_/\-]*"#) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .prefix(count).map { ns.substring(with: $0.range) }
    }
}
