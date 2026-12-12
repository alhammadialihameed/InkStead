// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

@MainActor
final class LumenTodayReadTests: XCTestCase {
    func testAddNamesTheSelectedCalendarFile() {
        for name in ["calendar.txt", "Team 2.txt", "المواعيد.txt"] {
            let label = DayWords.addLabel(path: "Work/" + name)
            XCTAssertTrue(label.contains(name))
            XCTAssertFalse(label.contains("Work/"))
        }
    }

    func testSlowReadDoesNotShowEmptyUntilItFinishes() async {
        let model = LumenTodayModel()
        let started = expectation(description: "Reading tasks")
        let gate = DispatchSemaphore(value: 0)
        let load = Task {
            await model.load(StubLibraryBackend(), readTasks: { _ in
                started.fulfill()
                _ = gate.wait(timeout: .now() + 5)
                return []
            })
        }
        await fulfillment(of: [started], timeout: 3)
        XCTAssertFalse(model.isLoaded)
        XCTAssertFalse(model.isEmpty)
        gate.signal()
        await load.value
        XCTAssertTrue(model.isLoaded)
        XCTAssertTrue(model.tasks.isEmpty)
    }

    func testReadErrorsAreDistinctFromEmptyAndRetryClearsThem() async {
        let model = LumenTodayModel()
        let library = StubLibraryBackend()
        await model.load(library, readTasks: { _ in throw CocoaError(.fileReadUnknown) })
        XCTAssertNotNil(model.snapshot.taskError)
        XCTAssertNil(model.snapshot.agendaError)
        XCTAssertFalse(model.isEmpty)
        model.retry()
        XCTAssertFalse(model.isLoaded)
        await model.load(library, readAgenda: { _, _ in throw CocoaError(.fileReadUnknown) })
        XCTAssertNil(model.snapshot.taskError)
        XCTAssertNotNil(model.snapshot.agendaError)
        XCTAssertFalse(model.isEmpty)
        model.retry()
        await model.load(library)
        XCTAssertNil(model.snapshot.agendaError)
        XCTAssertTrue(model.isLoaded)
    }
}
