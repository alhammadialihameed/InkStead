// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 9 (tasks and reminders): the line the picker shows and writes, and
/// reading it back; priority and repeat; dates as the prototype writes
/// them; Later's new time; missed reminders; the filters; where a
/// handwritten task's line is on its page.
@MainActor
final class TasksFlow9Tests: XCTestCase {
    private let us = Locale(identifier: "en_US")

    /// The formatter puts a narrow space before AM and PM.
    private func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{202F}", with: " ") }

    // MARK: The line the picker writes

    func testMarkdownFieldsKeepTheirPlaceAndNewOnesFollowTheTasksOrder() {
        let line = "- [ ] Compare the results with [[Lab 3 springs]] 🔽 📅 2026-10-27 ^abc1"
        var fields = TaskFieldValues(due: "2026-10-28", reminder: "2026-10-28 09:00", priority: 2)
        fields.recurrence = "every week"
        XCTAssertEqual(
            TaskLineWriter.markdown(line, fields: fields, dataview: false),
            "- [ ] Compare the results with [[Lab 3 springs]] ⏫ 📅 2026-10-28 🔁 every week (@2026-10-28 09:00) ^abc1"
        )
    }

    func testMarkdownRemovesFieldsWithTheSpaceBefore() {
        let line = "  - [ ] Water the plants 🔁 every week 📅 2026-11-09 (@2026-11-09 08:00)"
        XCTAssertEqual(TaskLineWriter.markdown(line, fields: TaskFieldValues(), dataview: false), "  - [ ] Water the plants")
    }

    func testMarkdownNewFieldsInEmptyLineGoInTheTasksOrder() {
        let fields = TaskFieldValues(due: "2026-10-27", recurrence: "every month", reminder: "2026-10-27 18:00", priority: 3)
        XCTAssertEqual(TaskLineWriter.markdown("- [ ] Pay rent", fields: fields, dataview: false),
                       "- [ ] Pay rent 🔼 🔁 every month 📅 2026-10-27 (@2026-10-27 18:00)")
    }

    func testDataviewLinesStayDataview() {
        let line = "- [ ] Read chapter 7 [due:: 2026-11-09]"
        let fields = TaskFieldValues(due: "2026-11-10", priority: 4)
        XCTAssertEqual(TaskLineWriter.markdown(line, fields: fields, dataview: false),
                       "- [ ] Read chapter 7 [due:: 2026-11-10] [priority:: low]")
    }

    func testTodoFields() {
        let line = "(B) 2026-10-20 Review Arabic vocabulary +Arabic due:2026-10-25 rem:2026-10-25T18:00"
        var fields = TaskFieldValues(due: "2026-10-26", reminder: "2026-10-26 09:00", priority: 1)
        fields.recurrence = "1w"
        XCTAssertEqual(TaskLineWriter.todo(line, fields: fields),
                       "(A) 2026-10-20 Review Arabic vocabulary +Arabic due:2026-10-26 rec:1w rem:2026-10-26T09:00")
        XCTAssertEqual(TaskLineWriter.todo("x 2026-10-24 Call the dentist due:2026-10-24", fields: TaskFieldValues()),
                       "x 2026-10-24 Call the dentist")
    }

    func testThePickedLineReadsBack() throws {
        let fields = TaskFieldValues(due: "2026-10-27", recurrence: "every week", reminder: "2026-10-27 09:00", priority: 2)
        let written = TaskLineWriter.markdown("- [ ] Water the plants #home", fields: fields, dataview: false)
        let read = try XCTUnwrap(TaskLine(written))
        XCTAssertEqual(read.fields, fields)
        XCTAssertEqual(read.text, "Water the plants #home")
    }

    #if canImport(InksteadCore)
    /// The preview is the line the core writes, for Markdown and todo.txt.
    func testPreviewMatchesTheCore() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-flow9-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let root = folder.appendingPathComponent("Library", isDirectory: true)
        let library = try CoreBridge.openLibrary(path: root.path(percentEncoded: false))
        let knowledge = try XCTUnwrap(library.knowledge)
        let note = try library.createNote(in: "", title: "Chores")
        do {
            let opened = try library.openNote(note.path)
            try opened.setText("# Chores\n\n- [ ] Water the plants 🔽 📅 2026-11-09 ^w1\n- [ ] Call Sara [due:: 2026-11-10]\n")
            try opened.save()
        }
        try knowledge.todoAdd("todo.txt", text: "(B) Review Arabic vocabulary +Arabic due:2026-11-07")

        let cases: [TaskFieldValues] = [
            TaskFieldValues(due: "2026-11-12", recurrence: "every week", reminder: "2026-11-12 18:00", priority: 2),
            TaskFieldValues(priority: 0),
        ]
        for fields in cases {
            for task in try knowledge.tasks(TaskQuery()) {
                var f = fields
                if task.source == .todotxt, f.recurrence != nil { f.recurrence = "1w" }
                let before = try XCTUnwrap(lineOf(task, root: root))
                let preview = TaskLineWriter.written(before, source: task.source, fields: f, dataview: false)
                try knowledge.setTaskFields(task.id, fields: f)
                XCTAssertEqual(try lineOf(task, root: root), preview, "\(task.source) \(f)")
            }
        }
        // And the core reads the picked fields back.
        for task in try knowledge.tasks(TaskQuery()) where task.source == .markdown {
            XCTAssertNil(task.due)
            XCTAssertEqual(task.priority, 0)
        }
    }

    /// The task's line as it is in the file on disk.
    private func lineOf(_ task: TaskEntry, root: URL) throws -> String? {
        let text = try String(contentsOf: root.appendingPathComponent(task.path), encoding: .utf8) as NSString
        return MarkdownText.rangeOfLine(task.line, in: text).map { text.substring(with: $0) }
    }
    #endif

    // MARK: Priority and repeat

    func testPriorityReadsAsTheNearestOfThree() {
        XCTAssertEqual(TaskPriority(level: 1, source: .markdown), .high)
        XCTAssertEqual(TaskPriority(level: 2, source: .markdown), .high)
        XCTAssertEqual(TaskPriority(level: 5, source: .markdown), .low)
        XCTAssertEqual(TaskPriority(level: 2, source: .todotxt), .medium)
        XCTAssertEqual(TaskPriority(level: 4, source: .todotxt), .low)
        XCTAssertEqual(TaskPriority.high.level(for: .markdown), 2)
        XCTAssertEqual(TaskPriority.high.level(for: .todotxt), 1)
        // A 🔺 stays 🔺 when High stays chosen.
        XCTAssertEqual(TaskPriority.high.level(for: .markdown, keeping: 1), 1)
        XCTAssertEqual(TaskPriority.low.level(for: .markdown, keeping: 1), 4)
    }

    func testRepeatReadsBothSyntaxes() {
        XCTAssertEqual(TaskRepeat(rule: "every week"), .weekly)
        XCTAssertEqual(TaskRepeat(rule: "+1w"), .weekly)
        XCTAssertEqual(TaskRepeat(rule: "1d"), .daily)
        XCTAssertEqual(TaskRepeat(rule: "every 2 weeks"), .custom)
        XCTAssertEqual(TaskRepeat(rule: nil), .never)
        XCTAssertEqual(TaskRepeat.monthly.rule(for: .todotxt), "1m")
        XCTAssertEqual(TaskRepeat.monthly.rule(for: .markdown), "every month")
        XCTAssertEqual(TaskRepeat.normalized("2w"), "every 2 weeks")
        XCTAssertEqual(TaskRepeat.normalized("1b"), "every weekday")
    }

    // MARK: Dates

    func testDatesAsThePrototypeWritesThem() {
        XCTAssertEqual(TaskDates.due("2026-10-25", today: "2026-10-25", locale: us), KL.tr("Today"))
        XCTAssertEqual(TaskDates.due("2026-10-26", today: "2026-10-25", locale: us), KL.tr("Tomorrow"))
        XCTAssertEqual(TaskDates.due("2026-10-23", today: "2026-10-25", locale: us), "Fri, Oct 23")
        XCTAssertEqual(TaskDates.due("2026-10-27", today: "2026-10-25", locale: us), "Tue, Oct 27")
    }

    func testReminderLabelNamesTheDayOnlyWhenItIsNotTheDueDay() {
        let same = TaskDates.reminderLabel("2026-10-31 19:00", due: "2026-10-31", locale: us)
        let other = TaskDates.reminderLabel("2026-10-30 19:00", due: "2026-10-31", locale: us)
        XCTAssertEqual(plain(same), "7:00 PM")
        XCTAssertEqual(plain(other), "Fri 7:00 PM")
    }

    func testQuickDaysNeverRepeatTomorrow() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        // Sunday Oct 25: next week is Monday Nov 2, as in the prototype.
        XCTAssertEqual(TaskDates.quickDays(today: "2026-10-25", calendar: calendar),
                       ["2026-10-25", "2026-10-26", "2026-10-27", "2026-11-02"])
        XCTAssertEqual(TaskDates.quickDays(today: "2026-10-28", calendar: calendar).last, "2026-11-02")
        // Saturday: Monday is the third day, so next week is the Monday after.
        XCTAssertEqual(TaskDates.quickDays(today: "2026-11-07", calendar: calendar), ["2026-11-07", "2026-11-08", "2026-11-09", "2026-11-16"])
    }

    func testDraftMovesTheReminderWithTheDueDay() {
        var draft = TaskDateDraft(TaskFieldValues(due: "2026-10-27", reminder: "2026-10-27 09:00"), source: .markdown)
        draft.setDue("2026-10-30")
        XCTAssertEqual(draft.fields.reminder, "2026-10-30 09:00")
        draft.stepReminder(-15)
        XCTAssertEqual(draft.fields.reminder, "2026-10-30 08:45")
        draft.setRepeat("every week")
        draft.clear()
        XCTAssertEqual(draft.fields, TaskFieldValues())
        var fresh = TaskDateDraft(TaskFieldValues(), source: .markdown)
        fresh.setReminder("18:00")
        XCTAssertEqual(fresh.fields.due, DayString.today)
        XCTAssertEqual(fresh.fields.reminder, DayString.today + " 18:00")
    }

    // MARK: Later and missed reminders

    func testLaterTimes() throws {
        let calendar = Calendar.current
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 16, minute: 0, second: 30)))
        XCTAssertEqual(DayString.reminderValue(ReminderLater.tenMinutes.date(from: now, calendar: calendar)), "2026-10-25 16:10")
        XCTAssertEqual(DayString.reminderValue(ReminderLater.hour.date(from: now, calendar: calendar)), "2026-10-25 17:00")
        XCTAssertEqual(DayString.reminderValue(ReminderLater.tomorrow.date(from: now, calendar: calendar)), "2026-10-26 09:00")
    }

    func testMissedRemindersAreOneRowPerOpenTask() throws {
        TestLanguage.pinEnglish(for: self)
        func r(_ id: String, _ task: String, _ ms: Int64) -> ReminderEntry {
            ReminderEntry(id: id, taskID: task, title: task, body: "", path: "a.md", line: 0, fireAtMs: ms)
        }
        let grouped = MissedReminders.group([r("1", "a", 300), r("2", "b", 100), r("3", "a", 500), r("4", "c", 200)],
                                            open: ["a", "b"])
        XCTAssertEqual(grouped.map(\.id), ["2", "3"])
        XCTAssertEqual(MissedReminders.title(3), KL.tr("3 missed reminders"))
        XCTAssertEqual(MissedReminders.offKey(phone: false), "Your tablet was off when these were due.")
        XCTAssertEqual(MissedReminders.offKey(phone: true), "Your iPhone was off when these were due.")
        for language in ["nl", "ar"] {
            let bundle = try XCTUnwrap(Bundle(path: XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))))
            let text = bundle.localizedString(forKey: MissedReminders.offKey(phone: true), value: nil, table: KL.table)
            XCTAssertNotEqual(text, MissedReminders.offKey(phone: true), language)
            XCTAssertFalse(text.contains("tablet") || text.contains("اللوحي"), language)
        }
    }

    func testNotificationBodySaysWhereAndWhen() throws {
        TestLanguage.pinEnglish(for: self)
        let task = TaskEntry(id: "t", path: "School/The pendulum.md", source: .markdown, line: 19, pageID: nil,
                             text: "Repeat", done: false, due: "2026-10-25", scheduled: nil, start: nil, doneDate: nil,
                             recurrence: nil, reminder: "2026-10-25 16:00", priority: 0, tags: [], projects: [], contexts: [])
        let ring = try XCTUnwrap(DayString.reminderDate("2026-10-25 16:00"))
        XCTAssertEqual(plain(ReminderScheduler.body(task, ringing: ring, locale: us)), "The pendulum. Due today at 4:00 PM")
    }

    // MARK: Filters

    func testFiltersMatchSourcesTopFoldersTagsAndPriority() {
        let task = TaskEntry(id: "t", path: "School/Lab notes/The pendulum.md", source: .markdown, line: 3, pageID: nil,
                             text: "Repeat", done: false, due: nil, scheduled: nil, start: nil, doneDate: nil,
                             recurrence: nil, reminder: nil, priority: 3, tags: ["lab/physics"], projects: ["Arabic"], contexts: [])
        var filters = TaskFilters()
        XCTAssertTrue(filters.matches(task))
        filters.folders = ["School"]
        filters.tags = ["#lab"]
        filters.priorities = [.medium]
        filters.sources = [.markdown]
        XCTAssertTrue(filters.matches(task))
        filters.tags = ["+Arabic"]
        XCTAssertTrue(filters.matches(task))
        filters.priorities = [.high]
        XCTAssertFalse(filters.matches(task))
        XCTAssertEqual(TaskFilters.folder(task), "School")
    }

    func testOlderSavedViewsKeepTheirFilters() {
        var query = TaskQuery()
        query.folders = ["School/Lab notes"]
        query.tags = ["lab"]
        query.projects = ["Arabic"]
        query.priorities = [2]
        let view = SavedTaskView(id: "v", name: "Lab", icon: "flag", filter: query, showInSidebar: true, morningSummary: false)
        let filters = TaskFilters(view: view)
        XCTAssertEqual(filters.folders, ["School"])
        XCTAssertEqual(filters.tags, ["#lab", "+Arabic"])
        XCTAssertEqual(filters.priorities, [.high])
    }

    // MARK: Display and ink

    func testRowsShowLinksByTheirNames() {
        XCTAssertEqual(TaskText.display("Compare with [[Lab 3 springs]] and [[Notes/Damping|damping]]"),
                       "Compare with Lab 3 springs and damping")
        XCTAssertEqual(TaskText.display("Read [the guide](https://example.org)"), "Read the guide")
        XCTAssertEqual(Recurrence.display("+1w"), KL.tr("Every week"))
    }

    func testHandwrittenLineIsTheInkBesideTheBox() {
        let box = CGRect(x: 100, y: 200, width: 20, height: 20)
        let ink = [CGRect(x: 130, y: 196, width: 80, height: 28), CGRect(x: 220, y: 198, width: 60, height: 24),
                   CGRect(x: 130, y: 260, width: 300, height: 30), CGRect(x: 700, y: 200, width: 40, height: 20)]
        let line = TaskInkGeometry.line(box: box, ink: ink, page: CGSize(width: 800, height: 1000))
        XCTAssertEqual(line.minX, 92)
        XCTAssertEqual(line.maxX, 288)
        XCTAssertEqual(line.minY, 190)
        XCTAssertEqual(line.maxY, 230)
    }
}
