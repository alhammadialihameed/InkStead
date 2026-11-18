// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import XCTest

final class InkDesignTests: XCTestCase {
    func testFollowsTheElementPages() {
        XCTAssertEqual(InkDesign.elementsDirectory, "design/elements")
    }
}
