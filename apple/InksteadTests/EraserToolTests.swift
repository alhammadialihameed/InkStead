// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead

/// The eraser on the iPad and iPhone (docs/spec/tools/eraser.md): tapping the active eraser
/// switches its mode (T2), one motion is one undo (T3), its size is at paper scale (T5), the
/// filters keep what they leave out (T6) and Clear page is one undo (T7).
final class EraserToolTests: XCTestCase {
    private var model: NotebookEditorModel!
    private var savedFilter = InkEraseFilter.none

    override func setUpWithError() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Eraser")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
        savedFilter = CanvasSettings.shared.eraserFilter
        CanvasSettings.shared.eraserFilter = .none
    }

    override func tearDown() {
        CanvasSettings.shared.eraserFilter = savedFilter
        super.tearDown()
    }

    private func line(from a: (Float, Float), to b: (Float, Float), steps: Int = 30) -> [InkSample] {
        (0...steps).map { i in
            let t = Float(i) / Float(steps)
            return InkSample(x: a.0 + (b.0 - a.0) * t, y: a.1 + (b.1 - a.1) * t, pressure: 0.5, altitude: 1.2, azimuth: 0,
                             tMs: UInt32(i * 8))
        }
    }

    @discardableResult
    private func draw(_ tool: InkTool, from a: (Float, Float), to b: (Float, Float)) throws -> InkStroke {
        model.selectTool(.pen(tool))
        return try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: line(from: a, to: b)), "no \(tool) stroke")
    }

    private func strokeIDs() throws -> Set<String> {
        Set(try XCTUnwrap(model.page).strokes().map(\.id))
    }

    // MARK: T2 the mode is one tap away

    func testTappingTheActiveEraserTogglesTheMode() {
        let eraser = ToolbarTool(id: "eraser")
        model.selectTool(.eraser)
        XCTAssertEqual(model.eraserMode, .precise, "precise is the default")
        XCTAssertEqual(model.toolValue(eraser), EraserMode.precise.title)
        model.selectTool(.eraser)
        XCTAssertEqual(model.eraserMode, .wholeStroke)
        XCTAssertEqual(model.toolValue(eraser), EraserMode.wholeStroke.title, "the button does not say whole stroke")
        model.selectTool(.eraser)
        XCTAssertEqual(model.eraserMode, .precise)
        // Picking the eraser from another tool keeps the mode; only a tap on the active one switches.
        model.selectTool(.eraser)
        model.selectTool(.pen(.ballpoint))
        model.selectTool(.eraser)
        XCTAssertEqual(model.eraserMode, .wholeStroke)
        XCTAssertNil(model.toolValue(ToolbarTool(id: "ballpoint")), "a pen has no mode to read")
    }

    // MARK: T3 one motion, one undo

    func testOneMotionAcrossThreeStrokesIsOneUndo() throws {
        let before = try strokeIDs()
        for y: Float in [300, 340, 380] { try draw(.ballpoint, from: (100, y), to: (300, y)) }
        let drawn = try strokeIDs()
        XCTAssertEqual(drawn.count, before.count + 3)

        // Down through all three in one motion: each is cut in two.
        model.selectTool(.eraser)
        let change = model.canvasErase(path: line(from: (200, 280), to: (200, 400)), radius: model.eraserRadius, partial: true)
        XCTAssertEqual(change.removed.count, 3, "the motion did not reach all three")
        XCTAssertEqual(change.added.count, 6, "each stroke is not two pieces")

        model.undo()
        XCTAssertEqual(try strokeIDs(), drawn, "one undo did not bring back all three")
        XCTAssertTrue(model.canRedo)
        model.redo()
        XCTAssertEqual(try strokeIDs().count, before.count + 6)
    }

    // MARK: T5 paper-scale size

    func testTheEraserCircleDoublesOnScreenAt200Percent() throws {
        for size in [2.0, 5.0, 12.0] {
            model.eraserSizeMM = size
            let radius = try XCTUnwrap(HoverPreview.radius(tool: .eraser, width: 1, eraserRadius: model.eraserRadius))
            let at100 = HoverPreview.screenDiameter(radius: radius, zoom: 1)
            XCTAssertEqual(at100, CGFloat(Units.mm(size)), accuracy: 0.001, "\(size) mm is not its paper size at 100 %")
            XCTAssertEqual(HoverPreview.screenDiameter(radius: radius, zoom: 2), 2 * at100, accuracy: 0.001, "\(size) mm at 200 %")
        }
    }

    // MARK: T6 erase only

    func testTheHighlightsFilterKeepsTheInkUnderAHighlight() throws {
        let ink = try draw(.ballpoint, from: (100, 300), to: (300, 300))
        let highlight = try draw(.highlighter, from: (100, 302), to: (300, 302))
        model.eraserFilter = InkEraseFilter(ink: false, highlights: true, shapes: false, tape: false)
        model.selectTool(.eraser)
        model.selectTool(.eraser)
        XCTAssertEqual(model.eraserMode, .wholeStroke)

        let change = model.canvasErase(path: line(from: (200, 280), to: (200, 320)), radius: model.eraserRadius, partial: false)
        XCTAssertEqual(change.removed, [highlight.id], "the eraser took more than the highlight")
        let left = try strokeIDs()
        XCTAssertTrue(left.contains(ink.id), "the ink under the highlight was erased")
        XCTAssertFalse(left.contains(highlight.id))
        // The filter stays after switching tools and back.
        model.selectTool(.pen(.ballpoint))
        model.selectTool(.eraser)
        XCTAssertTrue(model.eraserFilter.highlights && !model.eraserFilter.ink)
    }

    // MARK: T7 Clear page is one undo

    func testClearPageIsOneUndo() throws {
        for y: Float in [300, 340, 380] { try draw(.ballpoint, from: (100, y), to: (300, y)) }
        try draw(.highlighter, from: (100, 420), to: (300, 420))
        let drawn = try strokeIDs()
        XCTAssertEqual(model.countMatching(.none), drawn.count, "Clear page does not count every stroke")
        model.eraseAll(.none)
        XCTAssertTrue(try strokeIDs().isEmpty, "the page is not clear")
        model.undo()
        XCTAssertEqual(try strokeIDs(), drawn, "one undo did not bring the page back")
    }

    // MARK: T8 scribble to erase

    /// T8: with Scribble to erase on, a fast narrow zigzag over a line removes it, says so, and one
    /// undo brings it back; with it off the zigzag is ink.
    func testAScribbleOverInkErasesItInOneUndo() throws {
        let saved = CanvasSettings.shared.scribbleToErase
        defer { CanvasSettings.shared.scribbleToErase = saved }
        let line = try draw(.ballpoint, from: (100, 300), to: (300, 300))
        let zigzag = (0...12).map { i in
            InkSample(x: i.isMultiple(of: 2) ? 150 : 250, y: 300 + Float(i % 3) - 1, pressure: 0.5, altitude: 1.2,
                      azimuth: 0, tMs: UInt32(i * 40))
        }
        CanvasSettings.shared.scribbleToErase = true
        model.selectTool(.pen(.ballpoint))
        let change = try XCTUnwrap(model.commitStroke(style: model.activePenStyle, points: zigzag))
        XCTAssertEqual(change.removed, [line.id], "the scribble did not erase the line")
        XCTAssertTrue(change.added.isEmpty, "the scribble was kept as ink")
        XCTAssertEqual(model.toast?.message, CanvasL10n.tr("Scribbled out"))
        model.undo()
        XCTAssertEqual(try strokeIDs(), [line.id], "one undo did not bring the line back")

        CanvasSettings.shared.scribbleToErase = false
        let ink = try XCTUnwrap(model.commitStroke(style: model.activePenStyle, points: zigzag))
        XCTAssertTrue(ink.removed.isEmpty, "with the setting off a zigzag erased ink")
        XCTAssertEqual(ink.added.count, 1)
    }
}

