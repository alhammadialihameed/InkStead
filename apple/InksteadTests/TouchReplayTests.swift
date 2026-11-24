// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Every recorded touch, played through the page's touch models, means on
/// the iPad and the iPhone what it means in the core (see `TouchReplay`).
final class TouchReplayTests: XCTestCase {
    /// The stub that builds without the core use follows the same rules.
    func testTheStubGivesWhatTheCoreGives() {
        let files = TouchReplay.files()
        XCTAssertGreaterThanOrEqual(files.count, 10, "no replays found")
        let failures = files.flatMap { TouchReplay.differences($0, through: StubPageTouchModel()) }
        XCTAssertEqual(failures, [], failures.joined(separator: "\n"))
    }

    #if canImport(InksteadCore)
    /// The model the app uses: the adapter on the core's touch model.
    func testTheAppsAdapterGivesWhatTheCoreGives() {
        let files = TouchReplay.files()
        XCTAssertGreaterThanOrEqual(files.count, 10, "no replays found")
        let failures = files.flatMap { TouchReplay.differences($0, through: CorePageTouchModel()) }
        XCTAssertEqual(failures, [], failures.joined(separator: "\n"))
    }
    #endif
}
