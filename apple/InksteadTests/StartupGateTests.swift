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
