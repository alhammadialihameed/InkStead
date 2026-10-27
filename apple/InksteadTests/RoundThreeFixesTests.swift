// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Round 3 fixes: the PDF reading position (C1), Recent by activity (C2),
/// one word per sync state (C3) and a quiet first connection (C4).
final class RoundThreeFixesTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        suiteName = "inkstead-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
    }

    private func entry(_ path: String, modified: Int64 = 0) -> LibraryEntry {
        LibraryEntry(path: path, name: LibraryPath.stem(path), kind: .file, parent: LibraryPath.parent(path),
                     modifiedMs: modified, createdMs: 0, size: 0, childCount: 0, notebookID: nil)
    }

    // MARK: C1

    func testMostVisiblePageIsTheOneTakingMostOfTheView() {
        let view = CGRect(x: 0, y: 0, width: 800, height: 1000)
        // Page 0 shows 600 pt, page 1 the 400 pt under it.
        let frames = [(0, CGRect(x: 50, y: -500, width: 700, height: 1100)), (1, CGRect(x: 50, y: 608, width: 700, height: 1100))]
        XCTAssertEqual(PDFVisiblePage.mostVisible(frames, in: view), 0)
        // Scrolled on: page 1 takes most of the view.
        let later = [(0, CGRect(x: 50, y: -800, width: 700, height: 1100)), (1, CGRect(x: 50, y: 308, width: 700, height: 1100))]
        XCTAssertEqual(PDFVisiblePage.mostVisible(later, in: view), 1)
        // Order of the frames does not matter; nothing visible is nil.
        XCTAssertEqual(PDFVisiblePage.mostVisible(later.reversed(), in: view), 1)
        XCTAssertNil(PDFVisiblePage.mostVisible([(3, CGRect(x: 0, y: 2000, width: 10, height: 10))], in: view))
        XCTAssertNil(PDFVisiblePage.mostVisible([], in: view))
    }

    // MARK: C2

    func testRecentAnnouncesNewTimesSoTheStripIsRedrawn() {
        let touched = expectation(forNotification: RecentActivity.changedNotification, object: nil)
        RecentActivity.touch("A.pdf", defaults: defaults)
        wait(for: [touched], timeout: 1)
        let moved = expectation(forNotification: RecentActivity.changedNotification, object: nil)
        RecentActivity.move(from: "A.pdf", to: "B.pdf", defaults: defaults)
        wait(for: [moved], timeout: 1)
    }

    func testRecentLabelFollowsTheClock() {
        let opened = Date(timeIntervalSince1970: 1_000_000)
        let nl = Locale(identifier: "nl")
        let first = RecentTile.relative(opened, to: opened.addingTimeInterval(5), locale: nl)
        let later = RecentTile.relative(opened, to: opened.addingTimeInterval(180), locale: nl)
        XCTAssertNotEqual(first, later)
        XCTAssertTrue(later.contains("3"), later)
    }

    func testRecentFollowsOpenAndEditTimesNotFileDates() {
        let a = entry("A.pdf", modified: 9_000_000_000_000)
        let b = entry("B.md", modified: 1_000)
        let c = entry("C.epub", modified: 5_000)
        let now = Date()
        RecentActivity.touch("A.pdf", at: now.addingTimeInterval(-3600), defaults: defaults)
        RecentActivity.touch("B.md", at: now.addingTimeInterval(-60), defaults: defaults)
        // The core's order (by its own open time) is A, C, B; C has no time here.
        XCTAssertEqual(RecentActivity.ordered([a, c, b], defaults: defaults).map(\.path), ["B.md", "A.pdf", "C.epub"])
        XCTAssertEqual(RecentActivity.date(for: b, defaults: defaults).timeIntervalSince1970,
                       now.addingTimeInterval(-60).timeIntervalSince1970, accuracy: 0.001)
        // Without a time the file date stays the fallback.
        XCTAssertEqual(RecentActivity.date(for: c, defaults: defaults), c.modified)

        // An edit moves A to the front.
        RecentActivity.edited("A.pdf", at: now, defaults: defaults)
        XCTAssertEqual(RecentActivity.ordered([a, c, b], defaults: defaults).map(\.path), ["A.pdf", "B.md", "C.epub"])
    }

    func testEditsAreWrittenAtMostEveryFewSeconds() {
        let start = Date()
        RecentActivity.edited("N.md", at: start, defaults: defaults)
        RecentActivity.edited("N.md", at: start.addingTimeInterval(1), defaults: defaults)
        XCTAssertEqual(RecentActivity.lastActive("N.md", defaults: defaults)!.timeIntervalSince1970,
                       start.timeIntervalSince1970, accuracy: 0.001)
        RecentActivity.edited("N.md", at: start.addingTimeInterval(RecentActivity.editInterval + 1), defaults: defaults)
        XCTAssertEqual(RecentActivity.lastActive("N.md", defaults: defaults)!.timeIntervalSince1970,
                       start.addingTimeInterval(RecentActivity.editInterval + 1).timeIntervalSince1970, accuracy: 0.001)
    }

    func testTimesFollowRenamesAndMovedFolders() {
        let at = Date(timeIntervalSince1970: 1_700_000_000)
        RecentActivity.touch("Old/N.md", at: at, defaults: defaults)
        RecentActivity.touch("Older.md", at: at, defaults: defaults)
        RecentActivity.move(from: "Old", to: "New", defaults: defaults)
        XCTAssertNil(RecentActivity.lastActive("Old/N.md", defaults: defaults))
        XCTAssertEqual(RecentActivity.lastActive("New/N.md", defaults: defaults), at)
        // "Older.md" only starts like the folder.
        XCTAssertEqual(RecentActivity.lastActive("Older.md", defaults: defaults), at)
    }

    func testOnlyTheNewestTimesAreKept() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        for i in 0..<(RecentActivity.limit + 5) {
            RecentActivity.touch("N\(i).md", at: start.addingTimeInterval(Double(i)), defaults: defaults)
        }
        XCTAssertNil(RecentActivity.lastActive("N0.md", defaults: defaults))
        XCTAssertNotNil(RecentActivity.lastActive("N\(RecentActivity.limit + 4).md", defaults: defaults))
    }

    // MARK: C3

    func testOneWordPerSyncStateInEveryLanguage() throws {
        let expected: [String: [String: String]] = [
            "Up to date": ["en": "Up to date", "nl": "Bijgewerkt", "ar": "محدَّث"],
            "Syncing": ["en": "Syncing", "nl": "Synchroniseren", "ar": "جارٍ المزامنة"],
            "Connecting…": ["en": "Connecting…", "nl": "Verbinden…", "ar": "جارٍ الاتصال…"],
            "Offline": ["en": "Offline", "nl": "Offline", "ar": "غير متصل"],
            "Needs attention": ["en": "Needs attention", "nl": "Aandacht nodig", "ar": "يحتاج إلى انتباه"],
            "Last sync": ["en": "Last sync", "nl": "Laatst gesynchroniseerd", "ar": "آخر مزامنة"],
        ]
        for (key, values) in expected {
            for (language, value) in values {
                let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), language)
                let bundle = try XCTUnwrap(Bundle(path: path))
                XCTAssertEqual(bundle.localizedString(forKey: key, value: "<missing>", table: nil), value, "\(key) in \(language)")
            }
        }
        // The card, the popover and Sync settings all read the state's title.
        XCTAssertEqual(SyncHealth.upToDate.title, L10n.tr("Up to date"))
        XCTAssertEqual(SyncHealth.connecting.title, L10n.tr("Connecting…"))
    }

    // MARK: C4

    func testOfflineReadsConnectingDuringTheFirstConnection() {
        var info = SyncInfo(phase: .offline, server: "http://sync.example", pending: 0, lastSyncedMs: 0,
                            deviceCount: 2, message: "Can't reach the sync server (refused).")
        XCTAssertEqual(info.duringFirstConnect(true).health, .connecting)
        XCTAssertNil(info.duringFirstConnect(true).message)
        XCTAssertEqual(info.duringFirstConnect(false).health, .offline(0))
        info.pending = 3
        XCTAssertEqual(info.duringFirstConnect(true).health, .sending(3))
        for phase in [SyncPhase.online, .error, .off, .connecting] {
            info.phase = phase
            XCTAssertEqual(info.duringFirstConnect(true), info, "\(phase)")
        }
    }
}
