// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// ORG-08 (review of #429): Spotlight never keeps a title it should have lost, and a core error
/// never empties it.
final class SystemSearchSyncTests: XCTestCase {
    private func entry(_ path: String, _ title: String) -> SystemSearchEntry {
        SystemSearchEntry(id: "lib-1:\(path)", path: path, title: title, notebook: false, modifiedMs: 1)
    }

    func testAnIdIsKeptUntilItsRemovalSucceeds() async {
        let index = FakeIndex()
        let sync = SystemSearchSync()
        let diary = entry("Diary.md", "Diary")
        _ = await sync.apply(.success([diary]), to: index, domain: "lib-1")
        // The note was encrypted: it leaves the list, but Spotlight refuses the removal once.
        index.failRemoves = 1
        let first = await sync.apply(.success([]), to: index, domain: "lib-1")
        XCTAssertFalse(first, "a failed removal asks for a retry")
        XCTAssertEqual(Array(sync.indexed.keys), [diary.id])
        // The retry removes it.
        let second = await sync.apply(.success([]), to: index, domain: "lib-1")
        XCTAssertTrue(second)
        XCTAssertTrue(sync.indexed.isEmpty)
        XCTAssertEqual(index.removed, [[diary.id], [diary.id]])
    }

    func testACoreErrorLeavesSpotlightAsItIs() async {
        let index = FakeIndex()
        let sync = SystemSearchSync()
        let cells = entry("Cells.md", "Cells")
        _ = await sync.apply(.success([cells]), to: index, domain: "lib-1")
        let ok = await sync.apply(.failure(FakeError()), to: index, domain: "lib-1")
        XCTAssertFalse(ok)
        XCTAssertTrue(index.removed.isEmpty)
        XCTAssertEqual(Array(sync.indexed.keys), [cells.id])
    }

    func testTurnedOffRemovesEveryTitle() async {
        let index = FakeIndex()
        let sync = SystemSearchSync()
        _ = await sync.apply(.success([entry("A.md", "A"), entry("B.md", "B")]), to: index, domain: "lib-1")
        // Off: the core lists nothing (not an error).
        let ok = await sync.apply(.success([]), to: index, domain: "lib-1")
        XCTAssertTrue(ok)
        XCTAssertEqual(index.removed, [["lib-1:A.md", "lib-1:B.md"]])
        XCTAssertTrue(sync.indexed.isEmpty)
    }
}

@MainActor
final class SystemSearchSwitchTests: XCTestCase {
    func testTurningItOffEmptiesSpotlightAndOnFillsItAgain() async throws {
        let gate = StartupGate()
        let defaults = UserDefaults(suiteName: "SystemSearchSwitchTests")!
        defaults.removePersistentDomain(forName: "SystemSearchSwitchTests")
        let index = FakeIndex()
        let keeper = SpotlightKeeper(gate: gate, defaults: defaults, index: index, retryDelay: .milliseconds(10))
        let library = SwitchableSearch()
        keeper.attach(library, events: nil)
        gate.open()
        await keeper.pendingWork?.value
        XCTAssertTrue(keeper.isOn)
        XCTAssertEqual(index.removedDomains, [["lib-1"]])
        XCTAssertEqual(index.added, [["lib-1:A.md", "lib-1:B.md"]])

        try keeper.setOn(false)
        await keeper.pendingWork?.value
        XCTAssertFalse(keeper.isOn)
        XCTAssertEqual(index.removed, [["lib-1:A.md", "lib-1:B.md"]])

        try keeper.setOn(true)
        await keeper.pendingWork?.value
        XCTAssertEqual(index.added.last, ["lib-1:A.md", "lib-1:B.md"])
        defaults.removePersistentDomain(forName: "SystemSearchSwitchTests")
    }
}

/// A library whose titles follow its own "Titles in system search" switch, as the core's do.
private final class SwitchableSearch: SystemSearchBackend, @unchecked Sendable {
    var systemSearchOn = true
    var systemSearchLibraryID: String { "lib-1" }
    func setSystemSearchOn(_ on: Bool) throws { systemSearchOn = on }
    func systemSearchItems() throws -> [SystemSearchEntry] {
        guard systemSearchOn else { return [] }
        return ["A", "B"].map { SystemSearchEntry(id: "lib-1:\($0).md", path: "\($0).md", title: $0, notebook: false, modifiedMs: 1) }
    }
    func systemSearchItem(_ path: String) -> SystemSearchEntry? { nil }
    func systemSearchPath(_ id: String) -> String? { nil }
}

private struct FakeError: Error {}

private final class FakeIndex: SpotlightIndexing, @unchecked Sendable {
    var failRemoves = 0
    var removed: [[String]] = []
    var added: [[String]] = []

    var removedDomains: [[String]] = []

    func removeDomains(_ domains: [String]) async throws {
        removedDomains.append(domains)
    }

    func remove(_ ids: [String]) async throws {
        removed.append(ids)
        if failRemoves > 0 {
            failRemoves -= 1
            throw FakeError()
        }
    }

    func add(_ entries: [SystemSearchEntry], domain: String) async throws {
        added.append(entries.map(\.id))
    }
}
