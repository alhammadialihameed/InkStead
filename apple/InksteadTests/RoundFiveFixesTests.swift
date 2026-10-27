// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Round 5 fixes: sync keeps running after the library is closed and
/// reopened (item 1), tiles and rows show the same time as Recent (item 4),
/// and Today lists what was opened or edited today (item 5).
@MainActor
final class RoundFiveFixesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName = ""

    override func setUp() async throws {
        suiteName = "inkstead-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() async throws {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func entry(_ path: String, kind: EntryKind = .note, modified: Date) -> LibraryEntry {
        LibraryEntry(path: path, name: LibraryPath.stem(path), kind: kind, parent: LibraryPath.parent(path),
                     modifiedMs: Int64(modified.timeIntervalSince1970 * 1000), createdMs: 0, size: 0, childCount: 0, notebookID: nil)
    }

    private func waitUntil(_ condition: () -> Bool, timeout: TimeInterval = 3) async {
        let end = Date().addingTimeInterval(timeout)
        while !condition(), Date() < end {
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    // MARK: Item 1

    /// The store owns the subscription to the core's events; closing and
    /// reopening the library (as a join does) subscribes again, so status
    /// changes keep arriving.
    func testStatusEventsStillArriveAfterTheLibraryIsReopened() async throws {
        let backend = StubLibraryBackend()
        _ = try backend.enableSync(serverURL: "https://sync.example.org", deviceName: "Test iPhone", platform: "ios")
        let store = LibraryStore(backend: backend)
        store.startSync()
        await waitUntil { store.syncInfo.isEnabled }
        XCTAssertTrue(store.syncInfo.isEnabled)

        store.closeLibrary()
        XCTAssertEqual(store.syncInfo, .off)
        store.adopt(backend)
        await waitUntil { store.syncInfo.isEnabled }
        XCTAssertTrue(store.syncInfo.isEnabled)

        try backend.disableSync()
        backend.events.post(LibraryEvent(kind: .status, path: nil))
        await waitUntil { !store.syncInfo.isEnabled }
        XCTAssertFalse(store.syncInfo.isEnabled, "a status event after reopening did not reach the store")
        store.stopSync()
    }

    // MARK: Item 4

    func testTileAndRowLabelUseTheRecentTime() {
        // Whole seconds: with a fraction, now - (now - 60) can come out as 59.999 s
        // and the label reads "59 seconds ago".
        let now = Date(timeIntervalSince1970: Date().timeIntervalSince1970.rounded(.down))
        let notebook = entry("First notebook.ink", kind: .notebook, modified: now.addingTimeInterval(-52 * 60))
        RecentActivity.touch(notebook.path, at: now.addingTimeInterval(-60), defaults: defaults)
        let nl = Locale(identifier: "nl")
        let label = ActivityText.label(for: notebook, now: now, locale: nl, defaults: defaults)
        XCTAssertEqual(label, RecentTile.relative(now.addingTimeInterval(-60), to: now, locale: nl))
        XCTAssertTrue(label.contains("1"), label)
        XCTAssertFalse(label.contains("52"), label)

        // Never opened here: the file's date.
        let other = entry("Other.md", modified: now.addingTimeInterval(-52 * 60))
        XCTAssertTrue(ActivityText.label(for: other, now: now, locale: nl, defaults: defaults).contains("52"))
    }

    // MARK: Item 5

    func testTodayListsWhatWasOpenedOrEditedToday() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
        // 10:45 local time.
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 27, hour: 10, minute: 45))!
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
        let earlyToday = calendar.date(from: DateComponents(year: 2026, month: 10, day: 27, hour: 0, minute: 30))!

        let openedHere = entry("Opened.md", modified: yesterday)
        let editedElsewhere = entry("Synced.md", modified: earlyToday)
        let old = entry("Old.md", modified: yesterday)
        let folder = entry("Folder", kind: .folder, modified: now)
        RecentActivity.touch(openedHere.path, at: now.addingTimeInterval(-120), defaults: defaults)

        // The recents and the walk can both return an item: listed once.
        let items = TodayItems.select([openedHere, old, editedElsewhere, folder, openedHere],
                                      now: now, calendar: calendar, defaults: defaults)
        XCTAssertEqual(items.map(\.path), ["Opened.md", "Synced.md"])
    }

    func testTodayUsesTheLocalDayNotUTC() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Brussels")!
        // 00:30 in Brussels is still the day before in UTC.
        let now = calendar.date(from: DateComponents(year: 2026, month: 10, day: 27, hour: 0, minute: 50))!
        let justAfterMidnight = calendar.date(from: DateComponents(year: 2026, month: 10, day: 27, hour: 0, minute: 10))!
        let beforeMidnight = calendar.date(from: DateComponents(year: 2026, month: 10, day: 26, hour: 23, minute: 50))!
        let items = TodayItems.select([entry("A.md", modified: justAfterMidnight), entry("B.md", modified: beforeMidnight)],
                                      now: now, calendar: calendar, defaults: defaults)
        XCTAssertEqual(items.map(\.path), ["A.md"])
    }

    func testTodayWalksIntoFolders() throws {
        let backend = StubLibraryBackend()
        let folder = try backend.createFolder(in: "", name: "Course")
        let note = try backend.createNote(in: folder.path, title: "Today's lecture")
        let paths = TodayItems.candidates(backend).map(\.path)
        XCTAssertTrue(paths.contains(note.path), "\(paths)")
        XCTAssertTrue(TodayItems.select(TodayItems.candidates(backend), defaults: defaults).contains { $0.path == note.path })
    }
}
