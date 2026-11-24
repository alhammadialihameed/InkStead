// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The background queue that reads handwriting for search (flow 5): the
/// order it reads notebooks in, when it waits, and the notebooks it leaves
/// alone; and, with the core, that a page it reads becomes findable.
final class HandwritingQueueTests: XCTestCase {
    private func book(_ path: String, _ modified: Int64, closed: Bool = false) -> QueueNotebook {
        QueueNotebook(path: path, notebookID: "b-\(path)", modifiedMs: modified, isClosed: closed)
    }

    // MARK: Order

    // Politeness: the reading never competes with the person, and goes slowly on battery.

    func testTheQueueWaitsWhileTheScreenIsTouched() {
        let now = Date()
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(lastTouch: now.addingTimeInterval(-0.5), now: now)), .touching)
        XCTAssertNil(HandwritingQueueRules.pause(QueueConditions(lastTouch: now.addingTimeInterval(-HandwritingQueueRules.touchPause), now: now)))
    }

    func testABigBacklogOnBatteryWaitsForTheChargerOrAQuietMoment() {
        let now = Date()
        let big = HandwritingQueueRules.bigBacklog + 1
        let active = now.addingTimeInterval(-10)
        XCTAssertEqual(
            HandwritingQueueRules.pause(QueueConditions(lastTouch: active, charging: false, backlog: big, now: now)),
            .waitsForCharger)
        XCTAssertNil(HandwritingQueueRules.pause(QueueConditions(lastTouch: active, charging: true, backlog: big, now: now)))
        XCTAssertNil(HandwritingQueueRules.pause(QueueConditions(
            lastTouch: now.addingTimeInterval(-HandwritingQueueRules.idle), charging: false, backlog: big, now: now)))
        XCTAssertNil(HandwritingQueueRules.pause(QueueConditions(
            lastTouch: active, charging: false, backlog: HandwritingQueueRules.bigBacklog, now: now)))
    }

    func testAfterEachPageTheQueueRestsLongerOnBattery() {
        XCTAssertEqual(HandwritingQueueRules.rest(after: 0.8, charging: true), 0.8, accuracy: 1e-9)
        XCTAssertEqual(HandwritingQueueRules.rest(after: 0.8, charging: false), 2.4, accuracy: 1e-9)
        XCTAssertEqual(HandwritingQueueRules.rest(after: 0.005, charging: true), HandwritingQueueRules.minRest)
        XCTAssertEqual(HandwritingQueueRules.rest(after: 60, charging: false), HandwritingQueueRules.maxRest)
    }

    func testOpenNotebooksComeFirstThenTheMostRecentlyEdited() {
        let all = [book("Old.ink", 10), book("New.ink", 30), book("Open.ink", 5), book("Middle.ink", 20)]
        XCTAssertEqual(HandwritingQueueRules.order(all, open: ["Open.ink"]).map(\.path),
                       ["Open.ink", "New.ink", "Middle.ink", "Old.ink"])
        // Several open: in the order given (front tab first); an open path
        // that is not a notebook of the library is ignored.
        XCTAssertEqual(HandwritingQueueRules.order(all, open: ["Gone.ink", "Old.ink", "Open.ink"]).map(\.path),
                       ["Old.ink", "Open.ink", "New.ink", "Middle.ink"])
    }

    func testLockedAndEncryptedNotebooksAreLeftOut() {
        let all = [book("Diary.ink", 50, closed: true), book("Physics.ink", 10), book("Secret.ink", 40, closed: true)]
        XCTAssertEqual(HandwritingQueueRules.order(all, open: ["Diary.ink"]).map(\.path), ["Physics.ink"])
        XCTAssertEqual(HandwritingQueueRules.closed(all).map(\.path), ["Diary.ink", "Secret.ink"])
        // An edit in a locked notebook (open after Face ID) does not queue it.
        let queue = [book("Physics.ink", 10)]
        XCTAssertEqual(HandwritingQueueRules.requeue(book("Diary.ink", 60, closed: true), in: queue), queue)
    }

    func testAnEditedNotebookGoesBackToTheFrontOnce() {
        let queue = [book("A.ink", 3), book("B.ink", 2), book("C.ink", 1)]
        XCTAssertEqual(HandwritingQueueRules.requeue(book("C.ink", 9), in: queue).map(\.path), ["C.ink", "A.ink", "B.ink"])
        // Read already (no longer queued): it comes back.
        XCTAssertEqual(HandwritingQueueRules.requeue(book("D.ink", 9), in: queue).map(\.path), ["D.ink", "A.ink", "B.ink", "C.ink"])
    }

    func testThePageOpenInAnEditorIsReadLast() {
        XCTAssertEqual(HandwritingQueueRules.pages(["p1", "p2", "p3"], shown: ["p1"]), ["p2", "p3", "p1"])
        XCTAssertEqual(HandwritingQueueRules.pages(["p1", "p2"], shown: []), ["p1", "p2"])
    }

    // MARK: Pausing

    func testItWaitsWhileThePersonWritesAndGoesOnFiveSecondsLater() {
        let now = Date()
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(lastEdit: now.addingTimeInterval(-1), now: now)), .writing)
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(lastEdit: now.addingTimeInterval(-4.9), now: now)), .writing)
        XCTAssertNil(HandwritingQueueRules.pause(QueueConditions(lastEdit: now.addingTimeInterval(-5), now: now)))
        XCTAssertNil(HandwritingQueueRules.pause(QueueConditions(now: now)))
    }

    func testItWaitsWhileRecordingInLowPowerModeWhenHotAndInTheBackground() {
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(recording: true)), .recording)
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(lowPower: true)), .lowPower)
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(thermal: .serious)), .hot)
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(thermal: .critical)), .hot)
        XCTAssertNil(HandwritingQueueRules.pause(QueueConditions(thermal: .fair)))
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(inBackground: true, recording: true, lowPower: true)), .background)
        XCTAssertEqual(HandwritingQueueRules.pause(QueueConditions(recording: true, lastEdit: Date(), lowPower: true)), .recording)
    }

    // MARK: With the core

    /// A notebook that was never opened: the walk finds it, the core lists
    /// its pages as waiting, and once read its handwriting is found.
    func testAReadPageIsFoundBySearch() throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-queue-\(UUID().uuidString)", isDirectory: true)
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-queue-index-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: cache)
        }
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        _ = try library.createFolder(in: "", name: "Geography")
        DemoContent.seedHandwriting(library)
        _ = try library.attachIndex(cacheDir: cache.path(percentEncoded: false))
        _ = try library.reindex()
        let search = try XCTUnwrap(library as? SourceSearchBackend)
        XCTAssertEqual(search.pendingPages(), 2, "both pages wait")

        let found = HandwritingQueue.notebooks(in: library, encrypted: [])
        let notes = try XCTUnwrap(found.first { $0.path.hasPrefix("Field notes") })
        XCTAssertFalse(notes.isClosed)
        XCTAssertEqual(HandwritingQueue.notebooks(in: library, encrypted: [notes.path]).first?.isClosed, true)

        let notebook = try library.openNotebook(id: notes.notebookID)
        let pending = notebook.pagesToRecognize()
        XCTAssertEqual(pending.count, 2)
        _ = try notebook.openPage(id: pending[0]).recognizePage()
        search.refreshSearchSources(notes.path)
        XCTAssertEqual(search.pendingPages(), 1, "one page left")
        // Whichever page the core lists first.
        let hits = try search.searchAll("forest", limit: 20).hits + search.searchAll("rivers", limit: 20).hits
        XCTAssertTrue(hits.contains { $0.source == .handwriting && $0.path == notes.path }, "\(hits)")
    }
}
