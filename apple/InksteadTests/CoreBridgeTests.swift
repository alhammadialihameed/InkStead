// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

final class CoreBridgeTests: XCTestCase {
    func testCoreVersionIsNotEmpty() {
        let version = CoreBridge.version()
        XCTAssertFalse(version.isEmpty)
        if CoreBridge.isLinked {
            XCTAssertNotEqual(version, CoreBridge.stubVersion, "a linked core must report its own version")
        } else {
            XCTAssertEqual(version, CoreBridge.stubVersion)
        }
    }
}
