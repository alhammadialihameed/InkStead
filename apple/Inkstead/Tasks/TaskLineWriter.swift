// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The line the date and reminder picker of flow 9 shows under its choices
// ("Written to the file as"): what the core's `set_task_fields` will write.
// The core edits a Markdown task's fields in place (a field that is there
// keeps its place and style, a removed one goes with the space before it,
// a new one goes at the end in the Tasks plugin's order) and rewrites a
// todo.txt line's `due:`, `t:`, `rec:` and `rem:` words and its priority.
// This is the same edit in Swift, on UTF-8 bytes as the core does it, so
// the preview is the line that ends up in the file.

enum TaskLineWriter {
    enum Key: CaseIterable {
        case due, scheduled, start, done, created, cancelled, recurrence, priority, reminder, id, dependsOn
    }

    enum Style: Equatable {
        case emoji
        /// `[key:: value]`, or `(key:: value)` when `paren`.
        case dataview(paren: Bool)
        /// `(@date time zone)`.
        case reminder
    }

    struct Field: Equatable {
        var key: Key
        /// Byte range in the line, the marker included.
        var range: Range<Int>
        var value: String
        var style: Style
    }

    struct MarkdownTask: Equatable {
        var bodyStart: Int
        var fields: [Field]

        func field(_ key: Key) -> Field? { fields.first { $0.key == key } }
    }

    // MARK: Tables (fields.rs)

    static let priorityEmoji: [(emoji: String, level: Int, word: String)] = [
        ("🔺", 1, "highest"), ("⏫", 2, "high"), ("🔼", 3, "medium"), ("🔽", 4, "low"), ("⏬", 5, "lowest"),
    ]

    private static let valueEmoji: [(emoji: String, key: Key)] = [
        ("📅", .due), ("🗓", .due), ("⏳", .scheduled), ("⌛", .scheduled), ("🛫", .start), ("✅", .done),
        ("➕", .created), ("❌", .cancelled), ("🔁", .recurrence), ("🆔", .id),
    ]

    /// The Tasks plugin's order for new fields.
    private static let order: [Key] = [
        .priority, .recurrence, .id, .dependsOn, .created, .start, .scheduled, .due, .cancelled, .done, .reminder,
    ]

    private static func emoji(for key: Key) -> String {
        switch key {
        case .due: "📅"
        case .scheduled: "⏳"
        case .start: "🛫"
        case .done: "✅"
        case .created: "➕"
        case .cancelled: "❌"
        case .recurrence: "🔁"
        case .id: "🆔"
        case .dependsOn: "⛔"
        case .priority, .reminder: ""
        }
    }

    private static func dataviewKey(_ key: Key) -> String {
        switch key {
        case .due: "due"
        case .scheduled: "scheduled"
        case .start: "start"
        case .done: "completion"
        case .created: "created"
        case .cancelled: "cancelled"
        case .recurrence: "repeat"
        case .priority: "priority"
        case .reminder: "reminder"
        case .id: "id"
        case .dependsOn: "dependsOn"
        }
    }

    private static func dataviewField(_ name: String) -> Key? {
        switch name.trimmingCharacters(in: .whitespaces).lowercased() {
        case "due": .due
        case "scheduled": .scheduled
        case "start": .start
        case "completion", "done": .done
        case "created": .created
        case "cancelled": .cancelled
        case "repeat", "recurrence": .recurrence
        case "priority": .priority
        case "reminder": .reminder
        case "id": .id
        case "dependson": .dependsOn
        default: nil
        }
    }

    static func priorityLevel(_ value: String) -> Int {
        let v = value.trimmingCharacters(in: .whitespaces)
        return priorityEmoji.first { $0.emoji == v || $0.word.caseInsensitiveCompare(v) == .orderedSame }?.level ?? 0
    }

    static func priorityEmoji(_ level: Int) -> String? { priorityEmoji.first { $0.level == level }?.emoji }

    // MARK: Bytes

    private typealias Bytes = [UInt8]

    private static func string(_ bytes: ArraySlice<UInt8>) -> String { String(decoding: bytes, as: UTF8.self) }

    private static func starts(_ bytes: Bytes, at i: Int, with prefix: String) -> Bool {
        let p = Array(prefix.utf8)
        guard i + p.count <= bytes.count else { return false }
        return Array(bytes[i..<(i + p.count)]) == p
    }

    /// The length of the UTF-8 character starting with `byte`.
    private static func charLength(_ byte: UInt8) -> Int {
        switch byte {
        case 0xF0...0xFF: 4
        case 0xE0...0xEF: 3
        case 0xC0...0xDF: 2
        default: 1
        }
    }

    private static func isDigit(_ b: UInt8) -> Bool { b >= 0x30 && b <= 0x39 }

    private static func isDate(_ bytes: Bytes, at i: Int) -> Bool {
        guard i + 10 <= bytes.count else { return false }
        for j in 0..<10 {
            let b = bytes[i + j]
            if j == 4 || j == 7 { if b != UInt8(ascii: "-") { return false } } else if !isDigit(b) { return false }
        }
        return true
    }

    private static func isSpace(_ b: UInt8) -> Bool { b == 0x20 || b == 0x09 }

    // MARK: Markdown

    /// The list marker and checkbox: `(status byte, body start)`.
    private static func checkbox(_ line: Bytes) -> (Int, Int)? {
        var indent = 0
        while indent < line.count, line[indent] == 0x20 || line[indent] == 0x09 || line[indent] == UInt8(ascii: ">") { indent += 1 }
        guard indent < line.count else { return nil }
        let first = line[indent]
        let marker: Int
        if first == UInt8(ascii: "-") || first == UInt8(ascii: "*") || first == UInt8(ascii: "+") {
            marker = 1
        } else {
            var digits = 0
            while indent + digits < line.count, isDigit(line[indent + digits]) { digits += 1 }
            guard digits > 0, digits <= 9, indent + digits < line.count,
                  line[indent + digits] == UInt8(ascii: ".") || line[indent + digits] == UInt8(ascii: ")") else { return nil }
            marker = digits + 1
        }
        var space = 0
        while indent + marker + space < line.count, isSpace(line[indent + marker + space]) { space += 1 }
        guard space > 0 else { return nil }
        let boxed = indent + marker + space
        guard boxed < line.count, line[boxed] == UInt8(ascii: "[") else { return nil }
        let statusAt = boxed + 1
        guard statusAt < line.count else { return nil }
        let close = statusAt + charLength(line[statusAt])
        guard close < line.count, line[close] == UInt8(ascii: "]") else { return nil }
        let afterBox = close + 1
        guard afterBox == line.count || isSpace(line[afterBox]) else { return nil }
        return (statusAt, afterBox + (afterBox == line.count ? 0 : 1))
    }

    /// Parses a Markdown task line as the core does; nil when it is not one.
    static func parseMarkdown(_ text: String) -> MarkdownTask? {
        var line = Array(text.utf8)
        while let last = line.last, last == 0x0D || last == 0x0A { line.removeLast() }
        guard let (_, bodyStart) = checkbox(line) else { return nil }
        var fields: [Field] = []
        var i = bodyStart
        let end = line.count
        while i < end {
            let b = line[i]
            // Dataview: [key:: value] or (key:: value); reminder (@...).
            if b == UInt8(ascii: "[") || b == UInt8(ascii: "(") {
                let close = b == UInt8(ascii: "[") ? UInt8(ascii: "]") : UInt8(ascii: ")")
                if let closeAt = line[i...].firstIndex(of: close) {
                    let inner = Array(line[(i + 1)..<closeAt])
                    if close == UInt8(ascii: ")"), inner.first == UInt8(ascii: "@"), isDate(inner, at: 1) {
                        let value = string(inner[1...]).trimmingCharacters(in: .whitespaces)
                        fields.append(Field(key: .reminder, range: i..<(closeAt + 1), value: value, style: .reminder))
                        i = closeAt + 1
                        continue
                    }
                    let innerText = string(inner[...])
                    if let sep = innerText.range(of: "::"), let key = dataviewField(String(innerText[..<sep.lowerBound])) {
                        let value = String(innerText[sep.upperBound...]).trimmingCharacters(in: .whitespaces)
                        fields.append(Field(key: key, range: i..<(closeAt + 1), value: value,
                                            style: .dataview(paren: close == UInt8(ascii: ")"))))
                        i = closeAt + 1
                        continue
                    }
                }
            }
            if let p = priorityEmoji.first(where: { starts(line, at: i, with: $0.emoji) }) {
                var length = p.emoji.utf8.count
                if starts(line, at: i + length, with: "\u{FE0F}") { length += 3 }
                fields.append(Field(key: .priority, range: i..<(i + length), value: p.emoji, style: .emoji))
                i += length
                continue
            }
            if let v = valueEmoji.first(where: { starts(line, at: i, with: $0.emoji) }) {
                var length = v.emoji.utf8.count
                if starts(line, at: i + length, with: "\u{FE0F}") { length += 3 }
                var space = 0
                while i + length + space < end, isSpace(line[i + length + space]) { space += 1 }
                let valueStart = i + length + space
                var valueLength = 0
                switch v.key {
                case .recurrence:
                    // Up to the next field marker.
                    var j = valueStart
                    var stop = end
                    while j < end {
                        if valueEmoji.contains(where: { starts(line, at: j, with: $0.emoji) })
                            || priorityEmoji.contains(where: { starts(line, at: j, with: $0.emoji) })
                            || starts(line, at: j, with: "(@") || starts(line, at: j, with: " ^") || starts(line, at: j, with: " #") {
                            stop = j
                            break
                        }
                        j += charLength(line[j])
                    }
                    var trimmed = stop
                    while trimmed > valueStart, isSpace(line[trimmed - 1]) { trimmed -= 1 }
                    valueLength = trimmed - valueStart
                case .id, .dependsOn:
                    var j = valueStart
                    while j < end, !isSpace(line[j]) { j += 1 }
                    valueLength = j - valueStart
                default:
                    valueLength = isDate(line, at: valueStart) ? 10 : 0
                }
                fields.append(Field(key: v.key, range: i..<(valueStart + valueLength),
                                    value: string(line[valueStart..<(valueStart + valueLength)]), style: .emoji))
                i = valueStart + valueLength
                continue
            }
            if starts(line, at: i, with: "⛔") {
                let length = "⛔".utf8.count
                var space = 0
                while i + length + space < end, isSpace(line[i + length + space]) { space += 1 }
                var j = i + length + space
                while j < end, !isSpace(line[j]) { j += 1 }
                fields.append(Field(key: .dependsOn, range: i..<j, value: string(line[(i + length + space)..<j]), style: .emoji))
                i = j
                continue
            }
            i += charLength(b)
        }
        return MarkdownTask(bodyStart: bodyStart, fields: fields)
    }

    private static func render(_ key: Key, _ value: String, style: Style) -> String {
        switch (key, style) {
        case (.reminder, _):
            return "(@\(value))"
        case (_, .dataview(let paren)):
            var v = value
            if key == .priority, let word = priorityEmoji.first(where: { $0.level == priorityLevel(value) })?.word { v = word }
            return paren ? "(\(dataviewKey(key)):: \(v))" : "[\(dataviewKey(key)):: \(v)]"
        case (.priority, _):
            return priorityEmoji(priorityLevel(value)) ?? value
        default:
            return emoji(for: key) + " " + value
        }
    }

    private static func clean(_ value: String?) -> String? {
        guard let v = value?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        return v
    }

    /// The Markdown line after `set_task_fields` with `fields`.
    static func markdown(_ line: String, fields f: TaskFieldValues, dataview: Bool) -> String {
        var eol = ""
        var body = line
        if body.hasSuffix("\r\n") { eol = "\r\n"; body.removeLast() } else if body.hasSuffix("\n") { eol = "\n"; body.removeLast() }
        guard let task = parseMarkdown(body) else { return line }
        let bytes = Array(body.utf8)
        let changes: [(Key, String?)] = [
            (.due, clean(f.due)), (.scheduled, clean(f.scheduled)), (.start, clean(f.start)),
            (.recurrence, clean(f.recurrence)), (.reminder, clean(f.reminder)), (.priority, priorityEmoji(f.priority)),
        ]
        let useDataview = dataview || task.fields.contains { if case .dataview = $0.style { true } else { false } }
        let newStyle: Style = useDataview ? .dataview(paren: false) : .emoji
        var edits: [(Range<Int>, String)] = []
        var appended: [(Key, String)] = []
        for (key, value) in changes {
            switch (task.field(key), value) {
            case (let field?, let value?):
                let text = render(key, value, style: field.style)
                if string(bytes[field.range]) != text { edits.append((field.range, text)) }
            case (let field?, nil):
                var start = field.range.lowerBound
                while start > task.bodyStart, bytes[start - 1] == 0x20 { start -= 1 }
                if start == task.bodyStart {
                    // At the start of the text: take the space after.
                    var end = field.range.upperBound
                    while end < bytes.count, bytes[end] == 0x20 { end += 1 }
                    edits.append((start..<end, ""))
                } else {
                    edits.append((start..<field.range.upperBound, ""))
                }
            case (nil, let value?):
                appended.append((key, render(key, value, style: newStyle)))
            case (nil, nil):
                break
            }
        }
        var out = bytes
        for (range, text) in edits.sorted(by: { $0.0.lowerBound > $1.0.lowerBound }) {
            out.replaceSubrange(range, with: Array(text.utf8))
        }
        if !appended.isEmpty {
            appended.sort { (order.firstIndex(of: $0.0) ?? 99) < (order.firstIndex(of: $1.0) ?? 99) }
            var trimmed = out.count
            while trimmed > 0, isSpace(out[trimmed - 1]) || out[trimmed - 1] == 0x0A || out[trimmed - 1] == 0x0D { trimmed -= 1 }
            // Before a trailing block id.
            var head = Array(out[..<trimmed])
            var tail = Array(out[trimmed...])
            if let p = lastIndex(of: " ^", in: Array(out[..<trimmed])), p + 2 < trimmed,
               out[(p + 2)..<trimmed].allSatisfy({ isAlnum($0) || $0 == UInt8(ascii: "-") }) {
                head = Array(out[..<p])
                tail = Array(out[p...])
            }
            for (_, text) in appended {
                if !head.isEmpty, head.last != 0x20 { head.append(0x20) }
                head += Array(text.utf8)
            }
            out = head + tail
        }
        return string(out[...]) + eol
    }

    private static func isAlnum(_ b: UInt8) -> Bool {
        isDigit(b) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A)
    }

    private static func lastIndex(of needle: String, in bytes: Bytes) -> Int? {
        let n = Array(needle.utf8)
        guard bytes.count >= n.count else { return nil }
        for i in stride(from: bytes.count - n.count, through: 0, by: -1) where Array(bytes[i..<(i + n.count)]) == n {
            return i
        }
        return nil
    }

    // MARK: todo.txt

    struct TodoTask: Equatable {
        var done = false
        var priority: Character?
        var completed: String?
        var created: String?
        var text = ""
    }

    /// One todo.txt line as the core reads it (todotxt.rs `parse`).
    static func parseTodo(_ raw: String) -> TodoTask? {
        let line = raw.hasPrefix("\u{FEFF}") ? String(raw.dropFirst()) : raw
        guard !line.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        var t = TodoTask()
        var rest = Array(line.utf8)[...]
        func trimSpaces() { while rest.first == 0x20 { rest = rest.dropFirst() } }
        if rest.starts(with: Array("x ".utf8)) {
            t.done = true
            rest = rest.dropFirst(2)
            if isDate(Array(rest), at: 0) {
                t.completed = string(rest.prefix(10))
                rest = rest.dropFirst(10)
                trimSpaces()
            }
        } else if rest.count >= 4 {
            let b = Array(rest.prefix(4))
            if b[0] == UInt8(ascii: "("), b[1] >= 0x41, b[1] <= 0x5A, b[2] == UInt8(ascii: ")"), b[3] == 0x20 {
                t.priority = Character(UnicodeScalar(b[1]))
                rest = rest.dropFirst(4)
            }
        }
        let r = Array(rest)
        if isDate(r, at: 0), r.count == 10 || r[10] == 0x20 {
            t.created = string(rest.prefix(10))
            rest = rest.dropFirst(10)
            trimSpaces()
        }
        t.text = string(rest)
        return t
    }

    /// The todo.txt line after `set_task_fields` with `fields` (`todo_set_fields`).
    static func todo(_ line: String, fields f: TaskFieldValues) -> String {
        guard let t = parseTodo(line) else { return line }
        var words = t.text.components(separatedBy: " ").filter { word in
            guard let colon = word.firstIndex(of: ":") else { return true }
            return !["due", "t", "rec", "rem"].contains(String(word[..<colon]))
        }
        while words.last?.isEmpty == true { words.removeLast() }
        if let d = clean(f.due) { words.append("due:" + d) }
        if let d = clean(f.start) ?? clean(f.scheduled) { words.append("t:" + d) }
        if let r = clean(f.recurrence) { words.append("rec:" + r.replacingOccurrences(of: " ", with: "")) }
        if let r = clean(f.reminder) {
            let parts = r.split(separator: " ", omittingEmptySubsequences: true)
            let day = parts.first.map(String.init) ?? ""
            words.append(parts.count > 1 ? "rem:\(day)T\(parts[1])" : "rem:\(day)")
        }
        var out = ""
        if t.done {
            out += "x "
            if let c = t.completed { out += c + " " }
        } else if (1...5).contains(f.priority) {
            out += "(\(Character(UnicodeScalar(UInt8(64 + f.priority))))) "
        }
        if let c = t.created { out += c + " " }
        return out + words.joined(separator: " ")
    }

    /// The line `set_task_fields` writes for `task`, from its line `line` in the file.
    static func written(_ line: String, source: TaskSource, fields: TaskFieldValues, dataview: Bool) -> String {
        switch source {
        case .todotxt: todo(line, fields: fields)
        case .markdown: markdown(line, fields: fields, dataview: dataview)
        case .notebook: line
        }
    }
}
