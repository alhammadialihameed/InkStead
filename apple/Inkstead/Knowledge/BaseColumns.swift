// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// How the database screens (flow 3, Views A1 to A4) show a column: its
// kind and icon, its cells as chips, dates or a tasks bar, and its line in
// the summary row. Pure, so the unit tests can check it.

enum BaseColumnKind: Equatable {
    case name, status, choice, date, number, tags, text, tasks

    var systemImage: String {
        switch self {
        case .name: "doc.text"
        case .status: "checkmark.square"
        case .choice: "list.bullet.rectangle"
        case .date: "calendar"
        case .number: "textformat.123"
        case .tags: "number"
        case .text: "textformat"
        case .tasks: "checklist"
        }
    }
}

/// The tone of a status value: the round 4 property chips.
enum StatusTone: Equatable {
    /// Draft, planned, doing and the like: the warning container.
    case open
    /// Done: the success container.
    case done
    case other

    static func of(_ value: String) -> StatusTone {
        switch value.lowercased().trimmingCharacters(in: .whitespaces) {
        case "done", "finished", "complete", "completed": .done
        case "draft", "planned", "todo", "to do", "waiting", "in progress", "doing", "in review", "review", "backlog": .open
        default: .other
        }
    }

    /// Board columns in the order work moves: planned, draft, doing, in
    /// review, done; other values after them, no value last.
    static func rank(_ value: String) -> Int {
        switch value.lowercased().trimmingCharacters(in: .whitespaces) {
        case "backlog", "planned", "todo", "to do": 0
        case "draft": 1
        case "doing", "in progress": 2
        case "in review", "review", "waiting": 3
        case "done", "finished", "complete", "completed": 4
        case "": 6
        default: 5
        }
    }
}

/// Done and all tasks of a note.
struct TaskProgress: Equatable {
    var done: Int
    var total: Int

    static let none = TaskProgress(done: 0, total: 0)

    private static let task = try? NSRegularExpression(pattern: #"^[ \t]*(?:[-*+]|\d+[.)])[ \t]+\[([ xX])\]"#, options: .anchorsMatchLines)

    /// The Markdown tasks (`- [ ]`, `- [x]`) of a note's text, outside code blocks.
    static func count(in text: String) -> TaskProgress {
        var done = 0, total = 0
        var fence: String?
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                let mark = String(trimmed.prefix(3))
                if fence == nil { fence = mark } else if fence == mark { fence = nil }
                continue
            }
            guard fence == nil else { continue }
            let string = String(line)
            guard let regex = task, let match = regex.firstMatch(in: string, range: NSRange(location: 0, length: (string as NSString).length)) else { continue }
            total += 1
            if (string as NSString).substring(with: match.range(at: 1)) != " " { done += 1 }
        }
        return TaskProgress(done: done, total: total)
    }

    var fraction: Double { total == 0 ? 0 : Double(done) / Double(total) }
    var label: String { "\(done)/\(total)" }
}

enum BaseColumns {
    /// The key Inkstead gives the tasks column it adds (not a base property).
    static let tasksKey = "inkstead.tasks"

    /// Properties shown as colored chips, like the prototype's Course.
    static let choiceKeys: Set<String> = ["course", "subject", "class", "category", "type", "project", "area", "kind", "priority", "module"]

    static func plainKey(_ key: String) -> String {
        key.hasPrefix("note.") ? String(key.dropFirst(5)) : key
    }

    static func kind(key: String, values: [String]) -> BaseColumnKind {
        let plain = plainKey(key).lowercased()
        if key == tasksKey { return .tasks }
        if plain == "file.name" || plain == "file.basename" { return .name }
        if plain == "status" { return .status }
        let filled = values.filter { !$0.isEmpty }
        if plain == "tags" || plain == "file.tags" || (!filled.isEmpty && filled.allSatisfy { $0.hasPrefix("[") && $0.hasSuffix("]") }) {
            return .tags
        }
        if !filled.isEmpty, filled.allSatisfy({ day($0) != nil }) { return .date }
        if !filled.isEmpty, filled.allSatisfy({ Double($0) != nil }) { return .number }
        if choiceKeys.contains(plain) { return .choice }
        return .text
    }

    /// The items of a list cell (`["lab","physics"]`), once each.
    static func list(_ cell: String) -> [String] {
        var items: [String] = []
        if let data = cell.data(using: .utf8), let array = try? JSONSerialization.jsonObject(with: data) as? [Any] {
            items = array.map { "\($0)" }
        } else if cell.hasPrefix("["), cell.hasSuffix("]") {
            items = cell.dropFirst().dropLast().split(separator: ",").map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"'")) }
        } else if !cell.isEmpty {
            items = [cell]
        }
        var seen = Set<String>()
        return items.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
    }

    /// "2026-10-25" or "2026-10-25 14:03" as a date.
    static func day(_ cell: String) -> Date? {
        guard cell.range(of: #"^\d{4}-\d{2}-\d{2}( \d{2}:\d{2})?$"#, options: .regularExpression) != nil else { return nil }
        return DayString.date(String(cell.prefix(10)))
    }

    /// "Oct 25", with the year when it isn't this year.
    static func dateLabel(_ cell: String, locale: Locale, now: Date = Date()) -> String {
        guard let date = day(cell) else { return cell }
        let calendar = Calendar(identifier: .gregorian)
        var style = Date.FormatStyle(date: .omitted, time: .omitted).locale(locale).month(.abbreviated).day()
        if calendar.component(.year, from: date) != calendar.component(.year, from: now) { style = style.year() }
        return date.formatted(style)
    }

    /// Up to two letters for a person ("Sara" gives "S").
    static func initial(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).first.map { String($0).uppercased() } ?? ""
    }

    /// One of five chip tones for a choice value, the same for the same value.
    static func choiceTone(_ value: String) -> Int {
        var hash: UInt32 = 5381
        for byte in value.lowercased().utf8 { hash = (hash &* 33) &+ UInt32(byte) }
        return Int(hash % 4)
    }

    /// What the summary row shows under a column, nil for nothing.
    static func summary(kind: BaseColumnKind, values: [String], tasks: [TaskProgress], locale: Locale, now: Date = Date()) -> String? {
        switch kind {
        case .name:
            return KL.tr("\(values.count) notes")
        case .status:
            let done = values.filter { StatusTone.of($0) == .done }.count
            return KL.tr("\(done) of \(values.count) done")
        case .choice:
            let distinct = Set(values.filter { !$0.isEmpty }.map { $0.lowercased() }).count
            return distinct == 0 ? nil : KL.tr("\(distinct) values")
        case .date:
            let dates = values.compactMap { value in day(value).map { ($0, value) } }.sorted { $0.0 < $1.0 }
            guard let first = dates.first, let last = dates.last else { return nil }
            let a = dateLabel(first.1, locale: locale, now: now), b = dateLabel(last.1, locale: locale, now: now)
            return a == b ? a : KL.tr("\(a) to \(b)")
        case .number:
            let numbers = values.compactMap { Double($0) }
            guard !numbers.isEmpty else { return nil }
            let sum = numbers.reduce(0, +)
            return KL.tr("Sum \(sum.formatted(.number.locale(locale)))")
        case .tasks:
            let done = tasks.reduce(0) { $0 + $1.done }, total = tasks.reduce(0) { $0 + $1.total }
            return total == 0 ? nil : KL.tr("\(done) of \(total) tasks")
        case .tags, .text:
            return nil
        }
    }

    /// The board's columns: status values in the order work moves, other
    /// properties as the core sorts them.
    static func orderedGroups(_ groups: [String], groupBy: String?) -> [String] {
        guard let groupBy, plainKey(groupBy).lowercased() == "status" else { return groups }
        return groups.enumerated().sorted { a, b in
            let ra = StatusTone.rank(a.element), rb = StatusTone.rank(b.element)
            return ra == rb ? a.offset < b.offset : ra < rb
        }.map(\.element)
    }

    /// A value typed into a list cell ("lab, physics") as the JSON list the core stores.
    static func listInput(_ text: String) -> String {
        let items = text.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#")) }
            .filter { !$0.isEmpty }
        guard let data = try? JSONSerialization.data(withJSONObject: items), let json = String(data: data, encoding: .utf8) else { return text }
        return json
    }
}
