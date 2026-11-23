// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// ORG-20: what Visual Intelligence saw becomes search words.
final class VisualSearchTests: XCTestCase {
    func testLabelsThenTheLongestLines() {
        let q = VisualSearchTerms.queries(
            labels: ["Microscope", "microscope", "Cell"],
            text: ["12", "The cell nucleus holds the genetic material of the cell", "Mitosis", "ok"])
        XCTAssertEqual(q, ["Microscope", "Cell", "The cell nucleus holds the genetic", "Mitosis"])
        XCTAssertEqual(VisualSearchTerms.queries(labels: [], text: [], limit: 6), [])
        XCTAssertEqual(VisualSearchTerms.queries(labels: ["a b", "abc", "abd", "abe"], text: [], limit: 2), ["a b", "abc"])
    }
}
