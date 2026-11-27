// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// System, On or Off (flow 8): the app's On and Off win over the system's Reduce Motion and Reduce Transparency, which
/// apply while the app's choice is System.
final class InkAccessibilityChoiceTests: XCTestCase {
    func testSystemFollowsTheSystem() {
        XCTAssertTrue(InkAccessibilityChoice.resolve(system: true, on: false, off: false))
        XCTAssertFalse(InkAccessibilityChoice.resolve(system: false, on: false, off: false))
    }

    func testOnWinsOverTheSystem() {
        XCTAssertTrue(InkAccessibilityChoice.resolve(system: false, on: true, off: false))
    }

    func testOffWinsOverTheSystem() {
        XCTAssertFalse(InkAccessibilityChoice.resolve(system: true, on: false, off: true))
    }

    func testElementMotionReadsTheAppsOff() {
        var environment = EnvironmentValues()
        environment.inkReduceMotionOff = true
        XCTAssertFalse(InkElementMotion(environment).reduced, "Off moves even if the system reduces motion")
        environment.inkReduceMotionOff = false
        environment.inkReduceMotion = true
        XCTAssertTrue(InkElementMotion(environment).reduced)
    }
}
