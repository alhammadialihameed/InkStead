// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The words and choices of flow 9 (tasks and reminders) that the screens
// share: priority as High, Medium, Low and None, repeat as Never, Daily,
// Weekly, Monthly and Custom, dates as the prototype writes them ("Fri,
// Oct 23"), the Later times of a reminder, the missed reminders and the
// filters of the Tasks screen.

// MARK: - Priority

/// Priority as the prototype shows it. A Markdown task writes the Tasks
/// plugin's ⏫ 🔼 🔽, a todo.txt task (A) (B) (C); the outer levels (🔺 ⏬,
/// (D) (E)) read as the nearest of the three.
enum TaskPriority: String, CaseIterable, Identifiable, Codable {
    case high, medium, low, none

    var id: String { rawValue }

    init(level: Int, source: TaskSource) {
        switch (source, level) {
        case (_, 0): self = .none
        case (.todotxt, 1): self = .high
        case (.todotxt, 2): self = .medium
        case (.todotxt, _): self = .low
        case (_, 1), (_, 2): self = .high
        case (_, 3): self = .medium
        default: self = .low
        }
    }

    init(_ task: TaskEntry) { self.init(level: task.priority, source: task.source) }

    /// The level to write; `current` stays when it already reads as this choice.
    func level(for source: TaskSource, keeping current: Int = 0) -> Int {
        if TaskPriority(level: current, source: source) == self { return current }
        switch (self, source) {
        case (.none, _): return 0
        case (.high, .todotxt): return 1
        case (.medium, .todotxt): return 2
        case (.low, .todotxt): return 3
        case (.high, _): return 2
        case (.medium, _): return 3
        case (.low, _): return 4
        }
    }

    /// Priority as a letter on every source (T1, Ali): A high, B medium, C low. A file keeps its own syntax (todo.txt
    /// "(A)", Tasks "⏫"); Highest reads as A and Lowest as C.
    var title: String {
        switch self {
        case .high: "A"
        case .medium: "B"
        case .low: "C"
        case .none: KL.tr("None")
        }
    }

    /// "Priority A", for a chip and a flag's label.
    var longTitle: String {
        switch self {
        case .high: KL.tr("Priority A")
        case .medium: KL.tr("Priority B")
        case .low: KL.tr("Priority C")
        case .none: KL.tr("No priority")
        }
    }
}

// MARK: - Repeat

/// Repeat as the picker offers it. Markdown writes the Tasks plugin's words
/// ("every week"), todo.txt Simpletask's `rec:` ("1w").
enum TaskRepeat: String, CaseIterable, Identifiable {
    case never, daily, weekly, monthly, custom

    var id: String { rawValue }

    init(rule: String?) {
        guard let rule = rule?.trimmingCharacters(in: .whitespaces).lowercased(), !rule.isEmpty else {
            self = .never
            return
        }
        switch Self.normalized(rule) {
        case "every day": self = .daily
        case "every week": self = .weekly
        case "every month": self = .monthly
        default: self = .custom
        }
    }

    /// A todo.txt rule ("+1w", "2d") in the Tasks plugin's words; other rules as they are.
    static func normalized(_ rule: String) -> String {
        var r = rule.trimmingCharacters(in: .whitespaces).lowercased()
        if r.hasPrefix("+") { r.removeFirst() }
        guard let unit = r.last, "dwmyb".contains(unit) else { return r }
        let count = r.dropLast()
        guard count.isEmpty || count.allSatisfy(\.isNumber), let n = count.isEmpty ? 1 : Int(count), n > 0 else { return r }
        let word: String
        switch unit {
        case "d": word = "day"
        case "w": word = "week"
        case "m": word = "month"
        case "y": word = "year"
        default: return n == 1 ? "every weekday" : r
        }
        return n == 1 ? "every \(word)" : "every \(n) \(word)s"
    }

    /// The rule to write for this choice in a file of `source`.
    func rule(for source: TaskSource) -> String? {
        let todo = source == .todotxt
        switch self {
        case .never: return nil
        case .daily: return todo ? "1d" : "every day"
        case .weekly: return todo ? "1w" : "every week"
        case .monthly: return todo ? "1m" : "every month"
        case .custom: return todo ? "2w" : "every 2 weeks"
        }
    }

    /// The custom rules the picker offers, as they are written.
    static func customRules(for source: TaskSource) -> [String] {
        source == .todotxt ? ["2w", "1b", "1y"] : ["every 2 weeks", "every weekday", "every year"]
    }

    var title: String {
        switch self {
        case .never: KL.tr("Never")
        case .daily: KL.tr("Daily")
        case .weekly: KL.tr("Weekly")
        case .monthly: KL.tr("Monthly")
        case .custom: KL.tr("Custom")
        }
    }
}

// MARK: - Dates

extension TaskDates {
    /// A due date as flow 9 writes it: "Today", "Tomorrow", or "Fri, Oct 23".
    static func due(_ day: String, today: String = DayString.today, locale: Locale = AppSettings.shared.locale) -> String {
        if day == today { return KL.tr("Today") }
        if day == DayString.adding(days: 1, to: today) { return KL.tr("Tomorrow") }
        return weekdayDate(day, locale: locale)
    }

    /// "Fri, Oct 23" in the app language.
    static func weekdayDate(_ day: String, locale: Locale = AppSettings.shared.locale) -> String {
        guard let date = DayString.date(day) else { return day }
        return date.formatted(Date.FormatStyle(locale: locale).weekday(.abbreviated).month(.abbreviated).day())
    }

    /// "Sun 25", for the picker's Today and Tomorrow.
    static func weekdayNumber(_ day: String, locale: Locale = AppSettings.shared.locale) -> String {
        guard let date = DayString.date(day) else { return day }
        return date.formatted(Date.FormatStyle(locale: locale).weekday(.abbreviated).day())
    }

    /// "Tuesday", for the picker's third quick day.
    static func weekdayName(_ day: String, locale: Locale = AppSettings.shared.locale) -> String {
        guard let date = DayString.date(day) else { return day }
        return date.formatted(Date.FormatStyle(locale: locale).weekday(.wide))
    }

    /// "Oct 27".
    static func monthDay(_ day: String, locale: Locale = AppSettings.shared.locale) -> String {
        guard let date = DayString.date(day) else { return day }
        return date.formatted(Date.FormatStyle(locale: locale).month(.abbreviated).day())
    }

    /// A reminder on a task row: the time, with the weekday when it rings on
    /// another day than the task is due ("Fri 19:00").
    static func reminderLabel(_ reminder: String, due: String?, locale: Locale = AppSettings.shared.locale) -> String {
        guard let date = DayString.reminderDate(reminder) else { return reminder }
        let time = date.formatted(Date.FormatStyle(locale: locale).hour().minute())
        let day = String(reminder.prefix(10))
        guard let due, day != due else { return time }
        return date.formatted(Date.FormatStyle(locale: locale).weekday(.abbreviated)) + " " + time
    }

    /// "9:00", "13:00" in the app language's clock.
    static func clock(hour: Int, minute: Int, locale: Locale = AppSettings.shared.locale) -> String {
        var c = DateComponents()
        c.year = 2026
        c.month = 1
        c.day = 1
        c.hour = hour
        c.minute = minute
        guard let date = Calendar(identifier: .gregorian).date(from: c) else { return "\(hour):\(minute)" }
        return date.formatted(Date.FormatStyle(locale: locale).hour().minute())
    }

    /// The quick days of the picker: today, tomorrow, the day after (named by
    /// its weekday) and next Monday.
    static func quickDays(today: String = DayString.today, calendar: Calendar = .current) -> [String] {
        let day3 = DayString.adding(days: 2, to: today)
        var monday = DayString.adding(days: 1, to: today)
        if let date = DayString.date(today) {
            let weekday = calendar.component(.weekday, from: date)
            // Sunday 1 ... Saturday 7: days to the next Monday, never today.
            // At least three days ahead, so it is never Tomorrow or the third day too.
            let ahead = (9 - weekday) % 7
            monday = DayString.adding(days: ahead < 3 ? ahead + 7 : ahead, to: today)
        }
        return [today, DayString.adding(days: 1, to: today), day3, monday]
    }
}

// MARK: - Later

/// Later on a reminder that rang (flow 9, Notify A1): In 10 minutes, In 1
/// hour, Tomorrow 9:00. The new time is written into the task's file.
enum ReminderLater: String, CaseIterable, Identifiable {
    case tenMinutes, hour, tomorrow

    var id: String { rawValue }

    static let actionPrefix = "inkstead.task.later."
    var actionIdentifier: String { Self.actionPrefix + rawValue }

    /// When the reminder rings again, from `now`, to the minute.
    func date(from now: Date, calendar: Calendar = .current) -> Date {
        let minute = calendar.dateInterval(of: .minute, for: now)?.start ?? now
        switch self {
        case .tenMinutes:
            return minute.addingTimeInterval(10 * 60)
        case .hour:
            return minute.addingTimeInterval(3600)
        case .tomorrow:
            let start = calendar.startOfDay(for: now)
            let next = calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86400)
            return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: next) ?? next
        }
    }

    var title: String {
        switch self {
        case .tenMinutes: KL.tr("In 10 minutes")
        case .hour: KL.tr("In 1 hour")
        case .tomorrow: KL.tr("Tomorrow, \(TaskDates.clock(hour: 9, minute: 0))")
        }
    }
}

// MARK: - Missed reminders

enum MissedReminders {
    /// One row per task that is still open, the latest ring of each, oldest first.
    static func group(_ reminders: [ReminderEntry], open: Set<String>? = nil) -> [ReminderEntry] {
        var latest: [String: ReminderEntry] = [:]
        for reminder in reminders where open?.contains(reminder.taskID) ?? true {
            if let seen = latest[reminder.taskID], seen.fireAtMs >= reminder.fireAtMs { continue }
            latest[reminder.taskID] = reminder
        }
        return latest.values.sorted { ($0.fireAtMs, $0.id) < ($1.fireAtMs, $1.id) }
    }

    /// Why they were missed, in the Knowledge table: an iPhone says iPhone, not tablet.
    static func offKey(phone: Bool) -> String {
        phone ? "Your iPhone was off when these were due." : "Your tablet was off when these were due."
    }

    /// "3 missed reminders", or "1 missed reminder".
    static func title(_ count: Int) -> String {
        count == 1 ? KL.tr("1 missed reminder") : KL.tr("\(count) missed reminders")
    }
}

// MARK: - Display text

enum TaskText {
    /// A task's text as a row shows it: links by their names, not their brackets.
    static func display(_ text: String) -> String {
        var out = text
        // [[target|alias]] and [[target]].
        while let open = out.range(of: "[["), let close = out.range(of: "]]", range: open.upperBound..<out.endIndex) {
            let inner = out[open.upperBound..<close.lowerBound]
            let name = inner.split(separator: "|", maxSplits: 1).last.map(String.init) ?? String(inner)
            out.replaceSubrange(open.lowerBound..<close.upperBound, with: name.split(separator: "#").first.map(String.init) ?? name)
        }
        // [title](url).
        let link = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\([^)]*\)"#)
        if let link {
            out = link.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: "$1")
        }
        return out
    }

    /// The words of a task that are tags, projects or contexts, as tokens
    /// ("#lab", "+Arabic", "@store").
    static func tokens(_ task: TaskEntry) -> [String] {
        task.tags.map { "#" + $0 } + task.projects.map { "+" + $0 } + task.contexts.map { "@" + $0 }
    }
}

// MARK: - Filters

/// The filters of the Tasks screen (flow 9, Filters A1): sources, the
/// top-level folders, tags and projects, and priority.
struct TaskFilters: Hashable {
    var sources: Set<TaskSource> = []
    var folders: Set<String> = []
    var tags: Set<String> = []
    var priorities: Set<TaskPriority> = []

    var isEmpty: Bool { sources.isEmpty && folders.isEmpty && tags.isEmpty && priorities.isEmpty }

    /// The folder a task is filed under: its top-level folder, "" at the top.
    static func folder(_ task: TaskEntry) -> String {
        task.path.split(separator: "/").dropLast().first.map(String.init) ?? ""
    }

    func matches(_ task: TaskEntry) -> Bool {
        if !sources.isEmpty, !sources.contains(task.source) { return false }
        if !folders.isEmpty, !folders.contains(Self.folder(task)) { return false }
        if !tags.isEmpty {
            let own = Set(TaskText.tokens(task).map { $0.lowercased() })
            if !tags.contains(where: { want in
                let w = want.lowercased()
                return own.contains(w) || own.contains { $0.hasPrefix(w + "/") }
            }) { return false }
        }
        if !priorities.isEmpty, !priorities.contains(TaskPriority(task)) { return false }
        return true
    }

    /// From a saved view: its own lists, and the core query of older views.
    init(view: SavedTaskView) {
        let q = view.filter
        sources = Set((view.sources ?? []).compactMap(TaskSource.init(rawValue:)))
        folders = Set(q.folders.map { $0.split(separator: "/").first.map(String.init) ?? $0 })
        tags = Set(q.tags.map { $0.hasPrefix("#") ? $0 : "#" + $0 } + q.projects.map { "+" + $0 } + q.contexts.map { "@" + $0 })
        if let names = view.priorities {
            priorities = Set(names.compactMap(TaskPriority.init(rawValue:)))
        } else {
            priorities = Set(q.priorities.map { TaskPriority(level: $0, source: .markdown) })
        }
        // Tokens a view saved with their marks stay as they were.
        if let saved = view.tags { tags = Set(saved) }
    }

    init() {}

    /// For a saved view.
    var query: TaskQuery {
        var q = TaskQuery()
        q.folders = folders.sorted()
        return q
    }

    /// "From Notebooks", "School", "#lab", "High priority": the chips a view
    /// is saved with, for its suggested name.
    var chipNames: [String] {
        sources.map { KL.tr("From \(TaskFilters.sourceTitle($0))") }.sorted()
            + folders.sorted() + tags.sorted() + TaskPriority.allCases.filter(priorities.contains).map(\.longTitle)
    }

    static func sourceTitle(_ source: TaskSource) -> String {
        switch source {
        case .notebook: KL.tr("Handwritten")
        case .markdown: KL.tr("Markdown")
        case .todotxt: KL.tr("todo.txt")
        }
    }
}
