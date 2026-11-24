// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// More shapes on the iPad and iPhone (PEN-33, docs/spec/tools/shapes.md): the panel's three
/// groups (T9), shapes made tap by tap (T10), handles and one-step reshapes (T11, T12) and the
/// labels next to the pen.
final class MoreShapesTests: XCTestCase {
    private var model: NotebookEditorModel!

    override func setUpWithError() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "More shapes")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
    }

    private func strokes() throws -> [InkStroke] {
        try XCTUnwrap(model.page).strokes()
    }

    // MARK: T9 three groups

    func testThePanelHasThreeGroupsAndRingsTheEightNewShapes() {
        let groups = model.shapePanelGroups
        XCTAssertEqual(groups.map(\.id), ["basic", "lines", "marks"])
        XCTAssertEqual(groups[1].kinds, [.polyline, .polygon, .curve, .arc, .sine, .axes])
        XCTAssertEqual(groups[2].kinds, [.pie, .brace, .callout, .speechBubble])
        // Every shape is in exactly one group.
        let all = groups.flatMap(\.kinds)
        XCTAssertEqual(all.count, InkShapeKind.allCases.count)
        XCTAssertEqual(Set(all), Set(InkShapeKind.allCases))
        XCTAssertEqual(model.newShapeKinds, Set(InkShapeKind.newInM12))
        XCTAssertEqual(model.newShapeKinds.count, 8)
        XCTAssertEqual(InkShapeKind.sine.title, CanvasL10n.tr("Wave"))
        XCTAssertEqual(InkShapeKind.polygon.title, CanvasL10n.tr("Closed polyline"))
    }

    func testTheAppsKindsHaveTheCoresNames() {
        XCTAssertEqual(InkShapeKind.doubleArrow.coreName, "doubleArrow")
        XCTAssertEqual(InkShapeKind.roundedRectangle.coreName, "roundedRectangle")
        XCTAssertEqual(InkShapeKind.speechBubble.coreName, "speechBubble")
        XCTAssertEqual(InkShapeKind.sine.coreName, "sine")
        for kind in InkShapeKind.allCases {
            XCTAssertEqual(InkShapeKind(coreName: kind.coreName), kind)
            XCTAssertEqual(InkShapeKind(coreName: kind.rawValue), kind)
        }
        XCTAssertNil(InkShapeKind(coreName: "hexagram"))
        XCTAssertEqual(InkShapeKind.allCases.filter(\.isPointKind), [.polyline, .polygon, .curve])
    }

    /// The core's groups and new shapes are the ones the app knows.
    func testTheCoresPanelMatchesTheApps() throws {
        #if canImport(InksteadCore)
        let groups = InksteadCore.shapePanelGroups()
        XCTAssertEqual(groups.map(\.id), InkShapePanelGroup.standard.map(\.id))
        for (core, app) in zip(groups, InkShapePanelGroup.standard) {
            XCTAssertEqual(core.kinds, app.kinds.map(\.coreName), core.id)
        }
        XCTAssertEqual(InksteadCore.shapeNewKinds(), InkShapeKind.newInM12.map(\.coreName))
        for kind in InkShapeKind.allCases {
            XCTAssertEqual(InksteadCore.canonicalShapeKind(kind: kind.rawValue), kind.coreName)
        }
        #else
        throw XCTSkip("needs the core")
        #endif
    }

    // MARK: T10 point by point

    func testAPolylineIsMadeTapByTapAndClosesOnItsFirstPoint() throws {
        model.selectTool(.shape)
        model.shapeKind = .polyline
        XCTAssertTrue(model.canvasDrawsPointShape)
        XCTAssertNil(model.canvasPointShapeTap(at: CGPoint(x: 100, y: 100), doubleTap: false), "one point is no shape yet")
        let two = try XCTUnwrap(model.canvasPointShapeTap(at: CGPoint(x: 200, y: 100), doubleTap: false))
        XCTAssertEqual(two.kind, "polyline")
        _ = model.canvasPointShapeTap(at: CGPoint(x: 200, y: 200), doubleTap: false)
        XCTAssertEqual(model.pointShapePoints.count, 3)
        XCTAssertTrue(try strokes().isEmpty, "the shape landed before it was done")
        // A tap on the first point closes it.
        XCTAssertNil(model.canvasPointShapeTap(at: CGPoint(x: 104, y: 98), doubleTap: false))
        XCTAssertTrue(model.pointShapePoints.isEmpty)
        let shape = try XCTUnwrap(try strokes().first?.shape)
        XCTAssertTrue(shape.contains("polygon"), shape)
    }

    func testADoubleTapOrAnotherToolFinishesItAndOnePointMakesNothing() throws {
        model.selectTool(.shape)
        model.shapeKind = .curve
        _ = model.canvasPointShapeTap(at: CGPoint(x: 100, y: 300), doubleTap: false)
        _ = model.canvasPointShapeTap(at: CGPoint(x: 200, y: 250), doubleTap: false)
        _ = model.canvasPointShapeTap(at: CGPoint(x: 300, y: 300), doubleTap: false)
        XCTAssertNil(model.canvasPointShapeTap(at: CGPoint(x: 300, y: 300), doubleTap: true))
        XCTAssertEqual(try strokes().count, 1)
        XCTAssertTrue(try strokes()[0].shape?.contains("curve") ?? false)

        // Switching tools keeps the shape at its last point, never discards it.
        model.shapeKind = .polyline
        _ = model.canvasPointShapeTap(at: CGPoint(x: 100, y: 500), doubleTap: false)
        _ = model.canvasPointShapeTap(at: CGPoint(x: 250, y: 500), doubleTap: false)
        model.selectTool(.pen(.ballpoint))
        XCTAssertEqual(try strokes().count, 2)
        XCTAssertTrue(model.pointShapePoints.isEmpty)

        // One point makes nothing.
        model.selectTool(.shape)
        _ = model.canvasPointShapeTap(at: CGPoint(x: 100, y: 700), doubleTap: false)
        model.finishPointShape()
        XCTAssertEqual(try strokes().count, 2)
    }

    func testAnotherShapeFinishesTheOneInHand() throws {
        model.selectTool(.shape)
        model.shapeKind = .polygon
        for p in [CGPoint(x: 100, y: 100), CGPoint(x: 220, y: 120), CGPoint(x: 160, y: 220)] {
            _ = model.canvasPointShapeTap(at: p, doubleTap: false)
        }
        model.shapeKind = .rectangle
        let shape = try XCTUnwrap(try strokes().first?.shape)
        XCTAssertTrue(shape.contains("polygon") && shape.contains("\"closed\":true"), "a closed polyline is closed: \(shape)")
        XCTAssertFalse(model.canvasDrawsPointShape)
    }

    /// T10 across pages: turning the page finishes the shape in hand on its own page, at its last
    /// point; it never lands on the next page nor goes away.
    func testAnotherPageFinishesTheShapeOnItsOwnPage() throws {
        model.selectTool(.shape)
        model.shapeKind = .polyline
        for p in [CGPoint(x: 100, y: 100), CGPoint(x: 220, y: 120), CGPoint(x: 300, y: 200)] {
            _ = model.canvasPointShapeTap(at: p, doubleTap: false)
        }
        model.addPage(template: "blank")
        XCTAssertTrue(model.canvasPointShapePoints.isEmpty)
        XCTAssertTrue(try strokes().isEmpty, "the new page has nothing")
        model.go(to: 0)
        let shape = try XCTUnwrap(try strokes().first?.shape)
        XCTAssertTrue(shape.contains("polyline"), shape)
    }

    func testVeryManyPointsAreThinnedAndSaidOnce() throws {
        var points: [Float] = []
        for k in 0..<700 {
            let x = Float(k)
            points.append(100 + x)
            points.append(100 + 30 * sin(x / 10))
        }
        let shape = try XCTUnwrap(model.libraryCanvas?.pointShape(kind: .polyline, points: points, closed: false))
        XCTAssertTrue(shape.thinned)
        XCTAssertLessThanOrEqual(InkGeometry.points(shape.fit.outline).count, 500)
        model.selectTool(.shape)
        model.shapeKind = .polyline
        model.pointShapePoints = InkGeometry.points(points)
        model.finishPointShape()
        XCTAssertEqual(model.toast?.message, CanvasL10n.tr("Very many points, thinned"))
        model.toast = nil
        model.pointShapePoints = InkGeometry.points(points)
        model.finishPointShape()
        XCTAssertNil(model.toast, "said twice")
    }

    // MARK: T11, T12 handles

    func testTheLabelsNextToThePen() {
        let pie = InkShapeHandleDrag(fit: InkShapeFit(kind: "pie", params: "{}", outline: []), valueKind: "percent", value: 60)
        XCTAssertEqual(pie.label, CanvasL10n.format("%lld %% · %lld %%", 60, 40))
        XCTAssertTrue(pie.label?.contains("40") ?? false)
        let corner = InkShapeHandleDrag(fit: pie.fit, valueKind: "cornerRadius", value: 39.6)
        XCTAssertEqual(corner.label, CanvasL10n.format("Corner %lld", 40))
        XCTAssertNil(InkShapeHandleDrag(fit: pie.fit, valueKind: "none", value: 0).label)
    }

    func testHandlesFollowAMovedShapeAndNotAScaledOne() throws {
        let centerline: [Float] = [100, 100, 200, 100, 200, 160]
        // The stroke's box is the centerline's grown by half the width, moved 50 pt right.
        let moved = CGRect(x: 149, y: 99, width: 102, height: 62)
        let offset = try XCTUnwrap(ShapeHandleFrame.offset(strokeBox: moved, width: 2, centerline: centerline))
        XCTAssertEqual(offset.dx, 50, accuracy: 0.01)
        XCTAssertEqual(offset.dy, 0, accuracy: 0.01)
        let frame = ShapeHandleFrame(handles: [InkShapeHandle(id: "p0", x: 100, y: 100)], offset: offset)
        XCTAssertEqual(frame.pagePoint(frame.handles[0]), CGPoint(x: 150, y: 100))
        XCTAssertEqual(frame.shapePoint(CGPoint(x: 150, y: 100)), CGPoint(x: 100, y: 100))
        XCTAssertEqual(frame.pageOutline(InkShapeFit(kind: "polyline", params: "{}", outline: [1, 2])), [51, 2])
        // Scaled to twice the size: no handles.
        XCTAssertNil(ShapeHandleFrame.offset(strokeBox: CGRect(x: 100, y: 100, width: 202, height: 122), width: 2, centerline: centerline))
    }

    /// T12: a shape's own handle next to the selection box's corner never hides it, nor the other
    /// way: the nearest wins (Android and HarmonyOS take the same rule).
    func testTheNearestHandleWinsOverTheBoxCorner() {
        XCTAssertFalse(ShapeHandleFrame.shapeHandleWins(shape: nil, box: 3))
        XCTAssertTrue(ShapeHandleFrame.shapeHandleWins(shape: 2, box: nil))
        XCTAssertTrue(ShapeHandleFrame.shapeHandleWins(shape: 2, box: 3))
        XCTAssertFalse(ShapeHandleFrame.shapeHandleWins(shape: 4, box: 3))
        // A rectangle's first corner-radius handle about 15 pt in from the box's corner.
        let frame = ShapeHandleFrame(handles: [InkShapeHandle(id: "c0", x: 110, y: 111), InkShapeHandle(id: "c1", x: 290, y: 111)], offset: CGVector(dx: 5, dy: 0))
        XCTAssertEqual(frame.nearestDistance(to: CGPoint(x: 115, y: 111), reach: 22) ?? -1, 0, accuracy: 0.01)
        XCTAssertEqual(frame.nearestDistance(to: CGPoint(x: 115, y: 121), reach: 22) ?? -1, 10, accuracy: 0.01)
        XCTAssertNil(frame.nearestDistance(to: CGPoint(x: 200, y: 111), reach: 22))
    }

    func testADraggedHandleReshapesInOneUndoStep() throws {
        model.selectTool(.shape)
        model.shapeKind = .polyline
        for p in [CGPoint(x: 100, y: 100), CGPoint(x: 200, y: 140), CGPoint(x: 300, y: 100)] {
            _ = model.canvasPointShapeTap(at: p, doubleTap: false)
        }
        let made = model.finishPointShape()
        let stroke = try XCTUnwrap(made.added.first)
        let frame = try XCTUnwrap(model.canvasShapeHandles(for: stroke), "a polyline has a handle per point")
        XCTAssertEqual(frame.handles.map(\.id), ["p0", "p1", "p2"])
        let middle = frame.pagePoint(frame.handles[1])
        XCTAssertEqual(model.canvasShapeHandle(of: stroke, frame: frame, at: CGPoint(x: middle.x + 10, y: middle.y), radius: 22), "p1")
        let drag = try XCTUnwrap(model.canvasDragShapeHandle(of: stroke, frame: frame, id: "p1", to: CGPoint(x: middle.x, y: middle.y + 60), all: false))
        let change = model.canvasReshape(stroke.id, fit: drag.fit)
        XCTAssertEqual(change.added.first?.id, stroke.id, "the stroke keeps its id")
        XCTAssertEqual(try strokes().count, 1)
        XCTAssertTrue(try strokes()[0].shape?.contains("200") ?? false)
        XCTAssertNotEqual(try strokes()[0].shape, stroke.shape)
        _ = try XCTUnwrap(model.page).undo()
        XCTAssertEqual(try strokes().first?.shape, stroke.shape, "one undo did not bring the old shape back")
    }

    func testAStrokeThatIsNoShapeCannotBeReshaped() throws {
        model.selectTool(.pen(.ballpoint))
        let points = (0...20).map { InkSample(x: 100 + Float($0) * 10, y: 100, pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32($0 * 8)) }
        let stroke = try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: points))
        XCTAssertNil(model.canvasShapeHandles(for: stroke))
        let fit = InkShapeFit(kind: "polyline", params: "{\"type\":\"polyline\",\"points\":[[0,0],[10,10]]}", outline: [0, 0, 10, 10])
        XCTAssertTrue(model.canvasReshape(stroke.id, fit: fit).isEmpty)
    }
}
