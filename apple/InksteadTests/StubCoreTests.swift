// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead

/// The in-memory stub follows the core's ink contract, so the app behaves the
/// same with and without the Rust core linked.
final class StubCoreTests: XCTestCase {
    private var library: StubLibraryBackend!
    private var notebook: NotebookBackend!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Test")
        notebook = try library.openNotebook(id: item.id)
    }

    private func line(from a: CGPoint, to b: CGPoint, steps: Int = 20) -> [InkSample] {
        (0...steps).map { i in
            let f = CGFloat(i) / CGFloat(steps)
            return InkSample(
                x: Float(a.x + (b.x - a.x) * f), y: Float(a.y + (b.y - a.y) * f),
                pressure: 0.5, altitude: .pi / 2, azimuth: 0, tMs: UInt32(i * 4)
            )
        }
    }

    private let pen = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2)

    func testOutlineIsAClosedPolygonAroundThePoints() {
        let points = line(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 110, y: 10))
        let outline = library.strokeOutline(style: pen, points: points)
        XCTAssertEqual(outline.count % 2, 0)
        XCTAssertGreaterThan(outline.count, 8)
        let box = StubGeometry.bbox(of: outline)
        XCTAssertEqual(box.minX, 9, accuracy: 0.5)
        XCTAssertEqual(box.maxX, 111, accuracy: 0.5)
        XCTAssertTrue(InkGeometry.polygon(InkGeometry.points(outline), contains: CGPoint(x: 60, y: 10)))
    }

    func testSinglePointGivesADot() {
        let outline = library.strokeOutline(style: pen, points: Array(line(from: .zero, to: .zero).prefix(1)))
        XCTAssertEqual(outline.count, 32)
    }

    func testHighlighterIsTranslucent() {
        XCTAssertEqual(StubGeometry.opacity(for: .highlighter), 0.35, accuracy: 0.001)
        XCTAssertEqual(StubGeometry.opacity(for: .ballpoint), 1)
    }

    func testAddUndoRedo() throws {
        let page = try notebook.openPage(id: try notebook.pages()[0].id)
        XCTAssertFalse(page.canUndo())
        let stroke = try page.addStroke(style: pen, points: line(from: CGPoint(x: 10, y: 10), to: CGPoint(x: 100, y: 40)))
        XCTAssertEqual(try page.strokes().map(\.id), [stroke.id])
        XCTAssertTrue(page.canUndo())

        let undone = try page.undo()
        XCTAssertEqual(undone.removed, [stroke.id])
        XCTAssertTrue(try page.strokes().isEmpty)
        XCTAssertTrue(page.canRedo())

        let redone = try page.redo()
        XCTAssertEqual(redone.added.map(\.id), [stroke.id])
        XCTAssertEqual(try page.strokes().count, 1)
        XCTAssertFalse(page.canRedo())
    }

    func testWholeStrokeEraser() throws {
        let page = try notebook.openPage(id: try notebook.pages()[0].id)
        let hit = try page.addStroke(style: pen, points: line(from: CGPoint(x: 10, y: 50), to: CGPoint(x: 200, y: 50)))
        _ = try page.addStroke(style: pen, points: line(from: CGPoint(x: 10, y: 300), to: CGPoint(x: 200, y: 300)))
        let change = try page.eraseStrokes(along: line(from: CGPoint(x: 100, y: 0), to: CGPoint(x: 100, y: 100)), radius: 4)
        XCTAssertEqual(change.removed, [hit.id])
        XCTAssertTrue(change.added.isEmpty)
        XCTAssertEqual(try page.strokes().count, 1)
        // One eraser motion is one undo step.
        _ = try page.undo()
        XCTAssertEqual(try page.strokes().count, 2)
    }

    func testPreciseEraserSplitsAStroke() throws {
        let page = try notebook.openPage(id: try notebook.pages()[0].id)
        let stroke = try page.addStroke(style: pen, points: line(from: CGPoint(x: 0, y: 50), to: CGPoint(x: 200, y: 50), steps: 100))
        let change = try page.erasePartial(along: line(from: CGPoint(x: 100, y: 0), to: CGPoint(x: 100, y: 100)), radius: 5)
        XCTAssertEqual(change.removed, [stroke.id])
        XCTAssertEqual(change.added.count, 2)
        XCTAssertEqual(try page.strokes().count, 2)
    }

    func testLassoSelectsStrokesInsideTheLoop() throws {
        let page = try notebook.openPage(id: try notebook.pages()[0].id)
        let inside = try page.addStroke(style: pen, points: line(from: CGPoint(x: 20, y: 20), to: CGPoint(x: 60, y: 60)))
        _ = try page.addStroke(style: pen, points: line(from: CGPoint(x: 300, y: 300), to: CGPoint(x: 400, y: 400)))
        let loop: [Float] = [0, 0, 100, 0, 100, 100, 0, 100]
        XCTAssertEqual(try page.selectLasso(polygon: loop), [inside.id])
    }

    func testTransformMovesAndScales() throws {
        let page = try notebook.openPage(id: try notebook.pages()[0].id)
        let stroke = try page.addStroke(style: pen, points: line(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 100, y: 0)))
        let change = try page.transform(ids: [stroke.id], by: CGAffineTransform(translationX: 50, y: 20))
        XCTAssertEqual(change.removed, [stroke.id])
        XCTAssertEqual(change.added.first?.bbox.midX ?? 0, stroke.bbox.midX + 50, accuracy: 0.5)
        XCTAssertEqual(change.added.first?.bbox.midY ?? 0, stroke.bbox.midY + 20, accuracy: 0.5)

        let id = change.added[0].id
        let scaled = try page.transform(ids: [id], by: CGAffineTransform(scaleX: 2, y: 2))
        XCTAssertEqual(scaled.added.first?.style.width ?? 0, 4, accuracy: 0.01)

        _ = try page.undo()
        _ = try page.undo()
        XCTAssertEqual(try page.strokes().first?.bbox.midX ?? 0, stroke.bbox.midX, accuracy: 0.01)
    }

    func testDeleteIsUndoable() throws {
        let page = try notebook.openPage(id: try notebook.pages()[0].id)
        let stroke = try page.addStroke(style: pen, points: line(from: .zero, to: CGPoint(x: 10, y: 10)))
        XCTAssertEqual(try page.delete(ids: [stroke.id]).removed, [stroke.id])
        XCTAssertTrue(try page.strokes().isEmpty)
        _ = try page.undo()
        XCTAssertEqual(try page.strokes().count, 1)
    }

    func testPageOperations() throws {
        XCTAssertEqual(try notebook.pages().count, 1)
        let first = try notebook.pages()[0]
        let grid = try notebook.addPage(at: 1, template: "grid")
        XCTAssertEqual(try notebook.pages().map(\.id), [first.id, grid.id])
        XCTAssertEqual(try notebook.pages()[1].template, "grid")

        let copy = try notebook.duplicatePage(id: first.id)
        XCTAssertEqual(try notebook.pages().map(\.id), [first.id, copy.id, grid.id])

        try notebook.movePage(from: 2, to: 0)
        XCTAssertEqual(try notebook.pages().map(\.id), [grid.id, first.id, copy.id])
        XCTAssertEqual(try notebook.pages().map(\.index), [0, 1, 2])

        try notebook.setBookmark(pageID: copy.id, bookmarked: true)
        try notebook.setTemplate(pageID: first.id, template: "dotted")
        let pages = try notebook.pages()
        XCTAssertTrue(pages[2].bookmarked)
        XCTAssertEqual(pages[1].template, "dotted")

        try notebook.deletePage(id: grid.id)
        XCTAssertEqual(try notebook.pages().map(\.id), [first.id, copy.id])
    }

    func testDeletingTheLastPageLeavesAnEmptyOne() throws {
        let only = try notebook.pages()[0]
        try notebook.deletePage(id: only.id)
        let pages = try notebook.pages()
        XCTAssertEqual(pages.count, 1)
        XCTAssertNotEqual(pages[0].id, only.id)
    }

    func testDuplicatedPageKeepsTheInk() throws {
        let first = try notebook.pages()[0]
        let page = try notebook.openPage(id: first.id)
        _ = try page.addStroke(style: pen, points: line(from: .zero, to: CGPoint(x: 50, y: 50)))
        let copy = try notebook.duplicatePage(id: first.id)
        let copied = try notebook.openPage(id: copy.id).strokes()
        XCTAssertEqual(copied.count, 1)
        XCTAssertNotEqual(copied[0].id, try page.strokes()[0].id)
    }

    func testPageSVGHasOnePathPerStroke() throws {
        let first = try notebook.pages()[0]
        let page = try notebook.openPage(id: first.id)
        _ = try page.addStroke(style: pen, points: line(from: .zero, to: CGPoint(x: 50, y: 50)))
        _ = try page.addStroke(style: InkStyle(tool: .highlighter, color: "#FFE14DFF", width: 14),
                               points: line(from: CGPoint(x: 0, y: 100), to: CGPoint(x: 200, y: 100)))
        try page.save()
        let svg = try XCTUnwrap(SVGImage(try notebook.pageSVG(pageID: first.id)))
        XCTAssertEqual(svg.viewBox.width, Units.a4.width, accuracy: 0.01)
        XCTAssertEqual(svg.shapes.count, 2)
        // The highlighter is listed first, under the ink.
        XCTAssertEqual(svg.shapes[0].fill?.alpha ?? 0, 0.35, accuracy: 0.01)
    }

    func testPresetsRoundTrip() throws {
        XCTAssertEqual(try library.penPresets().count, 6)
        let preset = InkPreset(id: "pp-x", name: "Green", style: InkStyle(tool: .fountain, color: "#2A9D4BFF", width: 2))
        try library.setPenPresets([preset])
        XCTAssertEqual(try library.penPresets(), [preset])
    }
}
