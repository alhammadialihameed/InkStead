// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The Lumen Today (`LumenFlags.today`): which tasks it lists, how a tick strikes, settles and is undone, its strings,
/// and that it builds with the flag on while the old Today stays as it was with the flag off.
@MainActor
final class LumenTodayTests: XCTestCase {
    private var windows: [UIWindow] = []

    override func tearDown() {
        windows.forEach { $0.isHidden = true }
        windows = []
        super.tearDown()
    }

    private func task(_ id: String, due: String?, scheduled: String? = nil, done: Bool = false) -> TaskEntry {
        TaskEntry(id: id, path: "School/Lab.md", source: .markdown, line: 1, pageID: nil, text: "Task \(id)", done: done,
                  due: due, scheduled: scheduled, start: nil, doneDate: nil, recurrence: nil, reminder: nil, priority: 0,
                  tags: [], projects: [], contexts: [])
    }

    // MARK: Data: the old Today's rule

    func testWorkloadOpensStudyWithoutStartingAReview() {
        let store = LibraryStore()
        LumenTodayView.openStudy(in: store)
        XCTAssertEqual(store.sectionRequest, .study)
    }

    func testAgendaMovesTheTimeIntoTheRailOnlyOnce() {
        let event = AgendaEntry(date: "2026-12-11", start: "09:00", end: "10:00",
                                title: "09:00-10:00 Lecture", source: "calendar", path: "calendar.txt", line: 1)
        XCTAssertEqual(LumenTodayAgenda.eventTitle(event), "Lecture")
    }

    func testTodayListsTasksDueTodayOrEarlier() {
        let today = "2026-12-11"
        XCTAssertTrue(LumenTodayModel.isDue(task("a", due: today), today: today))
        XCTAssertTrue(LumenTodayModel.isDue(task("b", due: "2026-12-01"), today: today), "overdue tasks stay")
        XCTAssertTrue(LumenTodayModel.isDue(task("c", due: nil, scheduled: today), today: today))
        XCTAssertFalse(LumenTodayModel.isDue(task("d", due: "2026-12-12"), today: today))
        XCTAssertFalse(LumenTodayModel.isDue(task("e", due: nil), today: today), "a task without a date is not today's")
    }

    func testWeekCrossesTheYearBoundary() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 2
        let date = try XCTUnwrap(DayString.date("2027-01-01", calendar: calendar))
        let days = LumenTodayModel.week(containing: date, calendar: calendar).map { DayString.make($0, calendar: calendar) }
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days.first, "2026-12-28")
        XCTAssertEqual(days.last, "2027-01-03")
    }

    func testOverdueTasksDoNotFollowTheSelection() {
        let task = task("a", due: "2026-12-01")
        XCTAssertTrue(LumenTodayModel.matches(task, day: "2026-12-11", today: "2026-12-11"))
        XCTAssertFalse(LumenTodayModel.matches(task, day: "2026-12-12", today: "2026-12-11"))
        XCTAssertTrue(LumenTodayModel.matches(task, day: "2026-12-01", today: "2026-12-11"))
    }

    func testMarkerFollowsStartedEventsAndPrecedesUntimedTasks() {
        let entries = ["09:00", "12:00", nil].map {
            AgendaEntry(date: "2026-12-11", start: $0, end: nil, title: "Test", source: "calendar", path: "calendar.txt", line: 1)
        }
        XCTAssertEqual(LumenTodayModel.marker(in: entries, time: "08:59"), 0)
        XCTAssertEqual(LumenTodayModel.marker(in: entries, time: "09:00"), 1)
        XCTAssertEqual(LumenTodayModel.marker(in: entries, time: "23:59"), 2)
        XCTAssertEqual(LumenTodayModel.marker(in: [], time: "12:00"), 0)
    }

    func testHandoffOnlyShowsAPageThatStillExists() async throws {
        let library = StubLibraryBackend()
        let entry = try library.createNotebook(in: "", title: "Physics")
        let book = try library.openNotebook(id: XCTUnwrap(entry.notebookID))
        let page = try book.addPage(at: 0, template: "blank")
        var handoff = HandoffInfo(path: entry.path, pageID: page.id, deviceName: "Tablet", atMs: Date.now.epochMs)
        let model = LumenTodayModel()
        await model.load(library, handoff: handoff)
        XCTAssertEqual(model.snapshot.remote?.path, entry.path)
        XCTAssertEqual(model.snapshot.page, 1)
        handoff.pageID = "missing"
        await model.load(library, handoff: handoff)
        XCTAssertNil(model.snapshot.page)
        await model.load(library)
        XCTAssertNil(model.snapshot.remote)
    }

    #if canImport(InksteadCore)
    func testBrowsingReadsTheSelectedNoteAndCalendarWithoutCreatingNotes() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let knowledge = try XCTUnwrap(library.knowledge)
        let model = LumenTodayModel()
        let day = "2026-12-01"
        model.selected = try XCTUnwrap(DayString.date(day))
        let entry = try knowledge.dailyNote(date: day)
        let note = try library.openNote(entry.path)
        try note.setText("Read chapter three")
        try note.save()
        try knowledge.calendarAdd(KnowledgeSettings.shared.calendarPath, date: day, text: "10:00 Seminar")
        await model.load(library)
        XCTAssertTrue(model.snapshot.preview?.contains("chapter three") == true)
        XCTAssertNotNil(model.snapshot.modified)
        XCTAssertEqual(model.agenda.map(\.start), ["10:00"])
        model.selected = try XCTUnwrap(DayString.date("2026-12-02"))
        XCTAssertNil(model.snapshot.preview)
        await model.load(library)
        XCTAssertTrue(model.agenda.isEmpty)
        XCTAssertEqual(try knowledge.dailyNoteDates(month: "2026-12"), [day])
    }
    #endif

    // MARK: Tick, strike, undo

    func testATickStrikesFirstAndUndoBeforeTheWriteOnlyTakesTheStrikeBack() {
        let model = LumenTodayModel()
        let a = task("a", due: "2026-12-11")
        model.strike(a)
        XCTAssertTrue(model.struck.contains("a"))
        XCTAssertFalse(model.undoNeedsWrite(a), "not written yet: Undo only takes the strike back")
        model.unstrike(a)
        XCTAssertFalse(model.struck.contains("a"))
    }

    func testUndoAfterTheWriteOpensTheTaskAgain() {
        let model = LumenTodayModel()
        let a = task("a", due: "2026-12-11")
        model.strike(a)
        model.markWritten(a)
        XCTAssertTrue(model.undoNeedsWrite(a))
        model.unstrike(a)
        XCTAssertFalse(model.written.contains("a"))
    }

    func testTheSettleLeavesTimeToSeeTheStrike() {
        XCTAssertGreaterThanOrEqual(LumenTodayModel.settle, .milliseconds(600))
        XCTAssertLessThanOrEqual(LumenTodayModel.settle, .milliseconds(1500))
    }

    func testAnEmptyModelIsNotEmptyUntilLoaded() {
        let model = LumenTodayModel()
        XCTAssertFalse(model.isEmpty, "no empty state flashes before the first load")
        XCTAssertNil(model.hero)
        XCTAssertEqual(model.openCount, 0)
    }

    // MARK: Demo tasks (Debug, `-demo.today`)

    func testTheDemoTasksAreDueToday() {
        let text = LumenTodayDemo.text(today: "2026-12-11")
        XCTAssertEqual(text.components(separatedBy: "- [ ] ").count - 1, 2, "two open tasks")
        XCTAssertEqual(text.components(separatedBy: "📅 2026-12-11").count - 1, 3)
        XCTAssertEqual(LumenTodayDemo.argument, "-demo.today")
        XCTAssertFalse(TestSwitches.has(LumenTodayDemo.argument), "the unit tests start without it")
    }

    // MARK: Date and strings

    func testTheOverlineIsTheDate() {
        var parts = DateComponents()
        parts.year = 2026; parts.month = 12; parts.day = 11; parts.hour = 12
        let date = Calendar(identifier: .gregorian).date(from: parts)!
        let line = LumenTodayView.overline(date, locale: Locale(identifier: "en_GB"))
        XCTAssertEqual(line, "Friday 11 December", "no comma between the weekday and the date (board)")
        XCTAssertFalse(LumenTodayView.overline(date, locale: Locale(identifier: "nl_NL")).contains(","))
    }

    func testTheTodayStringsAreTranslated() throws {
        let keys = ["Today", "Continue where you left off", "Continue", "Today's note", "Open today's note", "Write",
                    "Type", "Photo", "Agenda", "Tasks for today", "Nothing due today.", "Task done", "Undo",
                    "Opened or edited today", "Nothing for today yet",
                    "Notes, notebooks and files you open or edit today show up here.",
                    "Write or type the first lines of today.", "Ticks the task off"]
        for language in ["nl", "ar"] {
            let bundle = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)))
            for key in keys where key != "Agenda" {
                XCTAssertNotEqual(bundle.localizedString(forKey: key, value: nil, table: LumenTodayStrings.table), key,
                                  "\(language): \(key)")
            }
        }
    }

    // MARK: Flag on builds, flag off unchanged

    func testTheTodayFlagIsOffByDefault() {
        let flags = LumenFlags(defaults: UserDefaults(suiteName: "LumenTodayTests")!, savedValues: [:], allOn: false, launched: [])
        XCTAssertFalse(flags.today, "the old Today shows until the flag is turned on")
    }

    func testTheLumenTodayBuilds() throws {
        let store = LibraryStore()
        for sizeClass in [UserInterfaceSizeClass.compact, .regular] {
            let window = try host(NavigationStack { LumenTodayView() }
                .environment(store)
                .environment(\.horizontalSizeClass, sizeClass))
            XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
        }
    }

    func testTheOldTodayStillBuilds() throws {
        let window = try host(NavigationStack { ClassicTodayView() }.environment(LibraryStore()))
        XCTAssertGreaterThan(window.rootViewController?.view.subviews.count ?? 0, 0)
    }

    func testATaskRowBuildsStruckAndOpen() throws {
        for struck in [false, true] {
            let row = UIHostingController(rootView: LumenTodayTaskRow(task: task("a", due: "2026-12-11"), isStruck: struck,
                                                                      onTick: {}, onOpen: {}).inkThemed())
            let size = row.sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
            XCTAssertGreaterThanOrEqual(size.height, Tokens.Size.hitTarget, "the check keeps its full target")
        }
    }

    private func host(_ view: some View) throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowApplication })
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view.inkThemed())
        window.makeKeyAndVisible()
        windows.append(window)
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        return window
    }
}
