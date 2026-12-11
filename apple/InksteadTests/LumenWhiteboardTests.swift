// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The whiteboard's Lumen chrome (A16): its flag, off by default and its own, and the zoom the pill shows.
final class LumenWhiteboardTests: XCTestCase {
    func testTheWhiteboardHasItsOwnFlagOffByDefault() {
        XCTAssertEqual(LumenArea.whiteboard.key, "lumen.whiteboard")
        let flags = LumenFlags(defaults: UserDefaults(suiteName: "LumenWhiteboardTests")!, savedValues: [:], allOn: false, launched: [])
        XCTAssertFalse(flags.whiteboard)
        XCTAssertTrue(LumenFlags(defaults: UserDefaults(suiteName: "LumenWhiteboardTests")!, savedValues: [:], allOn: true, launched: []).whiteboard,
                      "-lumen.all turns the whiteboard on too")
        XCTAssertEqual(LumenFlags.argument(for: .whiteboard), "-lumen.whiteboard")
    }

    func testTheZoomIsTheAreaOverThePageInView() {
        XCTAssertEqual(LumenWhiteboardZoom.percent(areaWidth: 800, viewport: CGRect(x: 0, y: 0, width: 800, height: 600)), 100)
        XCTAssertEqual(LumenWhiteboardZoom.percent(areaWidth: 800, viewport: CGRect(x: -200, y: 0, width: 1600, height: 1200)), 50)
        XCTAssertEqual(LumenWhiteboardZoom.percent(areaWidth: 820, viewport: CGRect(x: 0, y: 0, width: 410, height: 300)), 200)
        XCTAssertNil(LumenWhiteboardZoom.percent(areaWidth: 800, viewport: .zero), "no zoom before the board is laid out")
        XCTAssertNil(LumenWhiteboardZoom.percent(areaWidth: 0, viewport: CGRect(x: 0, y: 0, width: 10, height: 10)))
    }
}
