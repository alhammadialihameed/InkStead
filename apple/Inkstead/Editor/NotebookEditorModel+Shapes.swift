// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// More shapes (PEN-33, docs/spec/tools/shapes.md T9 to T13): the panel's groups, shapes made
// point by point and the handles of a selected shape. The core decides; the editor keeps the
// points of the shape in progress and tells the canvas what to show.

/// Where a shape's handles are on the page: the core gives them in the shape's own coordinates,
/// before the stroke's transform, which the page view does not carry. A shape that was only moved
/// is found by comparing its centerline with the stroke's box; a scaled or turned one shows no
/// handles (it is still sized and turned with the selection box).
struct ShapeHandleFrame: Equatable {
    var handles: [InkShapeHandle]
    /// From the shape's own coordinates to the page.
    var offset: CGVector

    func pagePoint(_ handle: InkShapeHandle) -> CGPoint {
        CGPoint(x: handle.point.x + offset.dx, y: handle.point.y + offset.dy)
    }

    func shapePoint(_ page: CGPoint) -> CGPoint {
        CGPoint(x: page.x - offset.dx, y: page.y - offset.dy)
    }

    /// The outline of a fit (shape coordinates) on the page.
    func pageOutline(_ fit: InkShapeFit) -> [Float] {
        var out = fit.outline
        var i = 0
        while i + 1 < out.count {
            out[i] += Float(offset.dx)
            out[i + 1] += Float(offset.dy)
            i += 2
        }
        return out
    }

    /// How far (pt) the nearest handle within `reach` is from `point` (page points); nil when none is.
    func nearestDistance(to point: CGPoint, reach: CGFloat) -> CGFloat? {
        handles.map { h in
            let p = pagePoint(h)
            return hypot(p.x - point.x, p.y - point.y)
        }
        .filter { $0 <= reach }
        .min()
    }

    /// Whether a pen-down takes the shape's own handle (`shape` pt away, nil when none is in reach)
    /// rather than the selection box's (`box` pt): the nearest wins, so a corner-radius handle next to
    /// the box's corner never hides it (PEN-33 T12).
    static func shapeHandleWins(shape: CGFloat?, box: CGFloat?) -> Bool {
        guard let shape else { return false }
        return box.map { shape <= $0 } ?? true
    }

    /// The shift from the centerline's box (shape coordinates) to the stroke's box on the page, or
    /// nil when the sizes differ by more than the pen's width allows: the stroke was scaled or turned.
    static func offset(strokeBox: CGRect, width: CGFloat, centerline: [Float]) -> CGVector? {
        let points = InkGeometry.points(centerline).filter { $0.x.isFinite && $0.y.isFinite }
        guard !points.isEmpty, !strokeBox.isNull else { return nil }
        let box = InkGeometry.union(points.map { CGRect(origin: $0, size: .zero) })
        let slack = max(4, width * 2.5)
        guard abs(strokeBox.width - box.width) <= slack, abs(strokeBox.height - box.height) <= slack else { return nil }
        return CGVector(dx: strokeBox.midX - box.midX, dy: strokeBox.midY - box.midY)
    }
}

extension NotebookEditorModel {
    // MARK: The panel (T9)

    /// The panel's groups in the core's order; an older core has one group of the 24 shapes.
    var shapePanelGroups: [InkShapePanelGroup] {
        let groups = libraryCanvas?.shapePanelGroups() ?? InkShapePanelGroup.standard
        return groups.isEmpty ? [InkShapePanelGroup(id: "basic", kinds: InkShapeKind.allCases)] : groups
    }

    /// The shapes the panel rings as new.
    var newShapeKinds: Set<InkShapeKind> {
        Set(libraryCanvas?.shapeNewKinds() ?? InkShapeKind.newInM12)
    }

    // MARK: Point by point (T10)

    /// The shape tool makes the shape in hand tap by tap.
    var canvasDrawsPointShape: Bool { tool == .shape && shapeKind.isPointKind && !isReadOnly }

    var canvasPointShapePoints: [CGPoint] { pointShapePoints }

    /// A pen tap at `point` (page points) with the shape tool on a polyline, closed polyline or
    /// curve: adds a point, closes the shape on its first point or finishes it on its last point or
    /// with a double tap. The shape so far, for the canvas to show; nil when it was finished.
    func canvasPointShapeTap(at point: CGPoint, doubleTap: Bool) -> InkShapeFit? {
        guard let libraryCanvas, shapeKind.isPointKind else { return nil }
        let tap = libraryCanvas.pointShapeTap(
            points: InkGeometry.flatten(pointShapePoints), x: Float(point.x), y: Float(point.y), doubleTap: doubleTap
        )
        switch tap {
        case .close:
            finishPointShape(closed: true)
            return nil
        case .finish:
            finishPointShape()
            return nil
        case .add:
            pointShapePoints.append(point)
            return pointShapePreview
        }
    }

    /// The shape through the points so far; nil while there is only one.
    var pointShapePreview: InkShapeFit? {
        libraryCanvas?.pointShape(kind: shapeKind, points: InkGeometry.flatten(pointShapePoints), closed: false)?.fit
    }

    /// Puts the shape made point by point on the page (Done, a double tap, another tool or shape).
    /// One point makes nothing. Over 500 points the core thins them, said once.
    @discardableResult
    func finishPointShape(kind: InkShapeKind? = nil, closed: Bool = false) -> InkPageChange {
        let points = pointShapePoints
        pointShapePoints = []
        canvas?.pageView.showPointShape(nil, points: [])
        guard let libraryCanvas,
              let shape = libraryCanvas.pointShape(kind: kind ?? shapeKind, points: InkGeometry.flatten(points), closed: closed)
        else { return InkPageChange() }
        if shape.thinned, !pointShapeThinnedSaid {
            pointShapeThinnedSaid = true
            toast = EditorToast(message: CanvasL10n.tr("Very many points, thinned"))
        }
        let change = addShape(shape.fit, style: activePenStyle)
        canvas?.apply(change)
        return change
    }

    // MARK: Panel shapes on the page (T13)

    /// The panel shape the drag makes, fitted to the page: a wave started on axes runs along them.
    func panelShapeOnPage(in rect: CGRect) -> InkShapeFit? {
        guard let fit = libraryCanvas?.panelShape(kind: shapeKind.coreName, rect: rect) else { return nil }
        return board?.fitShapeToPage(fit) ?? fit
    }

    // MARK: Handles (T11, T12)

    /// The handles of a selected shape stroke and where they sit on the page; nil when the stroke
    /// is no shape with handles, or was scaled or turned.
    func canvasShapeHandles(for stroke: InkStroke) -> ShapeHandleFrame? {
        guard !isReadOnly, let params = stroke.shape, let libraryCanvas else { return nil }
        let handles = libraryCanvas.shapeHandles(params: params)
        guard !handles.isEmpty else { return nil }
        // The centerline in the shape's own coordinates: a handle that changes nothing when it stays put.
        let still = ["radius", "p0", "amp", "tail"].compactMap { id in handles.first { $0.id == id } }.first ?? handles[0]
        guard let centerline = libraryCanvas.dragShapeHandle(params: params, id: still.id, to: still.point, all: false)?.fit.outline,
              let offset = ShapeHandleFrame.offset(strokeBox: stroke.bbox, width: CGFloat(stroke.style.width), centerline: centerline)
        else { return nil }
        return ShapeHandleFrame(handles: handles, offset: offset)
    }

    /// The handle of the selected shape under `point` (page points), within the 44 pt target.
    func canvasShapeHandle(of stroke: InkStroke, frame: ShapeHandleFrame, at point: CGPoint, radius: CGFloat) -> String? {
        guard let params = stroke.shape else { return nil }
        return libraryCanvas?.shapeHandle(params: params, at: frame.shapePoint(point), radius: Float(radius))
    }

    /// Handle `id` dragged to `point` (page points); `all` is a held finger on a corner.
    func canvasDragShapeHandle(of stroke: InkStroke, frame: ShapeHandleFrame, id: String, to point: CGPoint, all: Bool) -> InkShapeHandleDrag? {
        guard let params = stroke.shape else { return nil }
        return libraryCanvas?.dragShapeHandle(params: params, id: id, to: frame.shapePoint(point), all: all)
    }

    /// The dragged shape on the page: one undo step.
    func canvasReshape(_ id: String, fit: InkShapeFit) -> InkPageChange {
        guard let board else { return InkPageChange() }
        do {
            let change = try board.reshape(id, fit: fit)
            noteEdited(change)
            return change
        } catch {
            report(error)
            return InkPageChange()
        }
    }
}
