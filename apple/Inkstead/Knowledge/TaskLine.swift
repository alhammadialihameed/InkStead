// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// One Markdown task line, split into its marker, its text and the fields
/// the Obsidian Tasks plugin writes after the text (LRN-01). The editor
/// edits a line in place with this; the core reads the vault's tasks.
struct TaskLine: Equatable {
    var indent: String
    var marker: String
    var done: Bool
    var text: String
    var fields: TaskFieldValues
    var doneDate: String?

    /// The UTF-16 length of `- [ ] ` with its indent.
    var prefixLength: Int { (indent as NSString).length + (marker as NSString).length + 5 }

    /// The indent in columns, with a tab counted as four.
    var indentWidth: Int { indent.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } }

    private static let lineRegex = try! NSRegularExpression(pattern: #"^([ \t]*)([-*+]|\d+[.)]) \[([ xX])\](?: (.*))?$"#)

    init?(_ line: String) {
        let ns = line as NSString
        guard let m = Self.lineRegex.firstMatch(in: line, range: NSRange(location: 0, length: ns.length)) else { return nil }
        func group(_ i: Int) -> String {
            let r = m.range(at: i)
            return r.location == NSNotFound ? "" : ns.substring(with: r)
        }
        indent = group(1)
        marker = group(2)
        done = group(3) != " "
        var fields = TaskFieldValues()
        var doneDate: String?
        text = Self.parseFields(group(4), into: &fields, doneDate: &doneDate)
        self.fields = fields
        self.doneDate = doneDate
    }

    init(indent: String = "", marker: String = "-", done: Bool = false, text: String,
         fields: TaskFieldValues = TaskFieldValues(), doneDate: String? = nil) {
        self.indent = indent
        self.marker = marker
        self.done = done
        self.text = text
        self.fields = fields
        self.doneDate = doneDate
    }

    // MARK: Fields

    static let priorityMarks = ["", "🔺", "⏫", "🔼", "🔽", "⏬"]
    static let priorityWords = ["", "highest", "high", "medium", "low", "lowest"]

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern)
    }

    private static let dueRegex = regex(#"\s*📅\x{FE0F}?\s*(\d{4}-\d{2}-\d{2})"#)
    private static let scheduledRegex = regex(#"\s*⏳\x{FE0F}?\s*(\d{4}-\d{2}-\d{2})"#)
    private static let startRegex = regex(#"\s*🛫\x{FE0F}?\s*(\d{4}-\d{2}-\d{2})"#)
    private static let doneRegex = regex(#"\s*✅\x{FE0F}?\s*(\d{4}-\d{2}-\d{2})"#)
    private static let recurrenceRegex = regex(#"\s*🔁\x{FE0F}?\s*([^📅⏳🛫✅🔺⏫🔼🔽⏬(\[]+)"#)
    private static let priorityRegex = regex(#"\s*(🔺|⏫|🔼|🔽|⏬)\x{FE0F}?"#)
    private static let reminderRegex = regex(#"\s*\(@(\d{4}-\d{2}-\d{2} \d{1,2}:\d{2}(?: [A-Za-z_/+-]+)?)\)"#)
    private static let dataviewRegex = regex(#"\s*\[([A-Za-z]+)::\s*([^\]]*)\]"#)

    /// Takes the fields out of `text` and returns what is left.
    private static func parseFields(_ text: String, into fields: inout TaskFieldValues, doneDate: inout String?) -> String {
        var rest = text
        func take(_ regex: NSRegularExpression) -> String? {
            let ns = rest as NSString
            guard let m = regex.firstMatch(in: rest, range: NSRange(location: 0, length: ns.length)) else { return nil }
            let value = ns.substring(with: m.range(at: 1))
            rest = ns.replacingCharacters(in: m.range, with: "")
            return value
        }
        if let v = take(reminderRegex) { fields.reminder = v }
        if let v = take(dueRegex) { fields.due = v }
        if let v = take(scheduledRegex) { fields.scheduled = v }
        if let v = take(startRegex) { fields.start = v }
        if let v = take(doneRegex) { doneDate = v }
        if let v = take(recurrenceRegex) { fields.recurrence = v.trimmingCharacters(in: .whitespaces) }
        if let v = take(priorityRegex), let index = priorityMarks.firstIndex(of: v) { fields.priority = index }
        // Dataview inline fields (Q-LRN-6).
        while true {
            let ns = rest as NSString
            guard let m = dataviewRegex.firstMatch(in: rest, range: NSRange(location: 0, length: ns.length)) else { break }
            let key = ns.substring(with: m.range(at: 1)).lowercased()
            let value = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespaces)
            rest = ns.replacingCharacters(in: m.range, with: "")
            switch key {
            case "due": fields.due = value
            case "scheduled": fields.scheduled = value
            case "start": fields.start = value
            case "completion": doneDate = value
            case "repeat": fields.recurrence = value
            case "reminder": fields.reminder = value
            case "priority": fields.priority = priorityWords.firstIndex(of: value.lowercased()) ?? 0
            default:
                // Not ours: keep it in the text, but stop looping on it.
                return rest.trimmingCharacters(in: .whitespaces) + " " + ns.substring(with: m.range).trimmingCharacters(in: .whitespaces)
            }
        }
        return rest.trimmingCharacters(in: .whitespaces)
    }

    /// The whole line, with fields in the order the Tasks plugin writes them.
    func write(syntax: String) -> String {
        var parts = [text]
        if syntax == "dataview" {
            if fields.priority > 0, fields.priority < Self.priorityWords.count {
                parts.append("[priority:: \(Self.priorityWords[fields.priority])]")
            }
            if let v = fields.recurrence, !v.isEmpty { parts.append("[repeat:: \(v)]") }
            if let v = fields.start { parts.append("[start:: \(v)]") }
            if let v = fields.scheduled { parts.append("[scheduled:: \(v)]") }
            if let v = fields.due { parts.append("[due:: \(v)]") }
            if done, let v = doneDate { parts.append("[completion:: \(v)]") }
        } else {
            if fields.priority > 0, fields.priority < Self.priorityMarks.count { parts.append(Self.priorityMarks[fields.priority]) }
            if let v = fields.recurrence, !v.isEmpty { parts.append("🔁 " + v) }
            if let v = fields.start { parts.append("🛫 " + v) }
            if let v = fields.scheduled { parts.append("⏳ " + v) }
            if let v = fields.due { parts.append("📅 " + v) }
            if done, let v = doneDate { parts.append("✅ " + v) }
        }
        if let v = fields.reminder { parts.append("(@\(v))") }
        let body = parts.filter { !$0.isEmpty }.joined(separator: " ")
        return indent + marker + (done ? " [x] " : " [ ] ") + body
    }
}

/// A date phrase found in the task being typed, offered as a chip.
struct TaskDateSuggestion: Equatable {
    var lineRange: NSRange
    var match: NaturalDateMatch
}

/// Recurrence rules in the Tasks plugin's words ("every week", "every 2
/// days", "every weekday", "every monday").
enum Recurrence {
    private static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    /// The next day after `day` (YYYY-MM-DD), or nil for a rule we can't read.
    static func next(_ rule: String, after day: String) -> String? {
        guard let date = DayString.date(day) else { return nil }
        let calendar = Calendar.current
        var words = rule.lowercased().split(separator: " ").map(String.init)
        if let i = words.firstIndex(of: "when") { words = Array(words[..<i]) }
        guard words.first == "every" else { return nil }
        words.removeFirst()
        var count = 1
        if let first = words.first, let n = Int(first) {
            count = max(1, n)
            words.removeFirst()
        }
        guard let unit = words.first else { return nil }
        let component: Calendar.Component
        switch unit {
        case "day", "days": component = .day
        case "week", "weeks": component = .weekOfYear
        case "month", "months": component = .month
        case "year", "years": component = .year
        case "weekday":
            var next = calendar.date(byAdding: .day, value: 1, to: date) ?? date
            while calendar.isDateInWeekend(next) { next = calendar.date(byAdding: .day, value: 1, to: next) ?? next }
            return DayString.make(next)
        default:
            guard let target = weekdays.firstIndex(of: unit) else { return nil }
            var next = calendar.date(byAdding: .day, value: 1, to: date) ?? date
            while calendar.component(.weekday, from: next) != target + 1 {
                next = calendar.date(byAdding: .day, value: 1, to: next) ?? next
            }
            return DayString.make(next)
        }
        return calendar.date(byAdding: component, value: count, to: date).map { DayString.make($0) }
    }

    /// The rule in the app's language, for the date picker and the task row.
    static func display(_ rule: String) -> String {
        // todo.txt's `rec:1w` reads as "every week" (flow 9).
        switch TaskRepeat.normalized(rule) {
        case "every day": KL.tr("Every day")
        case "every weekday": KL.tr("Every weekday")
        case "every week": KL.tr("Every week")
        case "every 2 weeks": KL.tr("Every 2 weeks")
        case "every month": KL.tr("Every month")
        case "every year": KL.tr("Every year")
        default: rule
        }
    }

    static let presets = ["every day", "every weekday", "every week", "every month", "every year"]
}

/// Checklist edits done in the app on the open note's text (LRN-01).
enum ChecklistEditing {
    struct Edit: Equatable {
        var range: NSRange
        var replacement: String
    }

    private struct Line {
        var range: NSRange
        var text: String
        var task: TaskLine?
        var indent: Int
    }

    private static func lines(_ text: String) -> [Line] {
        let ns = text as NSString
        var result: [Line] = []
        var location = 0
        while location <= ns.length {
            let range = MarkdownText.lineRange(in: ns, at: location)
            let string = ns.substring(with: range)
            let task = TaskLine(string)
            let lead = string.prefix { $0 == " " || $0 == "\t" }
            result.append(Line(range: range, text: string, task: task,
                               indent: lead.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }))
            let next = NSMaxRange(range) + 1
            if next > ns.length || next <= location { break }
            location = next
        }
        return result
    }

    /// Items of the list that holds `line`: each top-level item with its subitems.
    private static func listRegion(_ all: [Line], around line: Int) -> ClosedRange<Int>? {
        guard all.indices.contains(line) else { return nil }
        func inList(_ l: Line) -> Bool { l.task != nil || (l.indent > 0 && !l.text.trimmingCharacters(in: .whitespaces).isEmpty) }
        guard inList(all[line]) else { return nil }
        var first = line
        while first > 0, inList(all[first - 1]) { first -= 1 }
        var last = line
        while last + 1 < all.count, inList(all[last + 1]) { last += 1 }
        while first <= last, all[first].task == nil { first += 1 }
        return first <= last ? first...last : nil
    }

    /// Splits a region into item blocks: a line with the smallest indent
    /// and the deeper lines under it.
    private static func itemBlocks(_ all: [Line], region: ClosedRange<Int>) -> [[Int]] {
        let base = region.map { all[$0].indent }.min() ?? 0
        var blocks: [[Int]] = []
        for i in region {
            if all[i].indent <= base, all[i].task != nil || blocks.isEmpty {
                blocks.append([i])
            } else {
                blocks[blocks.count - 1].append(i)
            }
        }
        return blocks
    }

    /// Checks or unchecks the task on `line` (0-based). A recurring task gets
    /// its next copy above it; in a checklist the item moves with its subitems.
    static func toggle(text: String, line: Int, moveChecked: Bool, today: String, syntax: String) -> Edit? {
        let all = lines(text)
        guard all.indices.contains(line), var task = all[line].task, let region = listRegion(all, around: line) else { return nil }
        var texts = all.map(\.text)

        task.done.toggle()
        var extra: String?
        if task.done {
            if !moveChecked { task.doneDate = today }
            if let rule = task.fields.recurrence, !rule.isEmpty {
                extra = nextOccurrence(of: task, rule: rule, syntax: syntax)
                task.doneDate = today
            }
        } else {
            task.doneDate = nil
        }
        texts[line] = task.write(syntax: syntax)

        let indices = itemBlocks(all, region: region)
        var blocks = indices.map { $0.map { texts[$0] } }
        guard var blockIndex = indices.firstIndex(where: { $0.contains(line) }) else { return nil }
        if let extra {
            // The next occurrence goes above the one just checked.
            blocks.insert([extra], at: blockIndex)
            blockIndex += 1
        }
        if moveChecked, indices[blockIndex - (extra == nil ? 0 : 1)].first == line {
            let moved = blocks.remove(at: blockIndex)
            if task.done {
                blocks.append(moved)
            } else {
                let firstChecked = blocks.firstIndex { TaskLine($0[0])?.done == true } ?? blocks.count
                blocks.insert(moved, at: firstChecked)
            }
        }
        let replacement = blocks.flatMap { $0 }.joined(separator: "\n")
        let start = all[region.lowerBound].range.location
        let range = NSRange(location: start, length: NSMaxRange(all[region.upperBound].range) - start)
        return Edit(range: range, replacement: replacement)
    }

    /// The next copy of a recurring task, with every date moved by the rule.
    private static func nextOccurrence(of task: TaskLine, rule: String, syntax: String) -> String? {
        guard let anchor = task.fields.due ?? task.fields.scheduled ?? task.fields.start,
              let next = Recurrence.next(rule, after: anchor),
              let anchorDate = DayString.date(anchor), let nextDate = DayString.date(next) else { return nil }
        let shift = Calendar.current.dateComponents([.day], from: anchorDate, to: nextDate).day ?? 0
        var copy = task
        copy.done = false
        copy.doneDate = nil
        copy.fields.due = task.fields.due.map { DayString.adding(days: shift, to: $0) }
        copy.fields.scheduled = task.fields.scheduled.map { DayString.adding(days: shift, to: $0) }
        copy.fields.start = task.fields.start.map { DayString.adding(days: shift, to: $0) }
        if let reminder = task.fields.reminder {
            let parts = reminder.split(separator: " ", maxSplits: 1).map(String.init)
            copy.fields.reminder = DayString.adding(days: shift, to: parts[0]) + (parts.count > 1 ? " " + parts[1] : "")
        }
        return copy.write(syntax: syntax)
    }

    /// The checked top-level items at the end of the last list in a
    /// checklist note: from the first of them to the end of that list.
    static func checkedGroup(in text: String) -> (range: NSRange, count: Int)? {
        let all = lines(text)
        guard let last = all.lastIndex(where: { $0.task != nil }), let region = listRegion(all, around: last) else { return nil }
        let blocks = itemBlocks(all, region: region)
        var count = 0
        var first: Int?
        for block in blocks.reversed() {
            guard all[block[0]].task?.done == true else { break }
            count += 1
            first = block[0]
        }
        guard let first, count > 0 else { return nil }
        let start = all[first].range.location
        let end = NSMaxRange(all[region.upperBound].range)
        return (NSRange(location: start, length: end - start), count)
    }
}

/// Merges handwriting block references (MD-18) and safe live tables into the parsed blocks.
enum RichBlockMerge {
    static func merge(_ blocks: [MarkdownBlock], inkBlocks: [InkBlockReference]) -> [MarkdownBlock] {
        guard !inkBlocks.isEmpty else { return blocks }
        var result = blocks
        for ref in inkBlocks {
            // An embed inside a code block or a column is just text there.
            if blocks.contains(where: { $0.start <= ref.start && ref.end <= $0.end }) { continue }
            result.append(MarkdownBlock(
                start: ref.start, end: ref.end, contentStart: ref.start, contentEnd: ref.end,
                kind: .inkBlock, info: ref.svgPath, title: "", fold: 0, color: nil, depth: 1, columns: []
            ))
        }
        return result.sorted { $0.start < $1.start }
    }

    static func merge(_ blocks: [MarkdownBlock], tables: [MarkdownTable]) -> [MarkdownBlock] {
        let safe = tables.filter(\.safeToDraw)
        guard !safe.isEmpty else { return blocks }
        var result = blocks
        for table in safe {
            if blocks.contains(where: { $0.start < table.end && table.start < $0.end }) { continue }
            result.append(MarkdownBlock(
                start: table.start, end: table.end, contentStart: table.start, contentEnd: table.end,
                kind: .table, info: "", title: "", fold: 0, color: nil, depth: 1, columns: [], table: table
            ))
        }
        return result.sorted { $0.start < $1.start }
    }
}
