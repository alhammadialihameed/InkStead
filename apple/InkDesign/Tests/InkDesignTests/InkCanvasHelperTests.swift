// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 5's canvas helpers: each draws its element tokens in all six themes, in the canvas's own CGContext.
@MainActor
final class InkCanvasHelperTests: XCTestCase {
    private func image(_ theme: Tokens.Theme, _ draw: @escaping (CGContext, Tokens.Color) -> Void) throws -> Pixels {
        try Pixels(InkCanvasPreview(draw).frame(width: 200, height: 120), theme: theme)
    }

    func testHandlesAndTheLassoFrame() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let image = try image(theme) { cg, ink in
                InkCanvasDraw.lasso(cg, ink: ink, rect: CGRect(x: 40, y: 40, width: 100, height: 50), words: "", active: true)
            }
            try image.assert(x: 40, y: 40, is: LassoSelectionTokens.handleActive(c), "active handle, \(theme.rawValue)")
            try image.assert(x: 40 + 6 - 0.6, y: 40, is: LassoSelectionTokens.handleEdge(c), "handle edge, \(theme.rawValue)")
            try image.assert(x: 70, y: 40, is: LassoSelectionTokens.line(c), "dash, \(theme.rawValue)")
        }
    }

    func testRulerTableTapeAndVideo() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let image = try image(theme) { cg, ink in
                InkCanvasDraw.ruler(cg, ink: ink, at: CGPoint(x: 0, y: 0), length: 100, degrees: 0, mm: 20, words: "")
                InkCanvasDraw.table(cg, ink: ink, chosen: CGRect(x: 110, y: 10, width: 60, height: 30), addRowAt: CGPoint(x: 140, y: 60))
                InkCanvasDraw.tape(cg, ink: ink, rect: CGRect(x: 0, y: 70, width: 80, height: 20), number: "", peeled: false)
                InkCanvasDraw.videoBar(cg, ink: ink, rect: CGRect(x: 100, y: 80, width: 100, height: 40), time: "", share: 0.5)
            }
            try image.assert(x: 30, y: 40, is: RulerTokens.body(c), "ruler body, \(theme.rawValue)")
            try image.assert(x: 20.25, y: 4, is: RulerTokens.mark(c), "ruler mark, \(theme.rawValue)")
            try image.assert(x: 140, y: 10, is: TableTokens.selected(c), "table frame, \(theme.rawValue)")
            try image.assert(x: 146, y: 56, is: TableTokens.add(c), "table add, \(theme.rawValue)")
            try image.assert(x: 40, y: 80, is: TapeStripTokens.cover(c), "tape cover, \(theme.rawValue)")
            try image.assert(x: 120, y: 118, is: VideoOnPageTokens.played(c), "played, \(theme.rawValue)")
            try image.assert(x: 180, y: 118, is: VideoOnPageTokens.track(c), "track, \(theme.rawValue)")
        }
    }

    func testMinimapAndChips() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let image = try image(theme) { cg, ink in
                InkCanvasDraw.minimap(cg, ink: ink, card: CGRect(x: 10, y: 10, width: 80, height: 60), content: [], view: CGRect(x: 50, y: 30, width: 30, height: 20))
                InkCanvasDraw.linkChip(cg, ink: ink, words: "Page 12", at: CGPoint(x: 150, y: 30), pressed: false)
            }
            try image.assert(x: 20, y: 20, is: WhiteboardMinimapTokens.fill(c), "minimap card, \(theme.rawValue)")
            try image.assert(x: 50, y: 40, is: WhiteboardMinimapTokens.frame(c), "minimap frame, \(theme.rawValue)")
            try image.assert(x: 150, y: 30 - 11 + 0.5, is: LinkChipTokens.edge(c), "link edge, \(theme.rawValue)")
            try image.assert(x: 150, y: 30 - 11 + 2.5, is: LinkChipTokens.fill(c), "link fill, \(theme.rawValue)")
        }
    }

    func testTheConnectorNowHasItsInkTokens() {
        // The generator brings in tokens that point to the fixed inks (#5 C): the connector's line and label are black.
        for theme in Tokens.Theme.allCases {
            XCTAssertEqual(ConnectorTokens.label(theme.colors), Tokens.Ink.inkBlack)
            XCTAssertEqual(ConnectorTokens.line(theme.colors), Tokens.Ink.inkBlack)
        }
    }

    #if os(iOS)
    /// VoiceOver reaches the canvas's things through elements over each, with their words, selection and action.
    func testTheReaderMakesAnElementPerThing() {
        let canvas = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        var opened = 0
        let elements = InkCanvasReader.elements(for: [
            InkCanvasNode(frame: CGRect(x: 10, y: 10, width: 100, height: 50), says: "Lasso selection, 3 strokes", selected: true),
            InkCanvasNode(frame: CGRect(x: 10, y: 80, width: 60, height: 22), says: "Link to page 12") { opened += 1 },
        ], in: canvas)
        XCTAssertEqual(elements.map(\.accessibilityLabel), ["Lasso selection, 3 strokes", "Link to page 12"])
        XCTAssertTrue(elements[0].accessibilityTraits.contains(.selected))
        XCTAssertTrue(elements[1].accessibilityTraits.contains(.button))
        XCTAssertTrue(elements[1].accessibilityActivate())
        XCTAssertEqual(opened, 1)
        XCTAssertFalse(elements[0].accessibilityActivate())
    }
    #endif
}
