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
}
