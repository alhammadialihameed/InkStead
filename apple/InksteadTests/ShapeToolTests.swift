// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// Shapes on the iPad and iPhone (docs/spec/tools/shapes.md): a held round stroke becomes a circle
/// (T1), the five basic shapes from recorded points (T2), the shape tool's drag and a held finger
/// (T5), and the last styling per shape (T6).
final class ShapeToolTests: XCTestCase {
    private var model: NotebookEditorModel!

    override func setUpWithError() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Shapes")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
    }

    /// The five basic shapes as recorded points in page points (#179), and the kinds each may become.
    static let five: [(name: String, points: [CGPoint], kinds: Set<String>)] = {
        func polyline(_ corners: [CGPoint], _ perSide: Int) -> [CGPoint] {
            zip(corners, corners.dropFirst()).flatMap { a, b in
                (0..<perSide).map { k in
                    CGPoint(x: a.x + (b.x - a.x) * CGFloat(k) / CGFloat(perSide), y: a.y + (b.y - a.y) * CGFloat(k) / CGFloat(perSide))
                }
            } + [corners.last!]
        }
        let circle = (0...60).map { k -> CGPoint in
            let a = 2 * CGFloat.pi * CGFloat(k) / 60
            return CGPoint(x: 300 + 80 * cos(a), y: 400 + 80 * sin(a))
        }
        return [
            ("line", polyline([CGPoint(x: 100, y: 200), CGPoint(x: 400, y: 215)], 40), ["line"]),
            ("circle", circle, ["circle", "ellipse"]),
            ("rectangle", polyline([CGPoint(x: 150, y: 550), CGPoint(x: 400, y: 550), CGPoint(x: 400, y: 680),
                                    CGPoint(x: 150, y: 680), CGPoint(x: 150, y: 550)], 20), ["rectangle", "square"]),
            ("triangle", polyline([CGPoint(x: 300, y: 700), CGPoint(x: 400, y: 860), CGPoint(x: 200, y: 860),
                                   CGPoint(x: 300, y: 700)], 25), ["polygon", "triangle"]),
            ("arrow", polyline([CGPoint(x: 100, y: 120), CGPoint(x: 400, y: 120), CGPoint(x: 370, y: 105)], 40), ["arrow"]),
        ]
    }()

    static func samples(_ points: [CGPoint]) -> [InkSample] {
        points.enumerated().map { k, p in
            InkSample(x: Float(p.x), y: Float(p.y), pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(k * 8))
        }
    }

    // MARK: T1 hold to shape

    func testAHeldRoundStrokeBecomesACircle() throws {
        model.selectTool(.pen(.ballpoint))
        let circle = try XCTUnwrap(Self.five.first { $0.name == "circle" })
        let fit = try XCTUnwrap(model.canvasRecognizeShape(style: model.activePenStyle, points: Self.samples(circle.points)),
                                "the held round stroke is no shape")
        XCTAssertTrue(circle.kinds.contains(fit.kind), fit.kind)
        let change = model.canvasAddShape(fit, style: model.activePenStyle)
        XCTAssertEqual(change.added.count, 1)
        XCTAssertNotNil(change.added.first?.shape, "the page got a plain stroke")
    }

    // MARK: T2 the five, with the core

    func testTheFiveBasicShapesAreRecognizedByTheCore() throws {
        #if canImport(InksteadCore)
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "shapes-\(UUID().uuidString)")
        let data = temp.appending(path: "shapes-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let pen = InkPenStyle(tool: .ballpoint, color: "#1A1A1A", width: Float(Units.mm(0.5)), opacity: 1)
        for shape in Self.five {
            let fit = library.recognizeShape(style: pen, points: Self.samples(shape.points), always: false)
            XCTAssertTrue(shape.kinds.contains(fit?.kind ?? "none"), "\(shape.name) became \(fit?.kind ?? "nothing")")
        }
        #else
        throw XCTSkip("needs the core")
        #endif
    }

    // MARK: T5 the shape tool

    func testAPanelDragDrawsCornerToCornerAndAHeldFingerMakesItSquare() throws {
        let start = CGPoint(x: 100, y: 100)
        let end = CGPoint(x: 300, y: 160)
        XCTAssertEqual(ShapeDrag.rect(from: start, to: end, behavior: .nothing), CGRect(x: 100, y: 100, width: 200, height: 60))
        let square = ShapeDrag.rect(from: start, to: end, behavior: .keepProportions)
        XCTAssertEqual(square.width, square.height, "a held finger keeps proportions")
        XCTAssertEqual(square.width, 200)
        XCTAssertEqual(square.origin, start)
        // Up and to the left, the square still starts where the pen went down.
        let back = ShapeDrag.rect(from: start, to: CGPoint(x: 40, y: 80), behavior: .keepProportions)
        XCTAssertEqual(back, CGRect(x: 40, y: 40, width: 60, height: 60))
        XCTAssertEqual(ShapeDrag.rect(from: start, to: end, behavior: .fromCenter), CGRect(x: -100, y: 40, width: 400, height: 120))

        model.selectTool(.shape)
        model.shapeKind = .rectangle
        let fit = try XCTUnwrap(model.canvasPanelShape(in: square))
        XCTAssertEqual(fit.kind, "rectangle")
        let change = model.canvasAddShape(fit, style: model.activePenStyle)
        let box = try XCTUnwrap(change.added.first?.bbox)
        XCTAssertEqual(box.width, box.height, accuracy: 1, "the square came out \(box)")
    }

    // MARK: T6 styling

    func testTheLastStylingPerShapeIsRemembered() {
        model.selectTool(.shape)
        model.shapeKind = .rectangle
        model.shapeFill = "#FFE08A"
        model.shapeLineStyle = .dashed
        model.shapeKind = .arrow
        XCTAssertNil(model.shapeFill, "a new kind starts without a fill")
        XCTAssertEqual(model.shapeLineStyle, .solid)
        model.shapeHeads = "end"
        model.shapeKind = .rectangle
        XCTAssertEqual(model.shapeFill, "#FFE08A")
        XCTAssertEqual(model.shapeLineStyle, .dashed)
        XCTAssertEqual(model.shapeHeads, "none")
        XCTAssertEqual(model.activePenStyle.fill, "#FFE08A", "the shape tool does not draw with the remembered fill")
        model.shapeKind = .arrow
        XCTAssertEqual(model.shapeHeads, "end")
        XCTAssertEqual(model.activePenStyle.heads, "end")
    }
}
