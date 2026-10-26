// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// A small Markdown reader for the in-memory stub core. The real parsing is in
// the Rust core (comrak); this covers enough of the same contract for the app
// to work and be tested without it: line-based spans, a plain reading view,
// front matter, tags and wikilinks. It is not meant to match comrak exactly.

enum StubMarkdown {
    // MARK: Spans

    private static func regex(_ pattern: String) -> NSRegularExpression {
        // The patterns are constants; a failure is a programming error.
        // swiftlint:disable:next force_try
        try! NSRegularExpression(pattern: pattern, options: [])
    }

    private static let headingRegex = regex(#"^(#{1,6})[ \t]"#)
    private static let quoteRegex = regex(#"^>[ \t]?"#)
    private static let listRegex = regex(#"^([ \t]*)([-*+]|\d+[.)])[ \t]"#)
    private static let taskRegex = regex(#"^\[([ xX])\][ \t]"#)
    private static let ruleRegex = regex(#"^(\*{3,}|-{3,}|_{3,})[ \t]*$"#)
    private static let inlineCodeRegex = regex(#"`[^`\n]+`"#)
    private static let embedRegex = regex(#"!\[\[[^\]\n]+\]\]"#)
    private static let wikilinkRegex = regex(#"(?<!!)\[\[[^\]\n]+\]\]"#)
    private static let boldRegex = regex(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
    private static let italicRegex = regex(#"(?<![*_\w])([*_])(?=[^\s*_])(.+?)(?<=[^\s*_])\1(?![*_\w])"#)
    private static let strikeRegex = regex(#"~~(?=\S)(.+?)(?<=\S)~~"#)
    private static let highlightRegex = regex(#"==(?=\S)(.+?)(?<=\S)=="#)
    private static let linkRegex = regex(#"(?<!!)\[([^\]\n]+)\]\(([^)\s]+)\)"#)
    private static let imageRegex = regex(#"!\[([^\]\n]*)\]\(([^)\s]+)\)"#)
    private static let urlRegex = regex(#"https?://[^\s<>)\]]+"#)
    private static let tagRegex = regex(#"(?<![^\s(])#([\p{L}\p{N}_/\-]+)"#)
    private static let commentRegex = regex(#"%%.+?%%"#)
    private static let mathRegex = regex(#"\$(?=\S)[^$\n]+?(?<=\S)\$"#)

    static func spans(_ text: String) -> [MarkdownSpan] {
        let ns = text as NSString
        var spans: [MarkdownSpan] = []
        var location = 0

        func add(_ range: NSRange, _ kind: MarkdownSpanKind, level: Int = 0) {
            guard range.length > 0 else { return }
            spans.append(MarkdownSpan(start: range.location, end: range.location + range.length, kind: kind, level: level))
        }

        // Front matter at the very start.
        if ns.hasPrefix("---\n") || ns.hasPrefix("---\r\n") {
            var probe = MarkdownText.lineRange(in: ns, at: 0)
            var nextStart = lineEnd(ns, probe)
            while nextStart < ns.length {
                probe = MarkdownText.lineRange(in: ns, at: nextStart)
                let line = ns.substring(with: probe)
                if line == "---" || line == "..." {
                    let end = probe.location + probe.length
                    add(NSRange(location: 0, length: end), .frontMatter)
                    location = lineEnd(ns, probe)
                    break
                }
                nextStart = lineEnd(ns, probe)
            }
        }

        var fenceStart: Int?
        var fenceMarker = ""
        while location < ns.length {
            let line = MarkdownText.lineRange(in: ns, at: location)
            let content = ns.substring(with: line)
            let trimmed = content.trimmingCharacters(in: .whitespaces)

            if let start = fenceStart {
                if trimmed.hasPrefix(fenceMarker) {
                    add(NSRange(location: start, length: line.location + line.length - start), .codeBlock)
                    add(line, .syntax)
                    fenceStart = nil
                }
            } else if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                fenceStart = line.location
                fenceMarker = String(trimmed.prefix(3))
                add(line, .syntax)
            } else {
                scanBlock(ns, line: line, add: add)
            }

            let next = lineEnd(ns, line)
            if next <= location { break }
            location = next
        }
        if let start = fenceStart {
            add(NSRange(location: start, length: ns.length - start), .codeBlock)
        }
        return spans.sorted { $0.start == $1.start ? $0.end > $1.end : $0.start < $1.start }
    }

    /// The start of the line after `line`.
    private static func lineEnd(_ ns: NSString, _ line: NSRange) -> Int {
        var start = 0, end = 0, contentsEnd = 0
        ns.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: line.location, length: 0))
        return end
    }

    private static func scanBlock(_ ns: NSString, line: NSRange, add: (NSRange, MarkdownSpanKind, Int) -> Void) {
        let content = ns.substring(with: line) as NSString
        let whole = NSRange(location: 0, length: content.length)
        func shift(_ r: NSRange) -> NSRange { NSRange(location: r.location + line.location, length: r.length) }

        var inlineStart = 0
        if let m = ruleRegex.firstMatch(in: content as String, range: whole) {
            add(shift(m.range), .rule, 0)
            add(shift(m.range), .syntax, 0)
            return
        }
        if let m = headingRegex.firstMatch(in: content as String, range: whole) {
            let level = m.range(at: 1).length
            add(line, .heading, level)
            add(shift(m.range), .syntax, 0)
            inlineStart = m.range.length
        } else if let m = quoteRegex.firstMatch(in: content as String, range: whole) {
            add(line, .quote, 0)
            add(shift(m.range), .syntax, 0)
            inlineStart = m.range.length
        } else if let m = listRegex.firstMatch(in: content as String, range: whole) {
            let indent = m.range(at: 1).length
            add(shift(m.range(at: 2)), .listMarker, indent / 2)
            inlineStart = m.range.length
            let rest = NSRange(location: inlineStart, length: content.length - inlineStart)
            if let t = taskRegex.firstMatch(in: content as String, range: rest) {
                let done = content.substring(with: t.range(at: 1)) != " "
                add(shift(NSRange(location: t.range.location, length: 3)), done ? .taskDone : .taskOpen, 0)
                inlineStart = t.range.location + t.range.length
            }
        } else if content.hasPrefix("|") {
            add(line, .table, 0)
        }

        let scan = NSRange(location: inlineStart, length: content.length - inlineStart)
        var taken: [NSRange] = []
        func free(_ r: NSRange) -> Bool { !taken.contains { NSIntersectionRange($0, r).length > 0 } }

        for m in inlineCodeRegex.matches(in: content as String, range: scan) {
            taken.append(m.range)
            add(shift(m.range), .inlineCode, 0)
            add(shift(NSRange(location: m.range.location, length: 1)), .syntax, 0)
            add(shift(NSRange(location: m.range.location + m.range.length - 1, length: 1)), .syntax, 0)
        }
        for m in commentRegex.matches(in: content as String, range: scan) where free(m.range) {
            taken.append(m.range)
            add(shift(m.range), .comment, 0)
        }
        for m in embedRegex.matches(in: content as String, range: scan) where free(m.range) {
            taken.append(m.range)
            add(shift(m.range), .embed, 0)
            add(shift(NSRange(location: m.range.location, length: 3)), .syntax, 0)
            add(shift(NSRange(location: m.range.location + m.range.length - 2, length: 2)), .syntax, 0)
        }
        for m in wikilinkRegex.matches(in: content as String, range: scan) where free(m.range) {
            taken.append(m.range)
            add(shift(m.range), .wikilink, 0)
            add(shift(NSRange(location: m.range.location, length: 2)), .syntax, 0)
            add(shift(NSRange(location: m.range.location + m.range.length - 2, length: 2)), .syntax, 0)
        }
        for m in imageRegex.matches(in: content as String, range: scan) where free(m.range) {
            taken.append(m.range)
            add(shift(m.range), .embed, 0)
        }
        for m in linkRegex.matches(in: content as String, range: scan) where free(m.range) {
            taken.append(m.range)
            add(shift(m.range), .link, 0)
            add(shift(NSRange(location: m.range.location, length: 1)), .syntax, 0)
            let textEnd = m.range(at: 1).location + m.range(at: 1).length
            add(shift(NSRange(location: textEnd, length: m.range.location + m.range.length - textEnd)), .syntax, 0)
        }
        for m in urlRegex.matches(in: content as String, range: scan) where free(m.range) {
            taken.append(m.range)
            add(shift(m.range), .url, 0)
        }
        for m in mathRegex.matches(in: content as String, range: scan) where free(m.range) {
            taken.append(m.range)
            add(shift(m.range), .math, 0)
        }
        for m in tagRegex.matches(in: content as String, range: scan) where free(m.range) {
            let name = content.substring(with: m.range(at: 1))
            guard name.contains(where: { !$0.isNumber }) else { continue }
            add(shift(m.range), .tag, 0)
        }
        let pairs: [(NSRegularExpression, MarkdownSpanKind, Int)] = [
            (boldRegex, .bold, 2), (strikeRegex, .strike, 2), (highlightRegex, .highlight, 2), (italicRegex, .italic, 1),
        ]
        for (regex, kind, marker) in pairs {
            for m in regex.matches(in: content as String, range: scan) where free(m.range) {
                if kind == .italic, spansBold(m.range, taken: taken) { continue }
                add(shift(m.range), kind, 0)
                add(shift(NSRange(location: m.range.location, length: marker)), .syntax, 0)
                add(shift(NSRange(location: m.range.location + m.range.length - marker, length: marker)), .syntax, 0)
                if kind == .bold { taken.append(NSRange(location: m.range.location, length: marker)) }
                if kind == .bold { taken.append(NSRange(location: m.range.location + m.range.length - marker, length: marker)) }
            }
        }
    }

    private static func spansBold(_ range: NSRange, taken: [NSRange]) -> Bool {
        taken.contains { NSIntersectionRange($0, range).length > 0 }
    }

    // MARK: Front matter

    /// The front matter body (without the `---` lines), or nil.
    static func frontMatter(_ text: String) -> String? {
        var lines = text.components(separatedBy: "\n").map { $0.hasSuffix("\r") ? String($0.dropLast()) : $0 }
        guard lines.first == "---" else { return nil }
        lines.removeFirst()
        guard let end = lines.firstIndex(where: { $0 == "---" || $0 == "..." }) else { return nil }
        return lines[..<end].joined(separator: "\n")
    }

    /// The text after the front matter.
    static func body(_ text: String) -> String {
        MarkdownPreview.body(text)
    }

    /// Scalars and lists from simple YAML: `key: value`, `key: [a, b]` and
    /// `key:` followed by `- item` lines. Lists come back as JSON arrays.
    static func properties(_ text: String) -> [PropertyEntry] {
        guard let yaml = frontMatter(text) else { return [] }
        var result: [PropertyEntry] = []
        var listKey: String?
        var listItems: [String] = []

        func flushList() {
            if let key = listKey { result.append(PropertyEntry(key: key, value: json(listItems))) }
            listKey = nil
            listItems = []
        }

        for raw in yaml.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            if line.hasPrefix("- "), listKey != nil {
                listItems.append(unquote(String(line.dropFirst(2))))
                continue
            }
            flushList()
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            let value = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            if value.isEmpty {
                listKey = key
            } else if value.hasPrefix("["), value.hasSuffix("]") {
                let items = value.dropFirst().dropLast().split(separator: ",")
                    .map { unquote($0.trimmingCharacters(in: .whitespaces)) }
                    .filter { !$0.isEmpty }
                result.append(PropertyEntry(key: key, value: json(items)))
            } else {
                result.append(PropertyEntry(key: key, value: unquote(value)))
            }
        }
        flushList()
        return result
    }

    private static func unquote(_ value: String) -> String {
        if value.count >= 2, let first = value.first, first == "\"" || first == "'", value.last == first {
            return String(value.dropFirst().dropLast())
        }
        return value
    }

    private static func json(_ items: [String]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: items),
              let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    // MARK: Tags and links

    /// Tags in the text and in the `tags` property, lowercased, without `#`.
    static func tags(_ text: String) -> Set<String> {
        var result = Set<String>()
        for span in spans(text) where span.kind == .tag {
            let raw = (text as NSString).substring(with: span.range)
            result.insert(String(raw.dropFirst()).lowercased())
        }
        for property in properties(text) where property.key == "tags" || property.key == "tag" {
            for value in property.listValues {
                let tag = value.hasPrefix("#") ? String(value.dropFirst()) : value
                if !tag.isEmpty { result.insert(tag.lowercased()) }
            }
        }
        return result
    }

    /// Wikilinks and embeds with the line they are on.
    static func links(_ text: String) -> [(link: WikiLink, line: Int)] {
        let ns = text as NSString
        return spans(text).compactMap { span -> (WikiLink, Int)? in
            guard span.kind == .wikilink || span.kind == .embed else { return nil }
            guard let link = WikiLink(source: ns.substring(with: span.range)) else { return nil }
            return (link, MarkdownText.lineNumber(in: ns, at: span.start))
        }
    }

    // MARK: Reading view

    /// A plain HTML rendering for the reading view. `resolve` maps a link
    /// target to a library path, or nil when the note is missing.
    static func html(_ text: String, resolve: (String) -> String?) -> String {
        var html = ""
        var inList: String?
        var inCode = false
        var paragraph: [String] = []

        func closeParagraph() {
            if !paragraph.isEmpty {
                html += "<p>" + paragraph.joined(separator: "<br>") + "</p>\n"
                paragraph = []
            }
        }
        func closeList() {
            if let tag = inList { html += "</\(tag)>\n" }
            inList = nil
        }

        for line in body(text).components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if inCode {
                if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                    html += "</code></pre>\n"
                    inCode = false
                } else {
                    html += escape(line) + "\n"
                }
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                closeParagraph(); closeList()
                html += "<pre><code>"
                inCode = true
                continue
            }
            if trimmed.isEmpty {
                closeParagraph(); closeList()
                continue
            }
            if let m = headingRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                closeParagraph(); closeList()
                let level = m.range(at: 1).length
                let content = (line as NSString).substring(from: m.range.length)
                html += "<h\(level)>\(inline(content, resolve: resolve))</h\(level)>\n"
                continue
            }
            if ruleRegex.firstMatch(in: trimmed, range: NSRange(location: 0, length: (trimmed as NSString).length)) != nil {
                closeParagraph(); closeList()
                html += "<hr>\n"
                continue
            }
            if trimmed.hasPrefix(">") {
                closeParagraph(); closeList()
                let content = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                html += "<blockquote><p>\(inline(content, resolve: resolve))</p></blockquote>\n"
                continue
            }
            if let m = listRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) {
                closeParagraph()
                let marker = (line as NSString).substring(with: m.range(at: 2))
                let tag = marker.first?.isNumber == true ? "ol" : "ul"
                if inList != tag { closeList(); html += "<\(tag)>\n"; inList = tag }
                var content = (line as NSString).substring(from: m.range.length)
                var box = ""
                if content.hasPrefix("[ ] ") {
                    box = "<input type=\"checkbox\" disabled> "
                    content.removeFirst(4)
                } else if content.hasPrefix("[x] ") || content.hasPrefix("[X] ") {
                    box = "<input type=\"checkbox\" checked disabled> "
                    content.removeFirst(4)
                }
                html += "<li>\(box)\(inline(content, resolve: resolve))</li>\n"
                continue
            }
            closeList()
            paragraph.append(inline(line, resolve: resolve))
        }
        closeParagraph(); closeList()
        if inCode { html += "</code></pre>\n" }
        return html
    }

    private static func escape(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func query(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+#?")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    /// Inline Markdown to HTML. The text is escaped first, so the patterns
    /// run on escaped text; none of them use `&`, `<` or `>`.
    private static func inline(_ text: String, resolve: (String) -> String?) -> String {
        var out = escape(text)
        func replace(_ regex: NSRegularExpression, _ transform: ([String]) -> String) {
            let ns = out as NSString
            var result = ""
            var last = 0
            for m in regex.matches(in: out, range: NSRange(location: 0, length: ns.length)) {
                result += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                let groups = (0..<m.numberOfRanges).map { i -> String in
                    let r = m.range(at: i)
                    return r.location == NSNotFound ? "" : ns.substring(with: r)
                }
                result += transform(groups)
                last = m.range.location + m.range.length
            }
            result += ns.substring(from: last)
            out = result
        }
        replace(inlineCodeRegex) { "<code>\($0[0].dropFirst().dropLast())</code>" }
        replace(embedRegex) { groups in
            guard let link = WikiLink(source: groups[0]) else { return groups[0] }
            return "<span class=\"embed\">\(link.displayText)</span>"
        }
        replace(wikilinkRegex) { groups in
            guard let link = WikiLink(source: groups[0]) else { return groups[0] }
            if let path = resolve(link.target) {
                return "<a href=\"inkstead://open?path=\(query(path))\">\(link.displayText)</a>"
            }
            return "<a class=\"unresolved\" href=\"inkstead://open?create=\(query(link.target))\">\(link.displayText)</a>"
        }
        replace(linkRegex) { "<a href=\"\($0[2])\">\($0[1])</a>" }
        replace(boldRegex) { "<strong>\($0[2])</strong>" }
        replace(strikeRegex) { "<del>\($0[1])</del>" }
        replace(highlightRegex) { "<mark>\($0[1])</mark>" }
        replace(italicRegex) { "<em>\($0[2])</em>" }
        replace(tagRegex) { groups in
            guard groups[1].contains(where: { !$0.isNumber }) else { return groups[0] }
            return "<a class=\"tag\" href=\"inkstead://tag/\(groups[1])\">#\(groups[1])</a>"
        }
        return out
    }
}
