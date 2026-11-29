// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Code block › Make a base instead (flow 3, the owner's kept rows): Dataview queries as bases.
final class DataviewBaseTests: XCTestCase {
    func testATableFromATagKeepsItsColumns() {
        XCTAssertEqual(DataviewBase.text(fromQuery: "TABLE status, date FROM #lab"), """
            filters:
              and:
                - file.hasTag("lab")
            views:
              - type: table
                name: Table
                order:
                  - file.name
                  - status
                  - date

            """)
    }

    func testAFolderWithSpacesAndAliasesAndWithoutID() {
        let text = DataviewBase.text(fromQuery: "TABLE WITHOUT ID file.name, course AS \"Course\" FROM \"School/Lab notes\" SORT date DESC")
        XCTAssertEqual(text?.contains("- file.inFolder(\"School/Lab notes\")"), true, text ?? "")
        XCTAssertEqual(text?.contains("      - course\n"), true, "the alias is dropped")
        XCTAssertEqual(text?.components(separatedBy: "file.name").count, 2, "file.name once")
    }

    func testAListHasNoColumnsAndOtherQueriesAreNoBase() {
        XCTAssertEqual(DataviewBase.text(fromQuery: "LIST FROM #book"), """
            filters:
              and:
                - file.hasTag("book")
            views:
              - type: table
                name: Table
                order:
                  - file.name

            """)
        XCTAssertNil(DataviewBase.text(fromQuery: "TASK FROM #lab"))
        XCTAssertNil(DataviewBase.text(fromQuery: "dv.table([], [])"))
        XCTAssertEqual(DataviewBase.text(fromQuery: "TABLE pages")?.hasPrefix("views:"), true, "no FROM, no filter")
    }
}
