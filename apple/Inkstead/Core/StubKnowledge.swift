// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The M6 API for the in-memory stub core. Like StubMarkdown.swift it covers
// enough of the contract for the app to run and be tested without the Rust
// core: simple block and span parsers, tasks read from the notes plus a few
// made-up ones, one database view and a two-slide deck. It is not meant to
// match the core.

/// What the stub keeps for M6, next to the stub library.
final class StubKnowledgeState: @unchecked Sendable {
    static let shared = StubKnowledgeState()

    private let lock = NSLock()
    private var renderCache: [String: String] = [:]
    /// `.txt` and `.base` files, which the stub library can't hold as notes.
    private var texts: [String: String] = [:]
    var customCallouts = "[]"
    var macros = "{}"
    var fakeTasks: [TaskEntry] = StubKnowledgeState.makeFakeTasks()

    func with<T>(_ body: (StubKnowledgeState) throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body(self)
    }

    func cached(_ key: String) -> String? { with { $0.renderCache[key] } }
    func cache(_ key: String, _ value: String) { with { $0.renderCache[key] = value } }
    func text(_ path: String) -> String? { with { $0.texts[path] } }
    func setText(_ path: String, _ value: String) { with { $0.texts[path] = value } }
    var textPaths: [String] { with { Array($0.texts.keys) } }

    private static func makeFakeTasks() -> [TaskEntry] {
        let today = DayString.today
        func task(_ n: Int, _ text: String, due: String?, priority: Int = 0, reminder: String? = nil, recurrence: String? = nil,
                  projects: [String] = [], contexts: [String] = [], source: TaskSource = .todotxt) -> TaskEntry {
            TaskEntry(
                id: "stub-task-\(n)", path: source == .todotxt ? "todo.txt" : "School/Physics.ink", source: source, line: n,
                pageID: source == .notebook ? "0" : nil, text: text, done: false, due: due, scheduled: nil, start: nil,
                doneDate: nil, recurrence: recurrence, reminder: reminder, priority: priority, tags: [], projects: projects,
                contexts: contexts
            )
        }
        return [
            task(0, "Finish biology report", due: DayString.adding(days: -1, to: today), priority: 1,
                 reminder: DayString.adding(days: -1, to: today) + " 19:00", projects: ["School"], contexts: ["home"]),
            task(1, "Buy groceries", due: today, priority: 2, contexts: ["store"]),
            task(2, "Water the plants", due: DayString.adding(days: 3, to: today), recurrence: "every week"),
            task(3, "Get the bike repaired", due: nil, projects: ["House"]),
            task(4, "Plot T² against L", due: DayString.adding(days: 1, to: today), source: .notebook),
        ]
    }
}

enum StubKnowledge {
    // MARK: Blocks

    private struct Line {
        var start: Int
        var contentEnd: Int
        var end: Int
        var text: String
        var trimmed: String { text.trimmingCharacters(in: .whitespaces) }
    }

    private static func lines(_ ns: NSString) -> [Line] {
        var result: [Line] = []
        var location = 0
        while location < ns.length {
            var start = 0, end = 0, contentsEnd = 0
            ns.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: location, length: 0))
            result.append(Line(start: start, contentEnd: contentsEnd, end: end,
                               text: ns.substring(with: NSRange(location: start, length: contentsEnd - start))))
            if end <= location { break }
            location = end
        }
        return result
    }

    private static let calloutRegex = try? NSRegularExpression(pattern: #"^\[!([^\]]+)\]([+-]?)[ \t]*(.*)$"#)
    private static let widthRegex = try? NSRegularExpression(pattern: #"width\s*=\s*"?([0-9.]+)%"#)

    static func markdownTables(_ text: String) -> [MarkdownTable] { [] }

    static func markdownCellPatch(_ text: String, start: Int, end: Int, value: String) -> CoreTextEdit? { nil }

    static func slideSplitInfo(_ text: String) -> SlideSplitSummary {
        let count = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0 : 1
        return SlideSplitSummary(selected: .dividers, breaks: count, headingOne: count, headingTwo: count, scroll: count)
    }

    static func slideSplitPatch(_ text: String, choice: SlideSplitMode) -> CoreTextEdit? { nil }

    static func markdownBlocks(_ text: String) -> [MarkdownBlock] {
        let ns = text as NSString
        let all = lines(ns)
        var blocks: [MarkdownBlock] = []
        var i = 0

        func block(_ kind: MarkdownBlockKind, _ first: Int, _ last: Int, contentStart: Int, contentEnd: Int,
                   info: String = "", title: String = "", fold: Int = 0, color: String? = nil, depth: Int = 1,
                   columns: [MarkdownColumn] = []) -> MarkdownBlock {
            MarkdownBlock(start: all[first].start, end: all[last].contentEnd, contentStart: contentStart,
                          contentEnd: max(contentStart, contentEnd), kind: kind, info: info, title: title, fold: fold,
                          color: color, depth: depth, columns: columns)
        }

        while i < all.count {
            let line = all[i]
            let t = line.trimmed
            if t.hasPrefix("```") || t.hasPrefix("~~~") {
                let marker = String(t.prefix(while: { $0 == t.first }))
                let lang = t.dropFirst(marker.count).trimmingCharacters(in: .whitespaces).split(separator: " ").first.map { $0.lowercased() } ?? ""
                var j = i + 1
                while j < all.count, !(all[j].trimmed.hasPrefix(marker) && all[j].trimmed.allSatisfy { $0 == marker.first }) { j += 1 }
                let last = min(j, all.count - 1)
                let contentStart = i + 1 < all.count ? all[i + 1].start : line.contentEnd
                let contentEnd = j - 1 > i ? all[min(j - 1, all.count - 1)].contentEnd : contentStart
                let kind: MarkdownBlockKind
                switch lang {
                case "math": kind = .math
                case "mermaid": kind = .mermaid
                case "base": kind = .base
                case "dataview", "dataviewjs": kind = .dataview
                default: kind = .code
                }
                blocks.append(block(kind, i, last, contentStart: contentStart, contentEnd: contentEnd, info: lang))
                i = j + 1
                continue
            }
            if t.hasPrefix("$$") {
                if t.count > 4, t.hasSuffix("$$") {
                    let offset = (line.text as NSString).range(of: "$$").location
                    blocks.append(block(.math, i, i, contentStart: line.start + offset + 2, contentEnd: line.contentEnd - 2))
                    i += 1
                    continue
                }
                var j = i + 1
                while j < all.count, !all[j].trimmed.hasSuffix("$$") { j += 1 }
                let last = min(j, all.count - 1)
                let contentStart = i + 1 < all.count ? all[i + 1].start : line.contentEnd
                let contentEnd = j - 1 > i ? all[min(j - 1, all.count - 1)].contentEnd : contentStart
                blocks.append(block(.math, i, last, contentStart: contentStart, contentEnd: contentEnd))
                i = j + 1
                continue
            }
            if t.hasPrefix(">"), let callout = callout(all, at: i) {
                blocks.append(callout.block)
                i = callout.next
                continue
            }
            if t.hasPrefix(":::"), let div = fencedDiv(all, at: i, text: ns) {
                blocks.append(div.block)
                i = div.next
                continue
            }
            i += 1
        }
        return blocks
    }

    private static func callout(_ all: [Line], at i: Int) -> (block: MarkdownBlock, next: Int)? {
        var rest = Substring(all[i].trimmed)
        var depth = 0
        while rest.hasPrefix(">") {
            depth += 1
            rest = rest.dropFirst().drop { $0 == " " }
        }
        let head = String(rest)
        guard let regex = calloutRegex,
              let m = regex.firstMatch(in: head, range: NSRange(location: 0, length: (head as NSString).length)) else { return nil }
        let h = head as NSString
        let info = h.substring(with: m.range(at: 1))
        let sign = h.substring(with: m.range(at: 2))
        let title = h.substring(with: m.range(at: 3))
        var j = i + 1
        while j < all.count, all[j].trimmed.hasPrefix(">") { j += 1 }
        let contentStart = i + 1 < j ? all[i + 1].start : all[i].contentEnd
        let contentEnd = j - 1 > i ? all[j - 1].contentEnd : contentStart
        let fold = sign == "-" ? -1 : (sign == "+" ? 1 : 0)
        let found = MarkdownBlock(
            start: all[i].start, end: all[j - 1].contentEnd, contentStart: contentStart, contentEnd: contentEnd,
            kind: .callout, info: info, title: title, fold: fold, color: nil, depth: max(1, depth), columns: []
        )
        return (found, j)
    }

    private static func fencedDiv(_ all: [Line], at i: Int, text: NSString) -> (block: MarkdownBlock, next: Int)? {
        let t = all[i].trimmed
        let colons = t.prefix { $0 == ":" }.count
        let attributes = t.dropFirst(colons).trimmingCharacters(in: .whitespaces)
        guard colons >= 3, !attributes.isEmpty else { return nil }
        let isColumns = attributes.contains("columns") && !attributes.contains(".column ") && attributes != "column"
        // Find the closing fence with at least as many colons, counting nested divs.
        var level = 0
        var j = i + 1
        var columns: [MarkdownColumn] = []
        var openColumn: (start: Int, width: Float)?
        while j < all.count {
            let u = all[j].trimmed
            let n = u.prefix { $0 == ":" }.count
            if n >= 3 {
                let rest = u.dropFirst(n).trimmingCharacters(in: .whitespaces)
                if rest.isEmpty {
                    if level == 0 {
                        if let column = openColumn, isColumns {
                            columns.append(MarkdownColumn(start: column.start, end: max(column.start, all[j].start - 1), width: column.width))
                            openColumn = nil
                        } else if n >= colons {
                            break
                        }
                    } else {
                        level -= 1
                    }
                } else if isColumns, level == 0, rest.contains("column") {
                    let start = j + 1 < all.count ? all[j + 1].start : all[j].contentEnd
                    var width: Float = 0
                    if let regex = widthRegex, let m = regex.firstMatch(in: rest, range: NSRange(location: 0, length: (rest as NSString).length)) {
                        width = (Float((rest as NSString).substring(with: m.range(at: 1))) ?? 0) / 100
                    }
                    openColumn = (start, width)
                } else {
                    level += 1
                }
            }
            j += 1
        }
        let last = min(j, all.count - 1)
        let contentStart = i + 1 < all.count ? all[i + 1].start : all[i].contentEnd
        let contentEnd = j - 1 > i ? all[min(j - 1, all.count - 1)].contentEnd : contentStart
        let classes = attributes.trimmingCharacters(in: CharacterSet(charactersIn: "{} ")).replacingOccurrences(of: ".", with: "")
        let found = MarkdownBlock(
            start: all[i].start, end: all[last].contentEnd, contentStart: contentStart, contentEnd: contentEnd,
            kind: isColumns ? .columns : .div, info: classes, title: "", fold: 0, color: nil, depth: 1,
            columns: isColumns ? scaled(columns) : []
        )
        return (found, j + 1)
    }

    /// Widths as fractions that add up to 1 at most, with the rest shared.
    static func scaled(_ columns: [MarkdownColumn]) -> [MarkdownColumn] {
        guard !columns.isEmpty else { return columns }
        let given = columns.map(\.width).reduce(0, +)
        let missing = columns.filter { $0.width <= 0 }.count
        let factor: Float = given > 1 ? 1 / given : 1
        let rest = max(0, 1 - given * factor)
        return columns.map { column in
            var copy = column
            copy.width = column.width > 0 ? column.width * factor : (missing > 0 ? rest / Float(missing) : 0)
            return copy
        }
    }

    // MARK: Code

    static let codeLanguages = [
        "bash", "c", "cpp", "csharp", "css", "dart", "go", "html", "java", "javascript", "json", "kotlin", "lua",
        "markdown", "php", "python", "r", "ruby", "rust", "scala", "shell", "sql", "swift", "toml", "typescript", "xml", "yaml",
    ]

    private static let keywords: Set<String> = [
        "func", "let", "var", "if", "else", "for", "while", "return", "import", "class", "struct", "enum", "def", "fn", "pub",
        "const", "function", "public", "private", "static", "true", "false", "nil", "null", "None", "self", "in", "match",
    ]

    private static let tokenRegex = try? NSRegularExpression(
        pattern: #"(//[^\n]*|#[^\n]*)|("(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*')|\b(\d+(?:\.\d+)?)\b|\b([A-Za-z_][A-Za-z0-9_]*)\b"#
    )

    static func highlightCode(lang: String, code: String, dark: Bool) -> [CodeStyleSpan] {
        guard !lang.isEmpty, let regex = tokenRegex else { return [] }
        let ns = code as NSString
        let comment = dark ? "#65737E" : "#969896", string = dark ? "#A3BE8C" : "#183691"
        let number = dark ? "#D08770" : "#0086B3", keyword = dark ? "#B48EAD" : "#A71D5D"
        var spans: [CodeStyleSpan] = []
        for m in regex.matches(in: code, range: NSRange(location: 0, length: ns.length)) {
            func add(_ color: String, bold: Bool = false, italic: Bool = false) {
                spans.append(CodeStyleSpan(start: m.range.location, end: m.range.location + m.range.length, color: color, bold: bold, italic: italic))
            }
            if m.range(at: 1).location != NSNotFound {
                let hashComment = ns.substring(with: m.range(at: 1)).hasPrefix("#")
                if hashComment, !["python", "bash", "shell", "ruby", "r", "yaml", "toml"].contains(lang) { continue }
                add(comment, italic: true)
            } else if m.range(at: 2).location != NSNotFound {
                add(string)
            } else if m.range(at: 3).location != NSNotFound {
                add(number)
            } else if keywords.contains(ns.substring(with: m.range(at: 4))) {
                add(keyword, bold: true)
            }
        }
        return spans
    }

    // MARK: Dates

    static func formatDate(_ pattern: String, ms: Int64, lang: String) -> String {
        let date = Date(timeIntervalSince1970: Double(ms) / 1000)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: lang)
        var out = ""
        var rest = Substring(pattern)
        let tokens: [(String, String)] = [
            ("YYYY", "yyyy"), ("YY", "yy"), ("MMMM", "MMMM"), ("MMM", "MMM"), ("MM", "MM"), ("M", "M"), ("DD", "dd"), ("D", "d"),
            ("dddd", "EEEE"), ("ddd", "EEE"), ("HH", "HH"), ("H", "H"), ("hh", "hh"), ("h", "h"), ("mm", "mm"), ("m", "m"),
            ("ss", "ss"), ("s", "s"), ("A", "a"),
        ]
        while !rest.isEmpty {
            if rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                out += rest[rest.index(after: rest.startIndex)..<close]
                rest = rest[rest.index(after: close)...]
                continue
            }
            if let token = tokens.first(where: { rest.hasPrefix($0.0) }) {
                formatter.dateFormat = token.1
                out += formatter.string(from: date)
                rest = rest.dropFirst(token.0.count)
                continue
            }
            out.append(rest.removeFirst())
        }
        return out
    }

    private static let timeRegex = try? NSRegularExpression(pattern: #"\b([01]?\d|2[0-3]):([0-5]\d)\b"#)

    static func parseNaturalDate(_ text: String, lang: String, nowMs: Int64) -> NaturalDateMatch? {
        let words: [(String, Int)] = [
            ("tomorrow", 1), ("today", 0), ("morgen", 1), ("vandaag", 0), ("غدا", 1), ("غداً", 1), ("اليوم", 0),
        ]
        let ns = text as NSString
        let lower = text.lowercased() as NSString
        for (word, days) in words {
            let found = lower.range(of: word)
            guard found.location != NSNotFound else { continue }
            let now = Date(timeIntervalSince1970: Double(nowMs) / 1000)
            let day = DayString.adding(days: days, to: DayString.make(now))
            var end = found.location + found.length
            var time: String?
            if let regex = timeRegex,
               let m = regex.firstMatch(in: text, range: NSRange(location: end, length: min(8, ns.length - end))) {
                time = String(format: "%02d:%@", Int(ns.substring(with: m.range(at: 1))) ?? 0, ns.substring(with: m.range(at: 2)))
                end = m.range.location + m.range.length
            }
            return NaturalDateMatch(start: found.location, end: end, date: day, time: time, recurrence: nil)
        }
        return nil
    }

    // MARK: todo.txt and calendar.txt

    private static func regex(_ pattern: String) -> NSRegularExpression? {
        try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines])
    }

    private static let todoPriority = regex(#"^\(([A-Z])\) "#)
    private static let todoProject = regex(#"(?<=^|\s)\+\S+"#)
    private static let todoContext = regex(#"(?<=^|\s)@\S+"#)
    private static let todoKeyValue = regex(#"(?<=^|\s)([a-z]+):(\S+)"#)
    private static let todoDate = regex(#"(?<=^|\s)\d{4}-\d{2}-\d{2}(?=\s|$)"#)

    static func todoSpans(_ text: String, today: String) -> [TextLineSpan] {
        let ns = text as NSString
        var spans: [TextLineSpan] = []
        for line in lines(ns) {
            let range = NSRange(location: line.start, length: line.contentEnd - line.start)
            if line.text.hasPrefix("x ") {
                spans.append(TextLineSpan(start: range.location, end: NSMaxRange(range), kind: "done", level: 0))
                continue
            }
            func each(_ regex: NSRegularExpression?, _ body: (NSTextCheckingResult) -> Void) {
                regex?.matches(in: text, range: range).forEach(body)
            }
            each(todoPriority) { m in
                let letter = ns.substring(with: m.range(at: 1)).unicodeScalars.first?.value ?? 65
                spans.append(TextLineSpan(start: m.range.location, end: m.range.location + 3, kind: "priority", level: Int(letter) - 65))
            }
            each(todoProject) { spans.append(TextLineSpan(start: $0.range.location, end: NSMaxRange($0.range), kind: "project", level: 0)) }
            each(todoContext) { spans.append(TextLineSpan(start: $0.range.location, end: NSMaxRange($0.range), kind: "context", level: 0)) }
            each(todoKeyValue) { m in
                let key = ns.substring(with: m.range(at: 1))
                guard key != "http", key != "https" else { return }
                var kind = "keyvalue"
                if key == "due" {
                    let value = ns.substring(with: m.range(at: 2))
                    kind = value < today ? "overdue" : (value == today ? "due" : "keyvalue")
                }
                spans.append(TextLineSpan(start: m.range.location, end: NSMaxRange(m.range), kind: kind, level: 0))
            }
            each(todoDate) { spans.append(TextLineSpan(start: $0.range.location, end: NSMaxRange($0.range), kind: "date", level: 0)) }
        }
        return spans.sorted { $0.start < $1.start }
    }

    private static let calendarHead = regex(#"^(\d{4}-\d{2}-\d{2})(?: w\d{1,2})?(?: [A-Z][a-z]{2})?"#)
    private static let calendarTime = regex(#"\b\d{1,2}:\d{2}(?:-\d{1,2}:\d{2})?\b"#)
    private static let calendarPlace = regex(#"(?<=^|\s)@\S+"#)
    private static let calendarTag = regex(#"(?<=^|\s)#\S+"#)

    static func calendarSpans(_ text: String, today: String) -> [TextLineSpan] {
        let ns = text as NSString
        var spans: [TextLineSpan] = []
        for line in lines(ns) {
            let range = NSRange(location: line.start, length: line.contentEnd - line.start)
            guard let head = calendarHead?.firstMatch(in: text, range: range) else { continue }
            let date = ns.substring(with: head.range(at: 1))
            spans.append(TextLineSpan(start: head.range.location, end: NSMaxRange(head.range), kind: "date", level: 0))
            if date == today {
                spans.append(TextLineSpan(start: range.location, end: NSMaxRange(range), kind: "today", level: 0))
            } else if date < today {
                spans.append(TextLineSpan(start: range.location, end: NSMaxRange(range), kind: "past", level: 0))
            }
            if let day = DayString.date(date) {
                let weekday = Calendar(identifier: .gregorian).component(.weekday, from: day)
                if weekday == 1 || weekday == 7 {
                    spans.append(TextLineSpan(start: range.location, end: NSMaxRange(range), kind: "weekend", level: 0))
                }
                if weekday == 2 {
                    spans.append(TextLineSpan(start: range.location, end: range.location, kind: "week", level: 0))
                }
            }
            let rest = NSRange(location: NSMaxRange(head.range), length: NSMaxRange(range) - NSMaxRange(head.range))
            calendarTime?.matches(in: text, range: rest).forEach {
                spans.append(TextLineSpan(start: $0.range.location, end: NSMaxRange($0.range), kind: "time", level: 0))
            }
            calendarPlace?.matches(in: text, range: rest).forEach {
                spans.append(TextLineSpan(start: $0.range.location, end: NSMaxRange($0.range), kind: "place", level: 0))
            }
            todoProject?.matches(in: text, range: rest).forEach {
                spans.append(TextLineSpan(start: $0.range.location, end: NSMaxRange($0.range), kind: "project", level: 0))
            }
            calendarTag?.matches(in: text, range: rest).forEach {
                spans.append(TextLineSpan(start: $0.range.location, end: NSMaxRange($0.range), kind: "tag", level: 0))
            }
        }
        return spans
    }

    // MARK: Callouts

    static let builtInCallouts: [CalloutStyle] = [
        CalloutStyle(name: "note", aliases: [], icon: "pencil", color: "#086DDD"),
        CalloutStyle(name: "abstract", aliases: ["summary", "tldr"], icon: "list.bullet.clipboard", color: "#00BFBC"),
        CalloutStyle(name: "info", aliases: [], icon: "info.circle", color: "#086DDD"),
        CalloutStyle(name: "todo", aliases: [], icon: "checkmark.circle", color: "#086DDD"),
        CalloutStyle(name: "tip", aliases: ["hint", "important"], icon: "flame", color: "#00BFBC"),
        CalloutStyle(name: "success", aliases: ["check", "done"], icon: "checkmark", color: "#08B94E"),
        CalloutStyle(name: "question", aliases: ["help", "faq"], icon: "questionmark.circle", color: "#EC7500"),
        CalloutStyle(name: "warning", aliases: ["caution", "attention"], icon: "exclamationmark.triangle", color: "#EC7500"),
        CalloutStyle(name: "failure", aliases: ["fail", "missing"], icon: "xmark", color: "#E93147"),
        CalloutStyle(name: "danger", aliases: ["error"], icon: "bolt", color: "#E93147"),
        CalloutStyle(name: "bug", aliases: [], icon: "ladybug", color: "#E93147"),
        CalloutStyle(name: "example", aliases: [], icon: "list.bullet", color: "#7852EE"),
        CalloutStyle(name: "quote", aliases: ["cite"], icon: "quote.opening", color: "#9E9E9E"),
    ]

    // MARK: Text files

    /// An in-memory `.txt` or `.base` file as a note, for the text screens.
    static func textNote(_ path: String) -> NoteBackend {
        StubTextNote(path: path)
    }

    final class StubTextNote: NoteBackend {
        let path: String
        private var history: [String] = []
        private var future: [String] = []

        init(path: String) {
            self.path = path
            if StubKnowledgeState.shared.text(path) == nil { StubKnowledgeState.shared.setText(path, "") }
        }

        var title: String { LibraryPath.lastComponent(path) }
        func text() -> String { StubKnowledgeState.shared.text(path) ?? "" }

        func replace(start: Int, length: Int, with text: String) throws {
            let ns = self.text() as NSString
            guard start >= 0, length >= 0, start + length <= ns.length else { throw StubError.invalid("range") }
            history.append(ns as String)
            future.removeAll()
            StubKnowledgeState.shared.setText(path, ns.replacingCharacters(in: NSRange(location: start, length: length), with: text))
        }

        func setText(_ text: String) throws {
            history.append(self.text())
            StubKnowledgeState.shared.setText(path, text)
        }

        func undo() throws -> Bool {
            guard let last = history.popLast() else { return false }
            future.append(text())
            StubKnowledgeState.shared.setText(path, last)
            return true
        }

        func redo() throws -> Bool {
            guard let next = future.popLast() else { return false }
            history.append(text())
            StubKnowledgeState.shared.setText(path, next)
            return true
        }

        func canUndo() -> Bool { !history.isEmpty }
        func canRedo() -> Bool { !future.isEmpty }
        func save() throws {}
        func takeRemoteEdits() -> [RemoteTextEdit] { [] }
        func hasRemoteEdits() -> Bool { false }
    }
}

// MARK: - Stub library

extension StubLibraryBackend: KnowledgeBackend {
    private var state: StubKnowledgeState { .shared }

    /// Every note in the library, depth first.
    private func allNotes() -> [LibraryEntry] {
        var result: [LibraryEntry] = []
        var folders = [""]
        while let folder = folders.popLast() {
            for entry in (try? listFolder(folder, sort: SortSpec())) ?? [] {
                if entry.kind == .folder { folders.append(entry.path) } else if entry.kind == .note { result.append(entry) }
            }
        }
        return result
    }

    func renderCacheGet(_ key: String) -> String? { state.cached(key) }
    func renderCachePut(_ key: String, value: String) { state.cache(key, value) }

    func calloutTypes() -> [CalloutStyle] {
        var types = StubKnowledge.builtInCallouts
        if let data = state.with({ $0.customCallouts }).data(using: .utf8),
           let custom = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            for item in custom {
                guard let name = item["name"] as? String else { continue }
                types.append(CalloutStyle(name: name, aliases: item["aliases"] as? [String] ?? [],
                                          icon: item["icon"] as? String ?? "pencil", color: item["color"] as? String ?? "#086DDD"))
            }
        }
        return types
    }

    func setCustomCallouts(json: String) throws { state.with { $0.customCallouts = json } }
    func katexMacros() -> String { state.with { $0.macros } }
    func setKatexMacros(json: String) throws { state.with { $0.macros = json } }

    // MARK: Templates and daily notes

    func templates() throws -> [LibraryEntry] {
        ((try? listFolder("Templates", sort: SortSpec())) ?? []).filter { $0.kind == .note }
    }

    func expandTemplate(_ templatePath: String, context: NoteTemplateContext) throws -> NoteTemplateResult {
        let source = try openNote(templatePath).text()
        var prompts: [NoteTemplatePrompt] = []
        var text = source
        let date = context.nowMs
        text = text.replacingOccurrences(of: "{{title}}", with: context.title)
        text = text.replacingOccurrences(of: "{{date}}", with: StubKnowledge.formatDate("YYYY-MM-DD", ms: date, lang: context.lang))
        text = text.replacingOccurrences(of: "{{time}}", with: StubKnowledge.formatDate("HH:mm", ms: date, lang: context.lang))
        text = text.replacingOccurrences(of: "{{folder}}", with: LibraryPath.lastComponent(context.folder))
        text = text.replacingOccurrences(of: "{{clipboard}}", with: context.clipboard)
        text = text.replacingOccurrences(of: "{{uuid}}", with: UUID().uuidString.lowercased())
        if let regex = try? NSRegularExpression(pattern: #"\{\{(prompt|select):([^}|]+)(?:\|([^}]*))?\}\}"#) {
            let ns = text as NSString
            var out = ""
            var last = 0
            for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                let question = ns.substring(with: m.range(at: 2))
                let options = m.range(at: 3).location == NSNotFound ? [] : ns.substring(with: m.range(at: 3)).split(separator: ",").map {
                    $0.trimmingCharacters(in: .whitespaces)
                }
                if let answer = context.answers[question] {
                    out += answer
                } else {
                    if !prompts.contains(where: { $0.key == question }) {
                        prompts.append(NoteTemplatePrompt(key: question, question: question, options: options))
                    }
                    out += ns.substring(with: m.range)
                }
                last = m.range.location + m.range.length
            }
            out += ns.substring(from: last)
            text = out
        }
        var cursor: Int?
        let marker = (text as NSString).range(of: "{{cursor}}")
        if marker.location != NSNotFound {
            cursor = marker.location
            text = (text as NSString).replacingCharacters(in: marker, with: "")
        }
        let warning = source.contains("<%") ? "This template contains Templater code that Inkstead doesn't run." : nil
        return NoteTemplateResult(text: text, cursor: cursor, prompts: prompts, warning: warning)
    }

    func createNoteFromTemplate(in parent: String, title: String, templatePath: String, context: NoteTemplateContext) throws -> LibraryEntry {
        let result = try expandTemplate(templatePath, context: context)
        let entry = try createNote(in: parent, title: title)
        try openNote(entry.path).setText(result.text)
        return try item(entry.path)
    }

    func insertTemplate(into notePath: String, at offset: Int, templatePath: String, context: NoteTemplateContext) throws -> NoteTemplateResult {
        // Like the core: the note's whole new text, not written; the caller
        // applies it to the open note.
        let note = try openNote(notePath)
        let current = note.text() as NSString
        let at = min(max(0, offset), current.length)
        var result = try expandTemplate(templatePath, context: context)
        guard result.prompts.isEmpty else {
            result.text = current as String
            result.cursor = at
            return result
        }
        let inserted = (result.text as NSString).length
        result.cursor = at + (result.cursor ?? inserted)
        result.text = current.replacingCharacters(in: NSRange(location: at, length: 0), with: result.text)
        return result
    }

    func dailyNote(date: String) throws -> LibraryEntry {
        let day = date.isEmpty ? DayString.today : date
        let folder = "Daily notes"
        if (try? item(folder)) == nil { _ = try createFolder(in: "", name: folder) }
        if let existing = try? item(LibraryPath.join(folder, day + ".md")) { return existing }
        return try createNote(in: folder, title: day)
    }

    func dailyNoteDates(month: String) throws -> [String] {
        ((try? listFolder("Daily notes", sort: SortSpec())) ?? [])
            .map { LibraryPath.stem($0.path) }
            .filter { $0.hasPrefix(month) }
    }

    func adjacentDaily(_ path: String, step: Int) throws -> LibraryEntry? {
        let day = DayString.adding(days: step, to: LibraryPath.stem(path))
        return try dailyNote(date: day)
    }

    // MARK: Database views

    func baseQuery(source: String, view: String, offset: Int, limit: Int) throws -> BaseQueryResult {
        let notes = allNotes()
        let rows = notes.map { entry -> BaseRowInfo in
            let props = noteProperties((try? openNote(entry.path).text()) ?? "")
            let status = props.first { $0.key == "status" }?.displayValue ?? ""
            let tags = props.first { $0.key == "tags" }?.displayValue ?? ""
            return BaseRowInfo(path: entry.path, cells: [entry.name, entry.parent, status, tags], group: status, cover: nil)
        }
        let groups = Array(Set(rows.map(\.group))).sorted()
        return BaseQueryResult(
            views: [BaseViewInfo(name: "Table", kind: "table", groupBy: nil),
                    BaseViewInfo(name: "Board", kind: "kanban", groupBy: "status"),
                    BaseViewInfo(name: "Cards", kind: "cards", groupBy: nil)],
            columns: ["file.name", "file.folder", "status", "tags"], titles: ["Name", "Folder", "Status", "Tags"],
            rows: Array(rows.dropFirst(offset).prefix(limit)), groups: groups, unsupported: nil, readOnly: false
        )
    }

    func setNoteProperty(_ path: String, key: String, value: String) throws {
        let note = try openNote(path)
        var text = note.text()
        let line = "\(key): \(value)"
        if text.hasPrefix("---\n"), let end = text.range(of: "\n---", range: text.index(text.startIndex, offsetBy: 4)..<text.endIndex) {
            var yaml = text[text.index(text.startIndex, offsetBy: 4)..<end.lowerBound].components(separatedBy: "\n")
            if let index = yaml.firstIndex(where: { $0.hasPrefix(key + ":") }) { yaml[index] = line } else { yaml.append(line) }
            text = "---\n" + yaml.joined(separator: "\n") + String(text[end.lowerBound...])
        } else {
            text = "---\n\(line)\n---\n" + text
        }
        try note.setText(text)
    }

    func createNoteInGroup(source: String, view: String, group: String, title: String) throws -> LibraryEntry {
        let entry = try createNote(in: LibraryPath.parent(source), title: title)
        try setNoteProperty(entry.path, key: "status", value: group)
        return try item(entry.path)
    }

    func newBase(in parent: String, name: String, scope: String) throws -> LibraryEntry {
        let path = LibraryPath.join(parent, name + ".base")
        state.setText(path, "views:\n  - type: table\n    name: Table\n")
        return LibraryEntry(path: path, name: name + ".base", kind: .file, parent: parent, modifiedMs: nowMs(), createdMs: nowMs(),
                            size: 0, childCount: 0, notebookID: nil)
    }

    // MARK: Tasks

    private static let taskRegex = try? NSRegularExpression(pattern: #"^[ \t]*[-*+] \[([ xX])\] (.*)$"#, options: [.anchorsMatchLines])

    private func markdownTasks() -> [TaskEntry] {
        var tasks: [TaskEntry] = []
        for entry in allNotes() {
            guard let text = try? openNote(entry.path).text(), let regex = Self.taskRegex else { continue }
            let ns = text as NSString
            for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let raw = ns.substring(with: m.range(at: 2))
                let line = MarkdownText.lineNumber(in: ns, at: m.range.location)
                func field(_ emoji: String) -> String? {
                    guard let range = raw.range(of: emoji + " ") else { return nil }
                    return String(raw[range.upperBound...].prefix(10))
                }
                var reminder: String?
                if let open = raw.range(of: "(@"), let close = raw[open.upperBound...].firstIndex(of: ")") {
                    reminder = String(raw[open.upperBound..<close])
                }
                let plain = raw.components(separatedBy: CharacterSet(charactersIn: "📅⏳🛫✅🔁⏫🔼🔽🔺⏬(")).first?
                    .trimmingCharacters(in: .whitespaces) ?? raw
                tasks.append(TaskEntry(
                    id: "\(entry.path)#\(line)", path: entry.path, source: .markdown, line: line, pageID: nil, text: plain,
                    done: ns.substring(with: m.range(at: 1)) != " ", due: field("📅"), scheduled: field("⏳"), start: field("🛫"),
                    doneDate: field("✅"), recurrence: nil, reminder: reminder,
                    priority: raw.contains("🔺") ? 1 : raw.contains("⏫") ? 2 : raw.contains("🔼") ? 3 : raw.contains("🔽") ? 4 : 0,
                    tags: StubMarkdown.tags(raw).sorted(), projects: [], contexts: []
                ))
            }
        }
        return tasks
    }

    func tasks(_ filter: TaskQuery) throws -> [TaskEntry] {
        let all = markdownTasks() + state.with { $0.fakeTasks }
        return all.filter { task in
            (filter.includeDone || !task.done)
                && (filter.folders.isEmpty || filter.folders.contains { LibraryPath.isInside(task.path, folder: $0) })
                && (filter.tags.isEmpty || !Set(filter.tags).isDisjoint(with: task.tags))
                && (filter.projects.isEmpty || !Set(filter.projects).isDisjoint(with: task.projects))
                && (filter.contexts.isEmpty || !Set(filter.contexts).isDisjoint(with: task.contexts))
                && (filter.priorities.isEmpty || filter.priorities.contains(task.priority))
                && (filter.query.isEmpty || task.text.localizedCaseInsensitiveContains(filter.query))
        }
    }

    func setTaskDone(_ id: String, done: Bool) throws -> TaskEntry? {
        if let index = state.with({ $0.fakeTasks.firstIndex { $0.id == id } }) {
            return state.with { s in
                s.fakeTasks[index].done = done
                s.fakeTasks[index].doneDate = done ? DayString.today : nil
                return s.fakeTasks[index]
            }
        }
        guard let task = markdownTasks().first(where: { $0.id == id }) else { throw StubError.notFound(id) }
        let note = try openNote(task.path)
        let ns = note.text() as NSString
        guard let line = MarkdownText.rangeOfLine(task.line, in: ns) else { return nil }
        let box = ns.range(of: done ? "[ ]" : "[x]", options: [.caseInsensitive], range: line)
        guard box.location != NSNotFound else { return nil }
        try note.replace(start: box.location, length: box.length, with: done ? "[x]" : "[ ]")
        if done { try note.replace(start: NSMaxRange(line) + 0, length: 0, with: " ✅ " + DayString.today) }
        return markdownTasks().first { $0.id == id }
    }

    func setTaskFields(_ id: String, fields: TaskFieldValues) throws {
        if state.with({ $0.fakeTasks.contains { $0.id == id } }) {
            state.with { s in
                guard let i = s.fakeTasks.firstIndex(where: { $0.id == id }) else { return }
                s.fakeTasks[i].due = fields.due
                s.fakeTasks[i].scheduled = fields.scheduled
                s.fakeTasks[i].start = fields.start
                s.fakeTasks[i].recurrence = fields.recurrence
                s.fakeTasks[i].reminder = fields.reminder
                s.fakeTasks[i].priority = fields.priority
            }
            return
        }
        guard let task = markdownTasks().first(where: { $0.id == id }) else { throw StubError.notFound(id) }
        let note = try openNote(task.path)
        let ns = note.text() as NSString
        guard let line = MarkdownText.rangeOfLine(task.line, in: ns) else { return }
        let content = ns.substring(with: line)
        let head = content.components(separatedBy: "] ").first ?? "- ["
        var written = head + "] " + task.text
        let marks = ["", "🔺", "⏫", "🔼", "🔽", "⏬"]
        if fields.priority > 0, fields.priority < marks.count { written += " " + marks[fields.priority] }
        if let recurrence = fields.recurrence { written += " 🔁 " + recurrence }
        if let start = fields.start { written += " 🛫 " + start }
        if let scheduled = fields.scheduled { written += " ⏳ " + scheduled }
        if let due = fields.due { written += " 📅 " + due }
        if let reminder = fields.reminder { written += " (@\(reminder))" }
        try note.replace(start: line.location, length: line.length, with: written)
    }

    func snoozeTask(_ id: String, untilMs: Int64) throws {
        guard var fields = try tasks(TaskQuery(includeDone: true)).first(where: { $0.id == id }).map(TaskFieldValues.init) else { return }
        fields.reminder = DayString.reminderValue(Date(timeIntervalSince1970: Double(untilMs) / 1000))
        try setTaskFields(id, fields: fields)
    }

    func reminders(fromMs: Int64, limit: Int) throws -> [ReminderEntry] {
        let open = try tasks(TaskQuery())
        let found = open.compactMap { task -> ReminderEntry? in
            guard let value = task.reminder, let date = DayString.reminderDate(value), date.epochMs >= fromMs else { return nil }
            return ReminderEntry(id: "r-\(task.id)-\(value)", taskID: task.id, title: task.text, body: LibraryPath.stem(task.path),
                                 path: task.path, line: task.line, fireAtMs: date.epochMs)
        }
        return Array(found.sorted { $0.fireAtMs < $1.fireAtMs }.prefix(limit))
    }

    func newChecklist(in parent: String, title: String) throws -> LibraryEntry {
        let entry = try createNote(in: parent, title: title)
        try openNote(entry.path).setText("---\ntype: checklist\n---\n# \(title)\n\n- [ ] ")
        return try item(entry.path)
    }

    func checklistToggle(_ path: String, line: Int) throws {
        let note = try openNote(path)
        var lines = note.text().components(separatedBy: "\n")
        guard line >= 0, line < lines.count else { return }
        var item = lines[line]
        if item.contains("- [ ] ") {
            item = item.replacingOccurrences(of: "- [ ] ", with: "- [x] ")
            lines.remove(at: line)
            lines.append(item)
        } else if item.contains("- [x] ") {
            item = item.replacingOccurrences(of: "- [x] ", with: "- [ ] ")
            lines.remove(at: line)
            let firstChecked = lines.firstIndex { $0.contains("- [x] ") } ?? lines.count
            lines.insert(item, at: firstChecked)
        }
        try note.setText(lines.joined(separator: "\n"))
    }

    // MARK: todo.txt and calendar.txt

    func todoAdd(_ path: String, text: String) throws {
        let current = state.text(path) ?? ""
        let line = DayString.today + " " + text
        state.setText(path, current.isEmpty || current.hasSuffix("\n") ? current + line + "\n" : current + "\n" + line + "\n")
    }

    func todoComplete(_ path: String, line: Int) throws {
        var lines = (state.text(path) ?? "").components(separatedBy: "\n")
        guard line >= 0, line < lines.count, !lines[line].hasPrefix("x ") else { return }
        var item = lines[line]
        if item.hasPrefix("("), item.count > 4 {
            let letter = item.dropFirst().prefix(1)
            item = String(item.dropFirst(4)) + " pri:" + letter
        }
        lines[line] = "x \(DayString.today) " + item
        state.setText(path, lines.joined(separator: "\n"))
    }

    func todoArchive(_ path: String, donePath: String) throws -> Int {
        let lines = (state.text(path) ?? "").components(separatedBy: "\n")
        let done = lines.filter { $0.hasPrefix("x ") }
        state.setText(path, lines.filter { !$0.hasPrefix("x ") }.joined(separator: "\n"))
        state.setText(donePath, (state.text(donePath) ?? "") + done.map { $0 + "\n" }.joined())
        return done.count
    }

    func calendarDays(_ path: String, from: String, to: String) throws -> [CalendarDayEntry] {
        let lines = (state.text(path) ?? "").components(separatedBy: "\n")
        var days: [CalendarDayEntry] = []
        for (index, line) in lines.enumerated() {
            let date = String(line.prefix(10))
            guard date.count == 10, DayString.date(date) != nil, date >= from, date <= to else { continue }
            let parts = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            let rest = parts.count > 3 ? String(parts[3]) : ""
            let items = rest.split(separator: ",").map { raw -> CalendarEntry in
                let text = raw.trimmingCharacters(in: .whitespaces)
                let time = text.split(separator: " ").first.map(String.init).flatMap { $0.contains(":") ? $0 : nil }
                let times = time?.split(separator: "-").map(String.init) ?? []
                return CalendarEntry(text: text, start: times.first, end: times.count > 1 ? times[1] : nil,
                                     place: text.split(separator: " ").first { $0.hasPrefix("@") }.map { String($0.dropFirst()) },
                                     projects: [], tags: [])
            }
            days.append(CalendarDayEntry(date: date, week: parts.count > 1 ? String(parts[1]) : "", weekday: parts.count > 2 ? String(parts[2]) : "",
                                         line: index, items: items.filter { !$0.text.isEmpty }, hijri: nil))
        }
        return days
    }

    func calendarAdd(_ path: String, date: String, text: String) throws {
        var lines = (state.text(path) ?? "").components(separatedBy: "\n")
        if let index = lines.firstIndex(where: { $0.hasPrefix(date) }) {
            let parts = lines[index].split(separator: " ", maxSplits: 3)
            lines[index] += parts.count > 3 ? ", " + text : " " + text
        } else {
            lines.append(date + " " + text)
        }
        state.setText(path, lines.joined(separator: "\n"))
    }

    func calendarGenerateYear(_ path: String, year: Int) throws {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        var lines: [String] = []
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        let names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        guard var day = calendar.date(from: DateComponents(year: year, month: 1, day: 1)) else { return }
        while calendar.component(.year, from: day) == year {
            let week = calendar.component(.weekOfYear, from: day)
            let weekday = Calendar(identifier: .gregorian).component(.weekday, from: day)
            lines.append("\(formatter.string(from: day)) w\(String(format: "%02d", week)) \(names[weekday - 1])")
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        let current = state.text(path) ?? ""
        state.setText(path, current + (current.isEmpty || current.hasSuffix("\n") ? "" : "\n") + lines.joined(separator: "\n") + "\n")
    }

    func calendarSortMerge(_ path: String) throws {
        let lines = (state.text(path) ?? "").components(separatedBy: "\n").filter { !$0.isEmpty }
        state.setText(path, lines.sorted().joined(separator: "\n") + "\n")
    }

    func agenda(from: String, to: String) throws -> [AgendaEntry] {
        try tasks(TaskQuery()).compactMap { task in
            guard let due = task.due, due >= from, due <= to else { return nil }
            return AgendaEntry(date: due, start: nil, end: nil, title: task.text, source: task.source.rawValue, path: task.path, line: task.line)
        }
    }

    // MARK: Slides, capture, ink blocks

    func slides(notePath: String, text: String) throws -> SlideDeckInfo {
        let body = MarkdownPreview.body(text)
        let parts = body.components(separatedBy: "\n\n---\n\n")
        let chunks = parts.count > 1 ? parts : [body, "## " + LibraryPath.stem(notePath) + "\n\nThe end."]
        var offset = (text as NSString).length - (body as NSString).length
        var slides: [SlideEntry] = []
        for chunk in chunks {
            var visible: [String] = []
            var notes: [String] = []
            var inNotes = false
            for line in chunk.components(separatedBy: "\n") {
                if line.lowercased().hasPrefix("note:") { inNotes = true; notes.append(String(line.dropFirst(5))); continue }
                if inNotes { notes.append(line) } else { visible.append(line) }
            }
            let length = (chunk as NSString).length
            slides.append(SlideEntry(start: offset, end: offset + length,
                                     html: StubMarkdown.html(visible.joined(separator: "\n"), resolve: { _ in nil }),
                                     notes: notes.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)))
            offset += length + 7
        }
        return SlideDeckInfo(aspect: "16:9", theme: "default", rtl: MarkdownStyler.startsRightToLeft(body), slides: slides)
    }

    func quickCapture(kind: String, via: String) throws -> LibraryEntry {
        if (try? item("Inbox")) == nil { _ = try createFolder(in: "", name: "Inbox") }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH.mm"
        let name = formatter.string(from: Date())
        return kind == "notebook" ? try createNotebook(in: "Inbox", title: name) : try createNote(in: "Inbox", title: name)
    }

    func inkBlockRefs(notePath: String, text: String) -> [InkBlockReference] { [] }

    func markdownHTML(_ text: String, notePath: String, theme: String) -> String? { nil }
    func renderKey(kind: String, source: String, theme: String) -> String? { nil }
}
