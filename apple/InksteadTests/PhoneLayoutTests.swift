// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Phone layouts (M9): at a compact width the toolbar floats, the pen button
/// fans out the device's own tools with More tools last, and only one tab
/// shows. The same rules as Android and HarmonyOS (design/phone.md).
final class PhoneLayoutTests: XCTestCase {
    func testToolbarFloatsOnAPhone() {
        for placement in ToolbarPlacement.allCases {
            XCTAssertEqual(PhoneLayout.placement(placement, isCompact: true), .floating)
            XCTAssertEqual(PhoneLayout.placement(placement, isCompact: false), placement)
        }
    }

    func testFanKeepsTheOrderAndEndsWithMoreTools() {
        let tools = ["lasso", "ballpoint", "more", "highlighter"].map(ToolbarTool.init)
        XCTAssertEqual(PhoneLayout.fanTools(tools).map(\.id), ["lasso", "ballpoint", "highlighter", "more"])
    }

    func testFanHasAtMostSixToolsAndMoreTools() {
        let tools = ["ballpoint", "fountain", "pencil", "highlighter", "eraser", "lasso", "shapes", "text", "laser", "more"]
            .map(ToolbarTool.init)
        let fan = PhoneLayout.fanTools(tools)
        XCTAssertEqual(fan.count, PhoneLayout.maxTools + 1)
        XCTAssertEqual(fan.map(\.id), ["ballpoint", "fountain", "pencil", "highlighter", "eraser", "lasso", "more"])
    }

    func testFanWithoutMoreToolsStillHasIt() {
        XCTAssertEqual(PhoneLayout.fanTools([]).map(\.id), ["more"])
        XCTAssertEqual(PhoneLayout.fanTools([ToolbarTool(id: "pencil")]).map(\.id), ["pencil", "more"])
    }

    func testDefaultToolbarFitsTheFan() {
        let defaults = DisplaySettings.toolbarChoices.defaults.map(ToolbarTool.init)
        XCTAssertEqual(PhoneLayout.fanTools(defaults), defaults)
    }

    func testOneTabAndSmallerTilesOnAPhone() {
        XCTAssertFalse(PhoneLayout.allowsSplit(isCompact: true))
        XCTAssertTrue(PhoneLayout.allowsSplit(isCompact: false))
        XCTAssertLessThan(PhoneLayout.tileMinimum(isCompact: true), PhoneLayout.tileMinimum(isCompact: false))
    }
}
