// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// A yes/no setting read from a launch argument: `-library.aiCard NO` arrives as the string "NO", which
/// `object(forKey:) as? Bool` missed, so the AI card showed in every UI test.
final class UserDefaultsFlagTests: XCTestCase {
    private var defaults: UserDefaults!
    private let suite = "UserDefaultsFlagTests"

    override func setUp() {
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
    }

    func testUnsetGivesTheFallback() {
        XCTAssertTrue(defaults.flag("library.aiCard", default: true))
        XCTAssertFalse(defaults.flag("library.aiCard", default: false))
    }

    func testALaunchArgumentStringIsRead() {
        defaults.set("NO", forKey: "library.aiCard")
        XCTAssertFalse(defaults.flag("library.aiCard", default: true))
        defaults.set("YES", forKey: "library.aiCard")
        XCTAssertTrue(defaults.flag("library.aiCard", default: false))
    }

    func testAStoredBoolIsRead() {
        defaults.set(false, forKey: "ui.tips")
        XCTAssertFalse(defaults.flag("ui.tips", default: true))
    }
}
