// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
import SwiftUI
import InkDesign
@testable import Inkstead

@MainActor
final class LumenToolArtTests: XCTestCase {
    func testToolsRenderDistinctSilhouettesAndFollowInk() throws {
        func pixels(_ glyph: TrayGlyph, _ color: Color) throws -> Data {
            let renderer = ImageRenderer(content: LumenToolArt(glyph: glyph, ink: color).frame(width: 36, height: 84))
            renderer.scale = 2
            return try XCTUnwrap(renderer.uiImage?.pngData())
        }
        let tools: [TrayGlyph] = [.fountain, .ballpoint, .pencil, .highlighter, .measure, .eraser, .lasso,
                                  .brush, .calligraphy, .watercolor, .tape, .softPaint, .shapes, .text]
        let drawings = try tools.map { try pixels($0, .blue) }
        XCTAssertEqual(Set(drawings).count, tools.count)
        XCTAssertNotEqual(try pixels(.fountain, .red), drawings[0])
        XCTAssertEqual(try pixels(.eraser, .red), drawings[5])
    }

    func testFlagOffKeepsTheClassicPageAndTabs() {
        let canvas = InkCanvasView(frame: .zero)
        XCTAssertFalse(canvas.fillsPaperWidth)
        XCTAssertEqual(InkCanvasView.paperMargin(width: 402, fullWidth: canvas.fillsPaperWidth), Tokens.Spacing.s3)
        XCTAssertEqual(InkCanvasView.paperMargin(width: 1180, fullWidth: canvas.fillsPaperWidth), Tokens.Spacing.s8)
        XCTAssertEqual(InkCanvasView.paperMargin(width: 1180, fullWidth: true), 0)
        XCTAssertTrue(WorkspaceScreen.showsTabStrip(lumen: false, count: 1))
        XCTAssertFalse(WorkspaceScreen.showsTabStrip(lumen: true, count: 1))
        XCTAssertTrue(WorkspaceScreen.showsTabStrip(lumen: true, count: 2))
    }

    func testToolsPointIntoThePage() {
        XCTAssertEqual(LumenDockTool.angle(.top), 180)
        XCTAssertEqual(LumenDockTool.angle(.bottom), 0)
        XCTAssertEqual(LumenDockTool.angle(.floating(x: 0.3, y: 0.7)), 0)
        XCTAssertEqual(LumenDockTool.angle(.left), 90)
        XCTAssertEqual(LumenDockTool.angle(.right), -90)
    }

    func testPhoneFanPicksEachDisplayedToolInBothDirections() {
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            for dock in [LumenTrayDock.top, .bottom, .left, .right] {
                let area = CGSize(width: 402, height: 760)
                let centre = LumenTrayLayout.centre(of: dock, area: area, tray: CGSize(width: 62, height: 62), margin: 12)
                let layout = LumenFanLayout(area: area, dock: dock, centre: centre, direction: direction, canvas: true)
                XCTAssertNil(layout.nearest(centre))
                for index in layout.tools.indices {
                    let point = layout.position(index)
                    XCTAssertTrue(CGRect(origin: .zero, size: area).contains(point))
                    XCTAssertEqual(layout.nearest(point), layout.tools[index])
                }
            }
        }
    }

    func testPDFTrayKeepsTheNotebookOrderAndRoomForThreeColors() {
        let defaults = DisplaySettings.toolbarChoices.defaults
        XCTAssertEqual(PDFPenTray.phoneTools(setup: defaults, length: 402), [.pen(.fountain), .pen(.ballpoint), .pen(.highlighter)])
        XCTAssertEqual(PDFPenTray.phoneTools(setup: ["text", "lasso", "pencil", "eraser", "more"], length: 375),
                       [.lasso, .pen(.pencil)])
        for length: CGFloat in [320, 375, 390, 402, 440] {
            let tools = PDFPenTray.phoneTools(setup: defaults, length: length)
            XCTAssertLessThanOrEqual(CGFloat(tools.count + 5) * 44 + 17 + 24, length)
            XCTAssertFalse(tools.isEmpty)
        }
    }

    func testCompactToolsAndRecentColors() {
        XCTAssertEqual(LumenToolRow.defaults(compact: true), ["fountain", "ballpoint", "highlighter", "eraser", "lasso"])
        let colors = LumenToolRow.swatches(current: "#2457c580", recent: ["#111114", "#111114FF"], highlighter: false)
        XCTAssertEqual(colors, ["#111114FF", "#C8372DFF", "#0E7C74FF", "#2F7A3BFF"])
    }
}
