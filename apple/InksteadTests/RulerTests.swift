// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The ruler, set square and protractor (PEN-21, #168): the body the canvas
/// draws is the one the commit snaps to, so a stroke along any long edge on
/// screen becomes a straight line on that edge.
final class RulerTests: XCTestCase {
    private func samples(along a: CGPoint, _ b: CGPoint, outside offset: CGFloat) -> [InkSample] {
        let len = hypot(b.x - a.x, b.y - a.y)
        let (ux, uy) = ((b.x - a.x) / len, (b.y - a.y) / len)
        return (0...40).map { i in
            let t = 0.1 + 0.8 * CGFloat(i) / 40
            let wobble = offset + sin(CGFloat(i) * 0.7) * 2
            return InkSample(x: Float(a.x + (b.x - a.x) * t + uy * wobble), y: Float(a.y + (b.y - a.y) * t - ux * wobble),
                             pressure: 0.5, altitude: 1, azimuth: 0, tMs: UInt32(i * 10))
        }
    }

    private func contains(_ body: [CGPoint], _ p: CGPoint) -> Bool {
        let path = CGMutablePath()
        path.addLines(between: body)
        path.closeSubpath()
        return path.contains(p)
    }

    /// Strokes along every long side of the drawn body, just outside it.
    private func checkEdges(library: CanvasLibraryBackend, page: CanvasPageBackend) throws {
        for kind in ["ruler", "setsquare"] {
            for angle: Float in [0, 30] {
                let pose = InkRulerPose(kind: kind, x: 150, y: 200, angleDeg: angle, scale: 1)
                let body = library.rulerOutline(pose)
                XCTAssertGreaterThanOrEqual(body.count, 3, kind)
                for i in body.indices {
                    let a = body[i], b = body[(i + 1) % body.count]
                    guard hypot(b.x - a.x, b.y - a.y) > 150 else { continue }
                    var stroke = samples(along: a, b, outside: -3)
                    if stroke.contains(where: { contains(body, $0.point) }) { stroke = samples(along: a, b, outside: 3) }
                    let style = InkPenStyle(tool: .ballpoint, color: "#000000FF", width: 2)
                    let result = try page.commit(style: style, points: stroke,
                                                 options: InkCommitOptions(scribble: false, mirror: nil, ruler: pose))
                    XCTAssertEqual(result.kind, "ruled", "\(kind) \(angle)° side \(i)")
                    let preview = library.rulerStroke(stroke.map(\.point), along: pose)
                    XCTAssertEqual(preview.count, 2, "\(kind) \(angle)° side \(i): the preview follows the edge too")
                }
            }
        }
    }

    func testStubStrokesFollowEveryLongEdge() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Ruler")
        let notebook = try library.openNotebook(id: item.id)
        let first = try XCTUnwrap(try notebook.pages().first)
        let page = try XCTUnwrap(try notebook.openPage(id: first.id) as? CanvasPageBackend)
        try checkEdges(library: library, page: page)
    }

    private func stubPage() throws -> (StubLibraryBackend, CanvasPageBackend) {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Ruler")
        let notebook = try library.openNotebook(id: item.id)
        let first = try XCTUnwrap(try notebook.pages().first)
        return (library, try XCTUnwrap(try notebook.openPage(id: first.id) as? CanvasPageBackend))
    }

    /// T2: a stroke 10 mm from the edge is drawn as written.
    private func checkAwayFromTheEdge(page: CanvasPageBackend) throws {
        let pose = InkRulerPose(kind: "ruler", x: 100, y: 300, angleDeg: 0, scale: 1)
        let away = Float(Units.mm(10))
        // Above the edge, away from the body, with a wobble a ruled line would flatten.
        let stroke = (0...30).map { i in
            InkSample(x: 120 + Float(i) * 6, y: 300 - away + sin(Float(i) * 0.6) * 3, pressure: 0.5, altitude: 1, azimuth: 0,
                      tMs: UInt32(i * 10))
        }
        let style = InkPenStyle(tool: .ballpoint, color: "#000000FF", width: 2)
        let result = try page.commit(style: style, points: stroke, options: InkCommitOptions(scribble: false, mirror: nil, ruler: pose))
        XCTAssertEqual(result.kind, "stroke", "a stroke 10 mm away followed the ruler")
        let kept = try XCTUnwrap(result.change.added.first)
        XCTAssertNil(kept.shape, "a stroke 10 mm away became a line")
        XCTAssertGreaterThan(kept.bbox.height, 4, "the wobble was flattened")
        XCTAssertEqual(kept.bbox.midY, CGFloat(300 - away), accuracy: 3, "the stroke moved to the edge")
    }

    func testStubStrokeTenMillimetresAwayKeepsItsPoints() throws {
        try checkAwayFromTheEdge(page: try stubPage().1)
    }

    /// T5: turning snaps to the 15° steps near them and leaves other angles alone.
    func testTurningSnapsTo15DegreeSteps() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Ruler")
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        for (raw, snapped) in [(29.0, 30.0), (44.2, 45.0), (61.0, 60.0), (89.0, 90.0), (1.0, 0.0)] {
            XCTAssertEqual(Double(model.canvasSnapRulerAngle(CGFloat(raw))), snapped, accuracy: 0.001, "\(raw)°")
        }
        XCTAssertEqual(Double(model.canvasSnapRulerAngle(37.5)), 37.5, accuracy: 0.001, "37.5° snapped")
    }

    /// T5: an angle typed by the person is kept to 0.1°, with no snap, and the middle stays put.
    func testATypedAngleIsKept() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Ruler")
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        defer { CanvasSettings.shared.setRulerPose(nil, for: item.id) }
        CanvasSettings.shared.setRulerPose(nil, for: item.id)
        model.toggleRuler(kind: "ruler")
        let before = try XCTUnwrap(model.ruler)
        XCTAssertEqual(RulerDrag.typedAngle("37.5"), 37.5)
        XCTAssertEqual(RulerDrag.typedAngle("37,5°"), 37.5)
        XCTAssertEqual(RulerDrag.typedAngle("٣٧٫٥"), 37.5)
        XCTAssertEqual(RulerDrag.typedAngle("-30"), 330)
        XCTAssertNil(RulerDrag.typedAngle("steep"))
        model.setRulerAngle(try XCTUnwrap(RulerDrag.typedAngle("37.5")))
        let after = try XCTUnwrap(model.ruler)
        XCTAssertEqual(after.angleDeg, 37.5, accuracy: 0.001)
        func middle(_ p: InkRulerPose) -> CGPoint {
            let body = StubCanvasMath.rulerOutline(p)
            return CGPoint(x: body.map(\.x).reduce(0, +) / CGFloat(body.count), y: body.map(\.y).reduce(0, +) / CGFloat(body.count))
        }
        XCTAssertEqual(middle(after).x, middle(before).x, accuracy: 0.01)
        XCTAssertEqual(middle(after).y, middle(before).y, accuracy: 0.01)
        // Kept for the notebook, as typed.
        XCTAssertEqual(CanvasSettings.shared.rulerPose(item.id)?.angleDeg ?? 0, 37.5, accuracy: 0.001)
    }

    /// T7: dragged past the screen's edge, at least 2 cm of the ruler stays on screen.
    func testTheRulerKeepsTwoCentimetresOnScreen() {
        let screen = CGRect(x: 0, y: 0, width: 800, height: 1000)
        let start = InkRulerPose(kind: "ruler", x: 200, y: 400, angleDeg: 0, scale: 1)
        let outline: (InkRulerPose) -> [CGPoint] = { StubCanvasMath.rulerOutline($0) }
        // A move on screen is left alone.
        var moved = start
        moved.x += 100
        XCTAssertEqual(RulerDrag.limited(from: start, to: moved, visible: screen, outline: outline), moved)
        // Far off each side: 2 cm stays.
        for (dx, dy): (Float, Float) in [(3000, 0), (-3000, 0), (0, 3000), (0, -3000)] {
            var far = start
            far.x += dx
            far.y += dy
            let kept = RulerDrag.limited(from: start, to: far, visible: screen, outline: outline)
            let seen = RulerDrag.visibleSize(of: outline(kept), in: screen)
            XCTAssertTrue(RulerDrag.showsEnough(outline(kept), in: screen), "\(dx), \(dy): \(seen)")
            let across = dx != 0 ? seen.width : seen.height
            XCTAssertEqual(across, RulerDrag.keepVisible, accuracy: 1, "\(dx), \(dy): more than 2 cm stayed")
        }
        // Turned, too.
        var turned = StubCanvasMath.rulerTurned(start, to: 30)
        let from = turned
        turned.x += 3000
        XCTAssertTrue(RulerDrag.showsEnough(outline(RulerDrag.limited(from: from, to: turned, visible: screen, outline: outline)), in: screen))
    }

    /// T4: a finger moves the ruler, a palm resting on it does not.
    @MainActor
    func testAPalmDoesNotMoveTheRuler() {
        let model = PageTouchState().model
        XCTAssertTrue(RulerDrag.fingerMoves(radius: 8) { model.isPalmSized(radius: $0) })
        XCTAssertFalse(RulerDrag.fingerMoves(radius: 80) { model.isPalmSized(radius: $0) })
    }

    #if canImport(InksteadCore)
    func testCoreStrokesFollowEveryLongEdge() throws {
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "ruler-\(UUID().uuidString)")
        let data = temp.appending(path: "ruler-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let item = try library.createNotebook(title: "Ruler")
        let notebook = try library.openNotebook(id: item.id)
        let first = try XCTUnwrap(try notebook.pages().first)
        let page = try XCTUnwrap(try notebook.openPage(id: first.id) as? CanvasPageBackend)
        try checkEdges(library: library, page: page)
    }

    func testCoreStrokeTenMillimetresAwayKeepsItsPoints() throws {
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "ruler-\(UUID().uuidString)")
        let data = temp.appending(path: "ruler-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let item = try library.createNotebook(title: "Ruler")
        let notebook = try library.openNotebook(id: item.id)
        let first = try XCTUnwrap(try notebook.pages().first)
        try checkAwayFromTheEdge(page: try XCTUnwrap(try notebook.openPage(id: first.id) as? CanvasPageBackend))
    }

    /// T1 after #658: a stroke that starts 3 mm off the edge and drifts away while drawing (Ali's report on iPhone and
    /// iPad) still becomes the straight line along the edge, from start to end.
    func testCoreStrokeThatDriftsAwayIsStillRuled() throws {
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "ruler-\(UUID().uuidString)")
        let data = temp.appending(path: "ruler-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let item = try library.createNotebook(title: "Ruler")
        let notebook = try library.openNotebook(id: item.id)
        let first = try XCTUnwrap(try notebook.pages().first)
        let page = try XCTUnwrap(try notebook.openPage(id: first.id) as? CanvasPageBackend)
        let pose = InkRulerPose(kind: "ruler", x: 100, y: 300, angleDeg: 0, scale: 1)
        let start = Float(Units.mm(3)), end = Float(Units.mm(12))
        // From 3 mm above the edge to 12 mm above it, with a small wobble.
        let stroke = (0...30).map { i in
            let off = start + (end - start) * Float(i) / 30
            return InkSample(x: 120 + Float(i) * 6, y: 300 - off + sin(Float(i) * 0.6), pressure: 0.5, altitude: 1, azimuth: 0,
                             tMs: UInt32(i * 10))
        }
        let style = InkPenStyle(tool: .ballpoint, color: "#000000FF", width: 2)
        let result = try page.commit(style: style, points: stroke, options: InkCommitOptions(scribble: false, mirror: nil, ruler: pose))
        XCTAssertEqual(result.kind, "ruled", "a stroke that drifted away from the edge was not ruled")
        let line = library.rulerStroke(stroke.map(\.point), along: pose)
        XCTAssertEqual(line.count, 2, "the preview is not the straight line")
        if line.count == 2 { XCTAssertEqual(line[0].y, line[1].y, accuracy: 0.5, "the line is not along the edge") }
    }

    func testTurningKeepsTheMiddleInPlace() throws {
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "ruler-\(UUID().uuidString)")
        let data = temp.appending(path: "ruler-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let pose = InkRulerPose(kind: "ruler", x: 100, y: 100, angleDeg: 0, scale: 1)
        func middle(_ p: InkRulerPose) -> CGPoint {
            let body = library.rulerOutline(p)
            return CGPoint(x: body.map(\.x).reduce(0, +) / CGFloat(body.count), y: body.map(\.y).reduce(0, +) / CGFloat(body.count))
        }
        let turned = library.rulerTurned(pose, to: 45)
        XCTAssertEqual(turned.angleDeg, 45)
        XCTAssertEqual(middle(turned).x, middle(pose).x, accuracy: 0.01)
        XCTAssertEqual(middle(turned).y, middle(pose).y, accuracy: 0.01)
        // The stub turns the same way.
        let stub = StubCanvasMath.rulerTurned(pose, to: 45)
        XCTAssertEqual(stub.x, turned.x, accuracy: 0.01)
        XCTAssertEqual(stub.y, turned.y, accuracy: 0.01)
    }
    #endif

    // MARK: T6 paper scale

    /// T6: the length shown along the ruler is at paper scale: 10.0 cm for 10 cm of page, inches
    /// where the setting says so, the drawing scale applied, and Eastern Arabic digits when chosen.
    func testTheLengthReadsInCentimetresInchesAndEasternDigits() throws {
        let settings = CanvasSettings.shared
        let saved = (settings.rulerImperial, settings.rulerScale, settings.easternDigits)
        defer { (settings.rulerImperial, settings.rulerScale, settings.easternDigits) = saved }
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Ruler length")
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        let tenCm = Units.mm(100)
        (settings.rulerImperial, settings.rulerScale, settings.easternDigits) = (false, 1, false)
        XCTAssertEqual(model.lengthLabel(points: tenCm), "10.0 cm")
        settings.rulerImperial = true
        XCTAssertEqual(model.lengthLabel(points: 72 * 4), "4.0 in")
        (settings.rulerImperial, settings.rulerScale) = (false, 2)
        XCTAssertEqual(model.lengthLabel(points: tenCm), "20.0 cm", "the drawing scale is applied")
        (settings.rulerScale, settings.easternDigits) = (1, true)
        XCTAssertEqual(model.lengthLabel(points: tenCm), RulerLabels.digits("10.0", eastern: true) + " cm")
        XCTAssertNotEqual(model.lengthLabel(points: tenCm), "10.0 cm", "Eastern digits were not used")
    }
}

