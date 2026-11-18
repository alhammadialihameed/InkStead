// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead

/// The pencil's tilt on the iPad (docs/spec/tools/pencil.md): a tilted pencil is drawn wider (T2),
/// and the hover circle shows the width the tilt will give (T4).
final class PencilToolTests: XCTestCase {
    private var model: NotebookEditorModel!

    override func setUpWithError() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Pencil")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
    }

    private func radians(_ degrees: CGFloat) -> CGFloat { degrees * .pi / 180 }

    func testTheTiltFactorFollowsTheCore() {
        XCTAssertEqual(HoverPreview.pencilTiltFactor(altitude: radians(90)), 1, accuracy: 1e-6)
        XCTAssertEqual(HoverPreview.pencilTiltFactor(altitude: radians(30)), 1, accuracy: 1e-6)
        XCTAssertEqual(HoverPreview.pencilTiltFactor(altitude: radians(10)), 3, accuracy: 1e-6)
        XCTAssertEqual(HoverPreview.pencilTiltFactor(altitude: 0), 4, accuracy: 1e-6)
        // A pen without tilt draws the upright line.
        XCTAssertEqual(HoverPreview.pencilTiltFactor(altitude: nil), 1)
        XCTAssertEqual(HoverPreview.pencilTiltFactor(altitude: -1), 1)
    }

    /// T2: the dry layer draws a pencil held at 10° wider than one held at 80°.
    func testATiltedPencilIsDrawnWiderThanAnUprightOne() throws {
        let upright = try stroke(y: 70, altitude: radians(80))
        let tilted = try stroke(y: 130, altitude: radians(10))
        let a = try InkPicture.render { CanvasRenderer.drawStroke(upright, in: $0, context: CanvasRenderContext()) }.inked
        let b = try InkPicture.render { CanvasRenderer.drawStroke(tilted, in: $0, context: CanvasRenderContext()) }.inked
        XCTAssertGreaterThan(a, 50, "the upright pencil drew nothing")
        XCTAssertGreaterThan(b, 2 * a, "the tilted pencil covers \(b) px, the upright one \(a) px")
    }

    /// T4: the hover circle of a tilted pencil is as wide as the line it will draw; upright, and for
    /// the other pens, it is the pen's width.
    func testTheHoverCircleShowsTheTiltedWidth() throws {
        let width: Float = 2
        let tilted = try XCTUnwrap(HoverPreview.radius(tool: .pen(.pencil), width: width, eraserRadius: 5, altitude: radians(10)))
        XCTAssertEqual(HoverPreview.screenDiameter(radius: tilted, zoom: 1), 3 * CGFloat(width), accuracy: 1e-5)
        let upright = try XCTUnwrap(HoverPreview.radius(tool: .pen(.pencil), width: width, eraserRadius: 5, altitude: radians(70)))
        XCTAssertEqual(2 * upright, CGFloat(width), accuracy: 1e-5)
        let unknown = try XCTUnwrap(HoverPreview.radius(tool: .pen(.pencil), width: width, eraserRadius: 5))
        XCTAssertEqual(2 * unknown, CGFloat(width), accuracy: 1e-5)
        let ballpoint = try XCTUnwrap(HoverPreview.radius(tool: .pen(.ballpoint), width: width, eraserRadius: 5, altitude: radians(10)))
        XCTAssertEqual(2 * ballpoint, CGFloat(width), accuracy: 1e-5)
    }

    private func stroke(y: Float, altitude: CGFloat) throws -> InkStroke {
        model.selectTool(.pen(.pencil))
        let points = (0...40).map { i in
            InkSample(x: 20 + Float(i) * 4, y: y + 12 * sin(Float(i) / 6), pressure: 0.5,
                      altitude: Float(altitude), azimuth: 0, tMs: UInt32(i * 8))
        }
        return try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: points), "no pencil stroke")
    }
}
