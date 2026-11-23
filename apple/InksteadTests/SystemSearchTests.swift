// SPDX-License-Identifier: GPL-3.0-or-later

import CoreSpotlight
import XCTest
@testable import Inkstead

/// ORG-08: note titles in Spotlight, titles only, following the core's list.
final class SystemSearchTests: XCTestCase {
    private func entry(_ path: String, _ title: String, at ms: Int64 = 1) -> SystemSearchEntry {
        SystemSearchEntry(id: "lib-1:\(path)", path: path, title: title, notebook: path.hasSuffix(".ink"), modifiedMs: ms)
    }

    func testOnlyWhatChangedIsSentAgain() {
        let cells = entry("Cells.md", "Cells")
        let lab = entry("Lab.ink", "Lab")
        let first = SystemSearchPlan.make(indexed: [:], now: [cells, lab])
        XCTAssertEqual(first.index, [cells, lab])
        XCTAssertTrue(first.remove.isEmpty)

        let indexed = [cells.id: cells, lab.id: lab]
        XCTAssertEqual(SystemSearchPlan.make(indexed: indexed, now: [cells, lab]), SystemSearchPlan())
        // Renamed, edited, and gone (deleted, encrypted, locked or the setting turned off).
        let renamed = entry("Cells.md", "Cell biology", at: 2)
        let plan = SystemSearchPlan.make(indexed: indexed, now: [renamed])
        XCTAssertEqual(plan.index, [renamed])
        XCTAssertEqual(plan.remove, [lab.id])
        XCTAssertEqual(SystemSearchPlan.make(indexed: indexed, now: []).remove, [cells.id, lab.id])
    }

    func testTheEntryHoldsTheTitleOnly() {
        let set = NoteTitleEntity(entry("Biology/Cells.md", "Cells")).attributeSet
        XCTAssertEqual(set.title, "Cells")
        XCTAssertNil(set.textContent)
        XCTAssertNil(set.contentDescription)
    }

    func testIdentifiersNameAPathInTheLastLibrary() {
        let defaults = UserDefaults(suiteName: "SystemSearchTests")!
        defaults.removePersistentDomain(forName: "SystemSearchTests")
        XCTAssertNil(SpotlightKeeper.path(of: "lib-1:Cells.md", defaults: defaults))
        defaults.set("lib-1", forKey: SpotlightKeeper.lastLibraryKey)
        XCTAssertEqual(SpotlightKeeper.path(of: "lib-1:Biology/Cells.md", defaults: defaults), "Biology/Cells.md")
        XCTAssertNil(SpotlightKeeper.path(of: "lib-2:Cells.md", defaults: defaults))
        XCTAssertNil(SpotlightKeeper.path(of: "lib-1:", defaults: defaults))
        defaults.removePersistentDomain(forName: "SystemSearchTests")
    }
}
