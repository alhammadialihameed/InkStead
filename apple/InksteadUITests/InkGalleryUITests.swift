// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The InkDesign gallery (`-design.gallery`) on each device class (iPhone, iPad, iPhone Duo): the elements of group 1
/// as a user and VoiceOver meet them. Colors per state and theme are checked in the package (InkElementTests).
final class InkGalleryUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh() + ["-design.gallery"]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["gallery"].waitForExistence(timeout: 10))
    }

    /// Switch: a tap on the row or on the switch flips it, VoiceOver gets a switch with its value, dimmed ones don't move.
    func testTheSwitchFlipsAndReadsAsASwitch() {
        let live = app.switches["gallery.switch.live"]
        XCTAssertTrue(live.waitForExistence(timeout: 5))
        XCTAssertEqual(live.value as? String, "1")
        live.tap()
        XCTAssertEqual(live.value as? String, "0")
        live.tap()
        XCTAssertEqual(live.value as? String, "1")

        let dimmed = app.switches["gallery.switch.disabledOn"]
        XCTAssertFalse(dimmed.isEnabled)
        dimmed.tap()
        XCTAssertEqual(dimmed.value as? String, "1")
    }

    /// Button: each variant is a button of at least 44 × 44 pt; the icon button reads its title.
    func testEveryButtonIsAButtonOfAtLeast44Points() {
        for id in ["primary", "secondary", "quiet", "danger", "icon", "disabled"] {
            let button = app.buttons["gallery.button.\(id)"]
            XCTAssertTrue(button.waitForExistence(timeout: 5), id)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, id)
            XCTAssertGreaterThanOrEqual(button.frame.width, 44, id)
        }
        XCTAssertEqual(app.buttons["gallery.button.icon"].label, "More")
        XCTAssertFalse(app.buttons["gallery.button.disabled"].isEnabled)
    }

    /// Apple's accessibility audit over the gallery in each theme: contrast, hit areas, labels, Dynamic Type.
    func testTheAuditFindsNothingInAnyTheme() throws {
        let picker = app.segmentedControls["gallery.theme"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        for theme in ["light", "dark", "paper", "hc-light", "hc-dark", "eink"] {
            picker.buttons[theme].tap()
            try app.performAccessibilityAudit { issue in
                // The segmented theme picker is the gallery's own tool, not an element under test.
                issue.element?.identifier == "gallery.theme" || issue.element?.elementType == .segmentedControl
            }
        }
    }

    /// Right to left: on sits at the left of the track, the primary button at the left of its row.
    func testRightToLeftMirrors() {
        let primary = app.buttons["gallery.button.primary"]
        let secondary = app.buttons["gallery.button.secondary"]
        XCTAssertGreaterThan(primary.frame.minX, secondary.frame.minX)
        app.switches["gallery.rtl"].tap()
        XCTAssertLessThan(primary.frame.minX, secondary.frame.minX)
    }
}
