// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import UIKit
import XCTest
@testable import Inkstead

/// The lasso on the iPad and iPhone (docs/spec/tools/lasso.md): a tap selects one item (T2), the
/// handles snap and keep proportions (T3), a drag past the page's edge lands on the next page (T4),
/// the menu's actions do their job (T5), locked items are left out and said (T8), and the
/// rectangle selects (T9).
final class LassoToolTests: XCTestCase {
    private var model: NotebookEditorModel!
    private var savedRectangle = false

    override func setUpWithError() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Lasso")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
        savedRectangle = CanvasSettings.shared.lassoRectangle
    }

    override func tearDown() {
        CanvasSettings.shared.lassoRectangle = savedRectangle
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
    private func draw(from a: (Float, Float), to b: (Float, Float)) throws -> InkStroke {
        model.selectTool(.pen(.ballpoint))
        return try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: line(from: a, to: b)), "no stroke")
    }

    private func strokes() throws -> [InkStroke] {
        try XCTUnwrap(model.page).strokes()
    }

    /// Selects `ids` as the canvas does after a loop.
    private func select(_ ids: [String]) throws {
        let boxes = try strokes().filter { ids.contains($0.id) }.map(\.bbox)
        model.canvasSelectionChanged(InkSelection(strokes: ids), bounds: InkGeometry.union(boxes))
    }

    private func box(_ rect: CGRect) -> [Float] {
        [rect.minX, rect.minY, rect.maxX, rect.minY, rect.maxX, rect.maxY, rect.minX, rect.maxY].map { Float($0) }
    }

    // MARK: T2 tap to select one item

    func testALassoTapOnAStrokeSelectsOnlyIt() throws {
        let upper = try draw(from: (100, 300), to: (300, 300))
        let lower = try draw(from: (100, 320), to: (300, 320))
        model.selectTool(.lasso)
        let hit = model.canvasHit(at: CGPoint(x: 200, y: 301), radius: 6)
        XCTAssertEqual(hit.strokes, [upper.id], "the tap took more than the stroke under it")
        XCTAssertTrue(hit.objects.isEmpty)
        XCTAssertEqual(model.canvasHit(at: CGPoint(x: 200, y: 319), radius: 6).strokes, [lower.id])
        XCTAssertTrue(model.canvasHit(at: CGPoint(x: 200, y: 400), radius: 6).isEmpty, "a tap on paper selected something")
    }

    // MARK: T3 handles

    func testTheRotationHandleSnapsTo15DegreeSteps() {
        let degree = CGFloat.pi / 180
        for steps in -24...24 {
            let on = CGFloat(steps) * 15 * degree
            XCTAssertEqual(SelectionDrag.rotation(on + 3 * degree, snaps: true), on, accuracy: 1e-9, "3° past \(steps * 15)°")
            XCTAssertEqual(SelectionDrag.rotation(on - 3 * degree, snaps: true), on, accuracy: 1e-9, "3° before \(steps * 15)°")
            XCTAssertEqual(SelectionDrag.step(of: on + 2 * degree), steps)
        }
        // Between steps, and with snapping off, the handle turns freely.
        XCTAssertEqual(SelectionDrag.rotation(7.5 * degree, snaps: true), 7.5 * degree, accuracy: 1e-9)
        XCTAssertNil(SelectionDrag.step(of: 7.5 * degree), "no step, no haptic tap")
        XCTAssertEqual(SelectionDrag.rotation(14 * degree, snaps: false), 14 * degree, accuracy: 1e-9)
    }

    func testACornerHandleKeepsTheAspectRatio() {
        let box = CGRect(x: 100, y: 100, width: 200, height: 80)
        let anchor = CGPoint(x: box.minX, y: box.minY)
        // The bottom-right corner dragged out unevenly.
        for to in [CGPoint(x: 500, y: 200), CGPoint(x: 350, y: 300), CGPoint(x: 160, y: 130)] {
            let t = SelectionDrag.cornerScale(anchor: anchor, from: CGPoint(x: box.maxX, y: box.maxY), to: to)
            let scaled = box.applying(t)
            XCTAssertEqual(scaled.width / scaled.height, box.width / box.height, accuracy: 1e-6, "to \(to)")
            XCTAssertEqual(scaled.origin.x, anchor.x, accuracy: 1e-6, "the opposite corner moved")
            XCTAssertEqual(scaled.origin.y, anchor.y, accuracy: 1e-6, "the opposite corner moved")
        }
    }

    // MARK: T4 across pages

    func testADragPastThePageEdgeLandsOnTheNextPage() throws {
        // Two A4 pages below each other, 16 pt apart.
        let slots = [CGRect(x: 0, y: 0, width: 595, height: 842), CGRect(x: 0, y: 858, width: 595, height: 842)]
        let bounds = CGRect(x: 100, y: 700, width: 100, height: 50)
        XCTAssertNil(SelectionDrag.dropPage(bounds: bounds, moved: CGAffineTransform(translationX: 0, y: 60), live: 0, slots: slots),
                     "a drag inside the page left it")
        let drop = try XCTUnwrap(SelectionDrag.dropPage(bounds: bounds, moved: CGAffineTransform(translationX: 20, y: 200), live: 0, slots: slots))
        XCTAssertEqual(drop.page, 1)
        let landed = bounds.applying(drop.transform)
        XCTAssertEqual(landed.minX, 120, accuracy: 1e-6)
        XCTAssertEqual(landed.minY, 700 + 200 - 858, accuracy: 1e-6, "not where it was let go, in the next page's points")
        // Upward from the second page onto the first.
        let up = try XCTUnwrap(SelectionDrag.dropPage(bounds: CGRect(x: 100, y: 40, width: 100, height: 50),
                                                       moved: CGAffineTransform(translationX: 0, y: -120), live: 1, slots: slots))
        XCTAssertEqual(up.page, 0)
        XCTAssertEqual(CGRect(x: 100, y: 40, width: 100, height: 50).applying(up.transform).minY, 40 - 120 + 858, accuracy: 1e-6)
        // Let go in the gap between the pages: it stays.
        XCTAssertNil(SelectionDrag.dropPage(bounds: bounds, moved: CGAffineTransform(translationX: 0, y: 125), live: 0, slots: slots))
    }

    func testTheDroppedSelectionLeavesThePageInOneStep() throws {
        let first = try XCTUnwrap(model.currentPage?.id)
        model.addPage(template: "lined", position: .afterCurrent)
        let second = try XCTUnwrap(model.pages.first { $0.id != first }?.id)
        model.go(toPage: first)
        let stroke = try draw(from: (100, 700), to: (300, 700))
        try select([stroke.id])
        model.canvasMoveSelection(InkSelection(strokes: [stroke.id]), toPage: second,
                                  by: CGAffineTransform(translationX: 0, y: -658))
        XCTAssertFalse(try strokes().contains { $0.id == stroke.id }, "the stroke stayed on its page")
        XCTAssertTrue(model.canvasSelection.isEmpty)
        XCTAssertEqual(model.toast?.message, CanvasL10n.format("Moved to page %lld", 2))
    }

    // MARK: T5 the menu's actions, one test per group

    func testCutDuplicateAndPasteDoTheirJob() throws {
        let stroke = try draw(from: (100, 300), to: (300, 300))
        let before = try strokes().count
        try select([stroke.id])
        model.duplicateSelection()
        XCTAssertEqual(try strokes().count, before + 1, "Duplicate")
        try select([stroke.id])
        // Keep this round trip independent of the shared system clipboard.
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        model.copySelection(cut: true, pasteboard: pasteboard)
        XCTAssertEqual(try strokes().count, before, "Cut")
        XCTAssertFalse(try strokes().contains { $0.id == stroke.id })
        model.paste(at: CGPoint(x: 200, y: 500), pasteboard: pasteboard)
        XCTAssertEqual(try strokes().count, before + 1, "Paste")
    }

    func testColorAndWidthRestyleTheSelection() throws {
        let stroke = try draw(from: (100, 300), to: (300, 300))
        try select([stroke.id])
        model.recolorSelection("#C62828")
        model.setSelectionWidth(2)
        let styled = try XCTUnwrap(try strokes().first { $0.id == stroke.id })
        XCTAssertEqual(InkColor.normalized(styled.style.color), InkColor.normalized("#C62828"), "Color")
        XCTAssertEqual(styled.style.width, 2, accuracy: 0.001, "Line width")
    }

    func testArrangeAndGroupDoTheirJob() throws {
        let a = try draw(from: (100, 300), to: (300, 300))
        let b = try draw(from: (100, 340), to: (300, 340))
        try select([a.id])
        let z = try XCTUnwrap(try strokes().first { $0.id == a.id }).z
        model.reorderSelection("front")
        XCTAssertGreaterThan(try XCTUnwrap(try strokes().first { $0.id == a.id }).z, z, "Bring to front")
        try select([a.id, b.id])
        model.groupSelection()
        let groups = Set(try strokes().filter { [a.id, b.id].contains($0.id) }.compactMap(\.group))
        XCTAssertEqual(groups.count, 1, "Group")
    }

    // MARK: T8 locked items

    func testALoopAroundALockedObjectLeavesItOutAndSaysSo() throws {
        let stroke = try draw(from: (100, 300), to: (300, 300))
        let board = try XCTUnwrap(model.board)
        let json = InkObject.json(type: "text", rect: CGRect(x: 120, y: 330, width: 120, height: 40), extra: ["md": "Locked"])
        let object = try XCTUnwrap(model.addObject(json, select: false))
        _ = try board.setLocked(InkSelection(objects: [object.id]), locked: true)

        let picked = try XCTUnwrap(model.canvasSelect(polygon: box(CGRect(x: 60, y: 260, width: 300, height: 160))))
        XCTAssertEqual(picked.strokes, [stroke.id])
        XCTAssertFalse(picked.objects.contains(object.id), "the locked text box was selected")
        XCTAssertEqual(picked.lockedSkipped, 1)
        XCTAssertEqual(model.toast?.message, CanvasL10n.format("%lld locked items left out", 1), "nothing said it was left out")
    }

    // MARK: T9 rectangle

    func testTheRectangleSelectsWhatIsInsideIt() throws {
        let inside = try draw(from: (100, 300), to: (300, 300))
        let outside = try draw(from: (100, 500), to: (300, 500))
        CanvasSettings.shared.lassoRectangle = true
        let picked = try XCTUnwrap(model.canvasSelect(rect: CGRect(x: 80, y: 280, width: 240, height: 60)))
        XCTAssertEqual(picked.strokes, [inside.id])
        XCTAssertFalse(picked.strokes.contains(outside.id))
    }
}
