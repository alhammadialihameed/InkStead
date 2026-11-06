// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// What the database screens (flow 3, Views A1 to A4) read from and write
// into a `.base` file: a view's columns (`order`), sort, filters and
// grouping, and new or removed views. The core runs the query and never
// rewrites the file; these edits change only the lines of the key they are
// about, so keys Inkstead doesn't know stay as they were.

/// A small YAML value: what the keys of a view hold.
indirect enum BaseYAML: Equatable {
    case scalar(String)
    case list([BaseYAML])
    case map([(String, BaseYAML)])

    static func == (a: BaseYAML, b: BaseYAML) -> Bool {
        switch (a, b) {
        case let (.scalar(x), .scalar(y)): x == y
        case let (.list(x), .list(y)): x == y
        case let (.map(x), .map(y)): x.count == y.count && zip(x, y).allSatisfy { $0.0 == $1.0 && $0.1 == $1.1 }
        default: false
        }
    }

    var scalar: String? {
        if case .scalar(let value) = self { return value }
        return nil
    }

    var items: [BaseYAML] {
        switch self {
        case .list(let items): items
        case .scalar(let value): value.isEmpty ? [] : [self]
        case .map: [self]
        }
    }

    subscript(key: String) -> BaseYAML? {
        if case .map(let pairs) = self { return pairs.first { $0.0 == key }?.1 }
        return nil
    }
}

/// A `.base` file's text with the edits the database screens make.
struct BaseFile: Equatable {
    var text: String

    private var lines: [String] { text.components(separatedBy: "\n") }

    private static func indent(_ line: String) -> Int {
        line.prefix { $0 == " " }.count
    }

    private static func isBlank(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty || trimmed.hasPrefix("#")
    }

    private static func isItem(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return trimmed == "-" || trimmed.hasPrefix("- ")
    }

    // MARK: Views

    /// A view's lines: `start..<end`, the dash at `indent`.
    struct ViewSpan: Equatable {
        var start: Int
        var end: Int
        var indent: Int
        var keyIndent: Int
    }

    private var viewsLine: Int? {
        lines.firstIndex { $0.range(of: #"^views\s*:\s*(#.*)?$"#, options: .regularExpression) != nil }
    }

    var viewSpans: [ViewSpan] {
        let lines = lines
        guard let header = viewsLine else { return [] }
        var spans: [ViewSpan] = []
        var i = header + 1
        while i < lines.count, Self.isBlank(lines[i]) { i += 1 }
        guard i < lines.count, Self.isItem(lines[i]) else { return [] }
        let itemIndent = Self.indent(lines[i])
        while i < lines.count {
            let line = lines[i]
            if Self.isBlank(line) { i += 1; continue }
            guard Self.indent(line) == itemIndent, Self.isItem(line) else { break }
            let indent = itemIndent
            var end = i + 1
            while end < lines.count {
                let next = lines[end]
                if !Self.isBlank(next), Self.indent(next) <= itemIndent { break }
                end += 1
            }
            var last = end
            while last > i + 1, Self.isBlank(lines[last - 1]) { last -= 1 }
            let afterDash = line.dropFirst(indent + 1)
            let keyIndent: Int
            if afterDash.trimmingCharacters(in: .whitespaces).isEmpty, i + 1 < last {
                keyIndent = Self.indent(lines[i + 1])
            } else {
                keyIndent = indent + 1 + afterDash.prefix { $0 == " " }.count
            }
            spans.append(ViewSpan(start: i, end: last, indent: itemIndent, keyIndent: keyIndent))
            i = end
        }
        return spans
    }

    /// The view's name as the core gives it ("View 2" when it has none).
    func viewName(_ index: Int) -> String {
        value(view: index, key: "name")?.scalar ?? "View \(index + 1)"
    }

    func viewIndex(named name: String) -> Int? {
        let count = viewSpans.count
        return (0..<count).first { viewName($0) == name } ?? (name.isEmpty && count > 0 ? 0 : nil)
    }

    /// The line where `key` starts in the view and the end of its value.
    private func keyRange(view: Int, key: String) -> (line: Int, end: Int)? {
        let spans = viewSpans
        guard spans.indices.contains(view) else { return nil }
        let span = spans[view]
        let lines = lines
        let pattern = "^" + NSRegularExpression.escapedPattern(for: key) + #"\s*:(\s|$)"#
        var i = span.start
        while i < span.end {
            let line = lines[i]
            let content: Substring
            if i == span.start {
                content = line.dropFirst(min(line.count, span.keyIndent))
            } else if Self.indent(line) == span.keyIndent {
                content = line.dropFirst(span.keyIndent)
            } else {
                i += 1
                continue
            }
            if String(content).range(of: pattern, options: .regularExpression) != nil {
                var end = i + 1
                while end < span.end {
                    let next = lines[end]
                    if !Self.isBlank(next) {
                        let nextIndent = Self.indent(next)
                        if nextIndent < span.keyIndent || (nextIndent == span.keyIndent && !Self.isItem(next)) { break }
                    }
                    end += 1
                }
                while end > i + 1, Self.isBlank(lines[end - 1]) { end -= 1 }
                return (i, end)
            }
            i += 1
        }
        return nil
    }

    /// The value of `key` in the view.
    func value(view: Int, key: String) -> BaseYAML? {
        guard let range = keyRange(view: view, key: key) else { return nil }
        let lines = lines
        let spans = viewSpans
        let first = String(lines[range.line].dropFirst(spans[view].keyIndent))
        guard let colon = first.firstIndex(of: ":") else { return nil }
        let inline = Self.stripComment(String(first[first.index(after: colon)...])).trimmingCharacters(in: .whitespaces)
        if !inline.isEmpty { return Self.parseInline(inline) }
        let block = Array(lines[(range.line + 1)..<range.end]).filter { !Self.isBlank($0) }
        guard !block.isEmpty else { return .scalar("") }
        var index = 0
        return Self.parseBlock(block, &index, indent: Self.indent(block[0]))
    }

    /// Sets (or with nil removes) `key` in the view.
    mutating func set(view: Int, key: String, to value: BaseYAML?) {
        var lines = lines
        let spans = viewSpans
        guard spans.indices.contains(view) else { return }
        let span = spans[view]
        let new = value.map { Self.emit(key: key, value: $0, indent: span.keyIndent) } ?? []
        if let range = keyRange(view: view, key: key) {
            if range.line == span.start {
                // The key sits on the dash line: keep the dash on what follows.
                let dash = String(repeating: " ", count: span.indent) + "-" + String(repeating: " ", count: max(1, span.keyIndent - span.indent - 1))
                var replacement = new
                if !replacement.isEmpty {
                    replacement[0] = dash + replacement[0].dropFirst(span.keyIndent)
                } else if range.end < span.end {
                    var next = lines[range.end]
                    if Self.indent(next) == span.keyIndent {
                        next = dash + next.dropFirst(span.keyIndent)
                        lines[range.end] = next
                    }
                }
                if replacement.isEmpty, range.end >= span.end {
                    lines.removeSubrange(span.start..<span.end)
                } else {
                    lines.replaceSubrange(range.line..<range.end, with: replacement)
                }
            } else {
                lines.replaceSubrange(range.line..<range.end, with: new)
            }
        } else if !new.isEmpty {
            lines.insert(contentsOf: new, at: span.end)
        }
        text = lines.joined(separator: "\n")
    }

    /// Adds a view at the end of `views` (making the key when there is none).
    mutating func appendView(_ pairs: [(String, BaseYAML)]) {
        var lines = lines
        let spans = viewSpans
        let indent = spans.first?.indent ?? 2
        var item: [String] = []
        for (n, pair) in pairs.enumerated() {
            var emitted = Self.emit(key: pair.0, value: pair.1, indent: indent + 2)
            if n == 0, !emitted.isEmpty {
                emitted[0] = String(repeating: " ", count: indent) + "- " + emitted[0].dropFirst(indent + 2)
            }
            item += emitted
        }
        if let last = spans.last {
            lines.insert(contentsOf: item, at: last.end)
        } else if let header = viewsLine {
            lines.insert(contentsOf: item, at: header + 1)
        } else {
            while let tail = lines.last, tail.isEmpty { lines.removeLast() }
            lines.append("views:")
            lines += item
            lines.append("")
        }
        text = lines.joined(separator: "\n")
    }

    mutating func removeView(_ index: Int) {
        let spans = viewSpans
        guard spans.indices.contains(index), spans.count > 1 else { return }
        var lines = lines
        lines.removeSubrange(spans[index].start..<spans[index].end)
        text = lines.joined(separator: "\n")
    }

    // MARK: Reading and writing YAML

    static func stripComment(_ text: String) -> String {
        var quote: Character?
        var previous: Character = " "
        for (offset, char) in text.enumerated() {
            if let q = quote {
                if char == q { quote = nil }
            } else if char == "'" || char == "\"" {
                quote = char
            } else if char == "#", previous == " " {
                return String(text.prefix(offset))
            }
            previous = char
        }
        return text
    }

    static func unquote(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespaces)
        if value.count >= 2, value.hasPrefix("'"), value.hasSuffix("'") {
            return String(value.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
        }
        if value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") {
            return String(value.dropFirst().dropLast()).replacingOccurrences(of: "\\\"", with: "\"")
                .replacingOccurrences(of: "\\\\", with: "\\")
        }
        return value
    }

    /// Splits a flow list's items at top-level commas.
    private static func splitFlow(_ body: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var quote: Character?
        var depth = 0
        for char in body {
            if let q = quote {
                if char == q { quote = nil }
            } else if char == "'" || char == "\"" {
                quote = char
            } else if char == "[" || char == "{" || char == "(" {
                depth += 1
            } else if char == "]" || char == "}" || char == ")" {
                depth -= 1
            } else if char == ",", depth == 0 {
                parts.append(current)
                current = ""
                continue
            }
            current.append(char)
        }
        if !current.trimmingCharacters(in: .whitespaces).isEmpty { parts.append(current) }
        return parts.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    static func parseInline(_ text: String) -> BaseYAML {
        let value = text.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("["), value.hasSuffix("]") {
            return .list(splitFlow(String(value.dropFirst().dropLast())).map { parseInline($0) })
        }
        if value.hasPrefix("{"), value.hasSuffix("}") {
            return .map(splitFlow(String(value.dropFirst().dropLast())).compactMap { part in
                guard let colon = mapColon(part) else { return nil }
                return (unquote(String(part[..<colon])), parseInline(String(part[part.index(after: colon)...])))
            })
        }
        return .scalar(unquote(value))
    }

    /// The colon that ends a mapping key (outside quotes, followed by a space or the end).
    private static func mapColon(_ line: String) -> String.Index? {
        var quote: Character?
        var index = line.startIndex
        while index < line.endIndex {
            let char = line[index]
            if let q = quote {
                if char == q { quote = nil }
            } else if char == "'" || char == "\"" {
                quote = char
            } else if char == ":" {
                let next = line.index(after: index)
                if next == line.endIndex || line[next] == " " { return index }
            }
            index = line.index(after: index)
        }
        return nil
    }

    private static func parseBlock(_ lines: [String], _ index: inout Int, indent: Int) -> BaseYAML {
        guard index < lines.count else { return .scalar("") }
        if isItem(lines[index]) {
            var items: [BaseYAML] = []
            while index < lines.count, Self.indent(lines[index]) == indent, isItem(lines[index]) {
                let line = lines[index]
                let rest = String(line.dropFirst(indent + 1)).trimmingCharacters(in: .whitespaces)
                let restIndent = indent + 1 + (line.dropFirst(indent + 1).prefix { $0 == " " }.count)
                index += 1
                if rest.isEmpty {
                    if index < lines.count, Self.indent(lines[index]) > indent {
                        items.append(parseBlock(lines, &index, indent: Self.indent(lines[index])))
                    } else {
                        items.append(.scalar(""))
                    }
                } else if mapColon(stripComment(rest)) != nil, !rest.hasPrefix("'"), !rest.hasPrefix("\"") {
                    // A map item: "- property: x" and keys under it.
                    var nested = [String(repeating: " ", count: restIndent) + rest]
                    while index < lines.count, Self.indent(lines[index]) >= restIndent,
                          !(Self.indent(lines[index]) == indent && isItem(lines[index])) {
                        nested.append(lines[index])
                        index += 1
                    }
                    var inner = 0
                    items.append(parseBlock(nested, &inner, indent: restIndent))
                } else {
                    items.append(parseInline(stripComment(rest)))
                }
            }
            return .list(items)
        }
        var pairs: [(String, BaseYAML)] = []
        while index < lines.count, Self.indent(lines[index]) == indent, !isItem(lines[index]) {
            let line = String(lines[index].dropFirst(indent))
            index += 1
            guard let colon = mapColon(line) else { continue }
            let key = unquote(String(line[..<colon]))
            let inline = stripComment(String(line[line.index(after: colon)...])).trimmingCharacters(in: .whitespaces)
            if !inline.isEmpty {
                pairs.append((key, parseInline(inline)))
            } else if index < lines.count, Self.indent(lines[index]) > indent
                        || (Self.indent(lines[index]) == indent && isItem(lines[index])) {
                pairs.append((key, parseBlock(lines, &index, indent: Self.indent(lines[index]))))
            } else {
                pairs.append((key, .scalar("")))
            }
        }
        return .map(pairs)
    }

    /// A scalar as YAML: plain when that reads back the same, else in single quotes.
    static func quoted(_ value: String) -> String {
        let plain = value.range(of: #"^[A-Za-z0-9_][A-Za-z0-9_. /()-]*$"#, options: .regularExpression) != nil
            && !["true", "false", "null", "yes", "no", "on", "off", "~"].contains(value.lowercased())
            && !value.hasSuffix(" ")
        return plain ? value : "'" + value.replacingOccurrences(of: "'", with: "''") + "'"
    }

    static func emit(key: String, value: BaseYAML, indent: Int) -> [String] {
        let pad = String(repeating: " ", count: indent)
        switch value {
        case .scalar(let s):
            return [pad + quoted(key) + ": " + quoted(s)]
        case .list(let items):
            if items.isEmpty { return [pad + quoted(key) + ": []"] }
            return [pad + quoted(key) + ":"] + emitItems(items, indent: indent + 2)
        case .map(let pairs):
            return [pad + quoted(key) + ":"] + pairs.flatMap { emit(key: $0.0, value: $0.1, indent: indent + 2) }
        }
    }

    private static func emitItems(_ items: [BaseYAML], indent: Int) -> [String] {
        let pad = String(repeating: " ", count: indent)
        return items.flatMap { item -> [String] in
            switch item {
            case .scalar(let s):
                return [pad + "- " + quoted(s)]
            case .map(let pairs):
                var out = pairs.flatMap { emit(key: $0.0, value: $0.1, indent: indent + 2) }
                if !out.isEmpty { out[0] = pad + "- " + out[0].dropFirst(indent + 2) }
                return out
            case .list(let inner):
                return [pad + "-"] + emitItems(inner, indent: indent + 2)
            }
        }
    }
}

// MARK: - The view's settings

extension BaseFile {
    /// The view's columns.
    func order(view: Int) -> [String] {
        value(view: view, key: "order")?.items.compactMap(\.scalar) ?? []
    }

    mutating func setOrder(view: Int, _ columns: [String]) {
        set(view: view, key: "order", to: .list(columns.map { .scalar($0) }))
    }

    /// The view's first sort: the property and whether it runs Z to A.
    func sort(view: Int) -> (property: String, descending: Bool)? {
        guard let first = value(view: view, key: "sort")?.items.first else { return nil }
        if let property = first.scalar { return (property, false) }
        guard let property = first["property"]?.scalar else { return nil }
        return (property, first["direction"]?.scalar?.uppercased() == "DESC")
    }

    mutating func setSort(view: Int, property: String?, descending: Bool) {
        guard let property else {
            set(view: view, key: "sort", to: nil)
            return
        }
        set(view: view, key: "sort", to: .list([.map([("property", .scalar(property)), ("direction", .scalar(descending ? "DESC" : "ASC"))])]))
    }

    func groupBy(view: Int) -> String? {
        guard let value = value(view: view, key: "groupBy") ?? value(view: view, key: "group_by") else { return nil }
        return value.scalar ?? value["property"]?.scalar
    }

    mutating func setGroupBy(view: Int, _ property: String?) {
        set(view: view, key: "group_by", to: nil)
        set(view: view, key: "groupBy", to: property.map { .scalar($0) })
    }

    /// The view's filters as a list of expressions joined by "and"; nil
    /// when they use `or`, `not` or nesting, which these screens leave alone.
    func filterExpressions(view: Int) -> [String]? {
        guard let value = value(view: view, key: "filters") else { return [] }
        switch value {
        case .scalar(let expression): return expression.isEmpty ? [] : [expression]
        case .list(let items): return items.allSatisfy { $0.scalar != nil } ? items.compactMap(\.scalar) : nil
        case .map(let pairs):
            guard pairs.count == 1, pairs[0].0 == "and" else { return nil }
            let items = pairs[0].1.items
            return items.allSatisfy { $0.scalar != nil } ? items.compactMap(\.scalar) : nil
        }
    }

    mutating func setFilterExpressions(view: Int, _ expressions: [String]) {
        set(view: view, key: "filters", to: expressions.isEmpty ? nil : .map([("and", .list(expressions.map { .scalar($0) }))]))
    }
}

// MARK: - Filter chips

/// A view filter as a chip: "Course is Physics 2", "Status is not Planned".
struct BaseFilterChip: Equatable {
    enum Operation: Equatable { case equals, notEquals, contains }

    var property: String
    var operation: Operation
    var value: String

    /// Property names the expression language reads as they are.
    static func canFilter(_ property: String) -> Bool {
        property.range(of: #"^[A-Za-z_][A-Za-z0-9_]*(\.[A-Za-z_][A-Za-z0-9_]*)?$"#, options: .regularExpression) != nil
    }

    var expression: String {
        let literal = "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
        switch operation {
        case .equals: return "\(property) == \(literal)"
        case .notEquals: return "\(property) != \(literal)"
        case .contains: return "\(property).contains(\(literal))"
        }
    }

    init(property: String, operation: Operation, value: String) {
        self.property = property
        self.operation = operation
        self.value = value
    }

    /// The chip for an expression these screens write; nil for any other.
    init?(expression: String) {
        let text = expression.trimmingCharacters(in: .whitespaces)
        let string = #""((?:[^"\\]|\\.)*)""#
        let name = #"([A-Za-z_][A-Za-z0-9_]*(?:\.[A-Za-z_][A-Za-z0-9_]*)?)"#
        if let match = Self.match(text, "^" + name + #"\s*(==|!=)\s*"# + string + "$") {
            property = match[0]
            operation = match[1] == "==" ? .equals : .notEquals
            value = Self.unescape(match[2])
        } else if let match = Self.match(text, "^" + name + #"\.contains\(\s*"# + string + #"\s*\)$"#) {
            property = match[0]
            operation = .contains
            value = Self.unescape(match[1])
        } else if let match = Self.match(text, "^" + name + #"\s*(==|!=)\s*(-?[0-9]+(?:\.[0-9]+)?)$"#) {
            property = match[0]
            operation = match[1] == "==" ? .equals : .notEquals
            value = match[2]
        } else {
            return nil
        }
    }

    private static func unescape(_ text: String) -> String {
        text.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\\\", with: "\\")
    }

    private static func match(_ text: String, _ pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let found = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (1..<found.numberOfRanges).map { index in
            Range(found.range(at: index), in: text).map { String(text[$0]) } ?? ""
        }
    }
}
