// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 5 Canvas tools: the numbers and each part's element tokens in all six themes.
@MainActor
final class InkToolTests: XCTestCase {
    func testTheWidthScaleIsTwoPartsAndRoundTrips() {
        XCTAssertEqual(InkWidthScale.width(at: 0), 0.1, accuracy: 1e-9)
        XCTAssertEqual(InkWidthScale.width(at: 0.5), 2, accuracy: 1e-9)
        XCTAssertEqual(InkWidthScale.width(at: 1), 20, accuracy: 1e-9)
        for w in [0.1, 0.3, 0.7, 1.4, 2, 5, 12, 20] {
            XCTAssertEqual(InkWidthScale.width(at: InkWidthScale.position(of: w)), w, accuracy: 1e-9, "\(w)")
        }
        XCTAssertEqual(InkWidthScale.snapped(0.73), 0.7, accuracy: 1e-9)
        XCTAssertEqual(InkWidthScale.snapped(4.2), 4, accuracy: 1e-9)
        XCTAssertEqual(InkWidthScale.snapped(4.3), 4.5, accuracy: 1e-9)
        XCTAssertEqual(InkWidthScale.snapped(30), 20, accuracy: 1e-9)
    }

    func testTheDotsAreTheirRelativeSize() {
        let widths = [0.3, 0.5, 1.0]
        let dots = widths.map { InkWidthScale.dot($0, among: widths) }
        XCTAssertEqual(dots, dots.sorted())
        XCTAssertEqual(dots.last ?? 0, 18, accuracy: 0.001)
        XCTAssertGreaterThanOrEqual(dots.first ?? 0, 4)
    }

    func testTheRingMovesInwardNearAnEdge() {
        let bounds = CGSize(width: 800, height: 600)
        let reach = InkQuickPalette.radius + InkQuickPalette.plate / 2 + 4
        let center = InkQuickPalette.center(tip: CGPoint(x: 10, y: 590), in: bounds)
        XCTAssertEqual(center.x, reach, accuracy: 0.001)
        XCTAssertEqual(center.y, bounds.height - reach, accuracy: 0.001)
        let middle = InkQuickPalette.center(tip: CGPoint(x: 400, y: 300), in: bounds)
        XCTAssertEqual(middle, CGPoint(x: 400, y: 300))
        let places = InkQuickPalette.places(count: 10, around: middle)
        XCTAssertEqual(places[0].x, 400, accuracy: 0.001)
        XCTAssertEqual(places[0].y, 300 - InkQuickPalette.radius, accuracy: 0.001)
        XCTAssertGreaterThan(places[1].x, 400, "clockwise from the top")
    }

    func testTheSwatchHasItsRingAndTheChosenOneItsSelectionRing() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let white = SwiftUI.Color(red: 1, green: 1, blue: 1)
            let face = try Pixels(InkSwatchFace(color: white, shape: .pen, isSelected: true), theme: theme)
            let mid: CGFloat = 22
            let r = InkSwatchFace.side / 2
            try face.assert(x: mid, y: mid - r + 0.5, is: SwatchTokens.ring(c), "ring, \(theme.rawValue)")
            try face.assert(x: mid, y: mid - r - InkSwatchFace.gap - 1, is: SwatchTokens.selected(c), "selected ring, \(theme.rawValue)")
            try face.assert(x: mid, y: mid, is: white, "ink, \(theme.rawValue)")
            let square = try Pixels(InkSwatchFace(color: white, shape: .highlighter, isSelected: false), theme: theme)
            try square.assert(x: mid - r + 1.5, y: mid - r + 6, is: white, "square corner, \(theme.rawValue)")
        }
    }

    func testTheDisabledSwatchIsEmptyWithItsSlash() throws {
        for theme in Tokens.Theme.allCases {
            let face = try Pixels(InkSwatchFace(color: .red, shape: .pen, isSelected: true).disabled(true), theme: theme)
            try face.assert(x: 22 + 5, y: 22 + 5, is: SwatchTokens.empty(theme.colors), "empty, \(theme.rawValue)")
            try face.assertNot(x: 22 + 5, y: 22 + 5, is: .red, "no ink, \(theme.rawValue)")
        }
    }

    func testTheChosenToolHasItsFillAndEdge() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let chosen = try Pixels(InkToolButtonBody(label: Label("Pen", systemImage: "pencil.tip"), ink: .blue, isSelected: true, pressed: false), theme: theme)
            let side = theme == .eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget
            try chosen.assert(x: 4, y: side / 2, is: ToolButtonTokens.selectedFill(c), "fill, \(theme.rawValue)")
            try chosen.assert(x: side / 2, y: 0.75, is: ToolButtonTokens.selectedEdge(c), "edge, \(theme.rawValue)")
            let look = InkToolButtonBody<EmptyView>.look(isSelected: false, enabled: true, c)
            XCTAssertNil(look.fill)
            XCTAssertEqual(look.icon, ToolButtonTokens.icon(c))
            XCTAssertEqual(InkToolButtonBody<EmptyView>.look(isSelected: true, enabled: false, c).icon, ToolButtonTokens.disabled(c))
        }
    }

    func testThePreviewStrokeStaysInItsBand() {
        XCTAssertEqual(InkWidthSlider.previewWidth(1), 72 / 25.4, accuracy: 0.001)
        XCTAssertEqual(InkWidthSlider.previewWidth(20), 24)
        XCTAssertEqual(InkWidthSlider.previewWidth(0.1), 0.5)
    }
}
