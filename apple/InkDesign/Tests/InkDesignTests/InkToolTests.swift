// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 5 Canvas tools: the numbers and each part's element tokens in all six themes.
@MainActor
final class InkToolTests: XCTestCase {
    func testTheWidthScaleIsTwoPartsAndRoundTrips() {
        let pens = InkWidthScale.of(.ballpoint)
        XCTAssertEqual(pens.width(at: 0), 0.1, accuracy: 1e-9)
        XCTAssertEqual(pens.width(at: 0.5), 2, accuracy: 1e-9)
        XCTAssertEqual(pens.width(at: 1), 20, accuracy: 1e-9)
        for w in [0.1, 0.3, 0.7, 1.4, 2, 5, 12, 20] {
            XCTAssertEqual(pens.width(at: pens.position(of: w)), w, accuracy: 1e-9, "\(w)")
        }
        XCTAssertEqual(pens.snapped(0.73), 0.7, accuracy: 1e-9)
        XCTAssertEqual(pens.snapped(4.2), 4, accuracy: 1e-9)
        XCTAssertEqual(pens.snapped(4.3), 4.5, accuracy: 1e-9)
        XCTAssertEqual(pens.snapped(30), 20, accuracy: 1e-9)
        // The highlighter and tape run evenly over their own ranges.
        let highlighter = InkWidthScale.of(.highlighter)
        XCTAssertEqual(highlighter.width(at: 0), 1, accuracy: 1e-9)
        XCTAssertEqual(highlighter.width(at: 1), 30, accuracy: 1e-9)
        XCTAssertEqual(highlighter.width(at: 0.5), 15.5, accuracy: 1e-9)
        XCTAssertEqual(InkWidthScale.of(.tape).snapped(1), 3, accuracy: 1e-9)
    }

    /// docs/spec/tools/width-steps.md: three steps per pen, thin to thick, the default in the middle.
    func testEveryPenHasItsThreeStepsWithTheDefaultInTheMiddle() {
        let table: [InkPen: [Double]] = [
            .ballpoint: [0.3, 0.5, 1.0], .fountain: [0.5, 0.7, 1.4], .pencil: [0.3, 0.6, 1.2], .highlighter: [3, 5, 8],
            .calligraphy: [1, 2, 4], .softPaint: [2, 4, 8], .brush: [0.8, 1.5, 3], .tape: [5, 8, 12], .watercolor: [8, 14, 20],
            .eraser: [2, 5, 12],
        ]
        for pen in InkPen.allCases {
            XCTAssertEqual(InkWidthSteps.steps(pen), table[pen], pen.rawValue)
            XCTAssertEqual(InkWidthSteps.defaultWidth(pen), table[pen]?[1], pen.rawValue)
            XCTAssertTrue(InkWidthSteps.steps(pen).allSatisfy(InkWidthSteps.range(pen).contains), pen.rawValue)
        }
    }

    func testOnlyAWidthThatIsAStepIsMarked() {
        let steps = InkWidthSteps.steps(.ballpoint)
        XCTAssertEqual(InkWidthPicker.selected(0.5, in: steps), 1)
        XCTAssertNil(InkWidthPicker.selected(0.7, in: steps), "a width of its own marks no step")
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

/// Group 5, batch B.
@MainActor
final class InkToolMoreTests: XCTestCase {
    func testTheFlatPenIsTheBarrelInThePageColorWithItsEdgeAndTheInkOnTheTip() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let red = SwiftUI.Color(red: 0.84, green: 0.16, blue: 0.16)
            let pen = try Pixels(InkFlatPenFace(tip: .cone, ink: red, enabled: true).frame(width: 22, height: 64), theme: theme)
            try pen.assert(x: 11, y: 50, is: ToolTrayTokens.barrel(c), "barrel, \(theme.rawValue)")
            try pen.assert(x: 0.5, y: 50, is: ToolTrayTokens.penEdge(c), "edge, \(theme.rawValue)")
            try pen.assert(x: 11, y: 14, is: red, "tip, \(theme.rawValue)")
            try pen.assert(x: 11, y: 64 * (InkFlatPen.tipShare + InkFlatPen.bandShare / 2), is: red, "band, \(theme.rawValue)")
        }
    }

    func testTheTrayIsSolidWhenAskedAndOnIOS18() {
        XCTAssertTrue(InkToolTray<EmptyView>.solid(reduceTransparency: true, increasedContrast: false, eink: false))
        XCTAssertTrue(InkToolTray<EmptyView>.solid(reduceTransparency: false, increasedContrast: true, eink: false))
        XCTAssertTrue(InkToolTray<EmptyView>.solid(reduceTransparency: false, increasedContrast: false, eink: true))
    }

    func testEveryPenHasATip() {
        XCTAssertEqual(InkPenTip.of(.highlighter), .chisel)
        XCTAssertEqual(InkPenTip.of(.fountain), .nib)
        XCTAssertEqual(InkPenTip.of(.eraser), .block)
    }

    func testTheChosenPenTileHasItsFillAndEdge() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let preset = InkPenPreset("b", name: "Blue", kind: "Fountain · 0.7", pen: .fountain, ink: .blue, width: 0.7)
            let tile = try Pixels(InkPenTile(preset: preset, isSelected: true) {}.frame(width: 100), theme: theme)
            try tile.assert(x: 50, y: 3, is: PenBoxTokens.selectedFill(c), "fill, \(theme.rawValue)")
            try tile.assert(x: 50, y: 0.75, is: PenBoxTokens.selectedEdge(c), "edge, \(theme.rawValue)")
            let rest = try Pixels(InkPenTile(preset: preset, isSelected: false) {}.frame(width: 100), theme: theme)
            try rest.assert(x: 50, y: 3, is: PenBoxTokens.tile(c), "rest, \(theme.rawValue)")
        }
    }

    func testColorsRoundTripThroughHueAndTheSpectrum() {
        // Colors on the spectrum's surface: full brightness, or full saturation.
        for rgba in [InkRGBA(red: 1, green: 0, blue: 0), InkRGBA(red: 0, green: 0.4, blue: 0.8), InkRGBA(red: 1, green: 0.88, blue: 0.3)] {
            let (h, s, b) = rgba.hsb
            let back = InkRGBA.hsb(h, s, b)
            XCTAssertEqual(back.red, rgba.red, accuracy: 1e-9)
            XCTAssertEqual(back.green, rgba.green, accuracy: 1e-9)
            XCTAssertEqual(back.blue, rgba.blue, accuracy: 1e-9)
            let place = InkSpectrum.place(of: rgba)
            let picked = InkSpectrum.color(at: place, alpha: 1)
            XCTAssertEqual(picked.red, rgba.red, accuracy: 1e-6, rgba.hex)
            XCTAssertEqual(picked.blue, rgba.blue, accuracy: 1e-6, rgba.hex)
        }
        XCTAssertEqual(InkRGBA(red: 0x1F / 255, green: 0x5F / 255, blue: 0xBF / 255).hex, "#1F5FBFFF")
    }

    func testHandlesSitOnTheBoxAndRotationSnapsTo15Degrees() {
        let rect = CGRect(x: 10, y: 20, width: 100, height: 50)
        XCTAssertEqual(InkLassoHandle.topLeading.point(in: rect), CGPoint(x: 10, y: 20))
        XCTAssertEqual(InkLassoHandle.bottomTrailing.point(in: rect), CGPoint(x: 110, y: 70))
        XCTAssertEqual(InkLassoHandle.trailing.point(in: rect), CGPoint(x: 110, y: 45))
        XCTAssertTrue(InkLassoHandle.topTrailing.keepsProportions)
        XCTAssertFalse(InkLassoHandle.bottom.keepsProportions)
        XCTAssertEqual(inkSnapRotation(22), 15)
        XCTAssertEqual(inkSnapRotation(23), 30)
        XCTAssertEqual(inkSnapRotation(-8), -15)
    }

    func testTheLassoMarksUseTheirTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let selection = InkLassoSelection(rect: CGRect(x: 30, y: 40, width: 100, height: 60), count: Text("3 strokes"), isTransforming: true,
                                              activeHandle: .bottomTrailing, resizeLabel: Text("Resize"), rotateLabel: Text("Rotate"),
                                              onResize: { _ in }, onRotate: { _ in })
                .frame(width: 200, height: 160)
            let image = try Pixels(selection, theme: theme)
            try image.assert(x: 55, y: 40, is: LassoSelectionTokens.line(c), "outline, \(theme.rawValue)")
            try image.assert(x: 130, y: 100, is: LassoSelectionTokens.handleActive(c), "active handle, \(theme.rawValue)")
            try image.assert(x: 30, y: 40, is: LassoSelectionTokens.handle(c), "handle, \(theme.rawValue)")
        }
    }
}
