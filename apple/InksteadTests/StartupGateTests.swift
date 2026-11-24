// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// #258: work that can wait starts after the first frame, not at launch.
@MainActor
final class StartupGateTests: XCTestCase {
    func testWorkWaitsUntilTheGateOpens() {
        let gate = StartupGate()
        var ran: [String] = []
        gate.later("first") { ran.append("first") }
        gate.later("second") { ran.append("second") }
        XCTAssertTrue(ran.isEmpty)
        XCTAssertEqual(gate.waitingNames, ["first", "second"])

        gate.open()
        XCTAssertEqual(ran, ["first", "second"])
        XCTAssertTrue(gate.waitingNames.isEmpty)
        // After launch, work runs at once; opening again runs nothing twice.
        gate.later("third") { ran.append("third") }
        gate.open()
        XCTAssertEqual(ran, ["first", "second", "third"])
    }

    func testNothingRunsWhileADocumentOpens() {
        let gate = StartupGate()
        var ran: [String] = []
        gate.later("launch: spotlight titles") { ran.append("titles") }
        gate.hold("open notebook")
        gate.open()
        XCTAssertTrue(ran.isEmpty, "the notebook is still opening")
        // Work queued after launch waits too while a notebook opens.
        gate.later("launch: ai models") { ran.append("models") }
        XCTAssertTrue(ran.isEmpty)
        gate.release("open notebook")
        XCTAssertEqual(ran, ["titles", "models"])
    }

    func testEveryOpeningDocumentHolds() {
        let gate = StartupGate()
        var ran: [String] = []
        gate.open()
        gate.hold("open notebook")
        gate.hold("open notebook")
        gate.later("work") { ran.append("work") }
        gate.release("open notebook")
        XCTAssertTrue(ran.isEmpty, "a second notebook is still opening")
        gate.release("open notebook")
        XCTAssertEqual(ran, ["work"])
        gate.release("open notebook")
        gate.later("more") { ran.append("more") }
        XCTAssertEqual(ran, ["work", "more"])
    }

    func testSpotlightReadsNothingAtLaunch() {
        let gate = StartupGate()
        let defaults = UserDefaults(suiteName: "StartupGateTests")!
        defaults.removePersistentDomain(forName: "StartupGateTests")
        let keeper = SpotlightKeeper(gate: gate, defaults: defaults)
        let library = CountingSearch()
        keeper.attach(library, events: nil)
        keeper.changed()
        XCTAssertEqual(library.listed, 0)
        XCTAssertFalse(keeper.ready)
        XCTAssertEqual(gate.waitingNames, ["launch: spotlight titles"])
        defaults.removePersistentDomain(forName: "StartupGateTests")
    }
}

private final class CountingSearch: SystemSearchBackend {
    var listed = 0
    var systemSearchLibraryID: String { "lib-test" }
    func systemSearchItems() throws -> [SystemSearchEntry] {
        listed += 1
        return []
    }
    func systemSearchItem(_ path: String) -> SystemSearchEntry? { nil }
    func systemSearchPath(_ id: String) -> String? { nil }
    var systemSearchOn: Bool { true }
    func setSystemSearchOn(_ on: Bool) throws {}
}
