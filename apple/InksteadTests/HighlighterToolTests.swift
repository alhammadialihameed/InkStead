// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import UIKit
import XCTest
@testable import Inkstead

/// The highlighter on the iPad (docs/spec/tools/highlighter.md): under the ink even when added
/// later or moved (T1), one color where it crosses itself (T2), screened on a dark page (T3).
final class HighlighterToolTests: XCTestCase {
    private var model: NotebookEditorModel!

    override func setUpWithError() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Highlights")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
    }

    private func line(_ corners: [(Float, Float)]) -> [InkSample] {
        var out: [InkSample] = []
        for k in 0..<(corners.count - 1) {
            let (x0, y0) = corners[k]
            let (x1, y1) = corners[k + 1]
            for i in 0..<20 {
                let t = Float(i) / 20
                out.append(InkSample(x: x0 + (x1 - x0) * t, y: y0 + (y1 - y0) * t, pressure: 0.5, altitude: 1.2, azimuth: 0,
                                     tMs: UInt32((k * 20 + i) * 8)))
            }
        }
        let last = corners[corners.count - 1]
        out.append(InkSample(x: last.0, y: last.1, pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(corners.count * 20 * 8)))
        return out
    }

    private func draw(_ tool: InkTool, _ corners: [(Float, Float)]) throws -> InkStroke {
        model.selectTool(.pen(tool))
        return try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: line(corners)), "no \(tool) stroke")
    }

    /// The page as the canvas draws it: layer groups in z order, then the renderer.
    private func page(_ strokes: [InkStroke], context: CanvasRenderContext = CanvasRenderContext(),
                      color: UIColor = .white) throws -> InkPicture {
        var byID: [String: InkStroke] = [:]
        var sequence: [String: Int] = [:]
        for (k, stroke) in strokes.enumerated() {
            byID[stroke.id] = stroke
            sequence[stroke.id] = k
        }
        let groups = CanvasRenderer.groups(strokes: byID, objects: [:], sequence: sequence, layers: [], hidden: [])
        return try InkPicture.render(page: color) { CanvasRenderer.draw(groups, in: $0, context: context) }
    }

    /// T1: ink, then a highlight across it. Where they cross, the ink keeps its own color; also
    /// after the highlight is moved with the lasso, which gives it a z above the ink.
    func testAHighlightAddedAfterTheInkIsDrawnUnderIt() throws {
        // At x 100.5 the line covers the whole pixel column 100, so no edge pixel is measured.
        var ink = try draw(.ballpoint, [(100.5, 40), (100.5, 160)])
        var highlight = try draw(.highlighter, [(30, 100), (150, 100)])
        ink.z = "a0"
        highlight.z = "a1"
        let inkAlone = try page([ink]).at(100, 60)
        XCTAssertGreaterThan(InkPicture.distance(inkAlone, (255, 255, 255)), 100, "no ink at (100, 60)")
        let both = try page([ink, highlight])
        XCTAssertLessThanOrEqual(InkPicture.distance(both.at(100, 100), inkAlone), 6, "the highlight is drawn over the ink")
        XCTAssertGreaterThan(InkPicture.distance(both.at(60, 100), (255, 255, 255)), 8, "no highlight at (60, 100)")

        // Moved 20 pt to the right with the lasso: a new place and a z above everything.
        var moved = highlight
        moved.z = "a9"
        moved.outline = stride(from: 0, to: highlight.outline.count, by: 2).flatMap { [highlight.outline[$0] + 20, highlight.outline[$0 + 1]] }
        moved.bbox = highlight.bbox.offsetBy(dx: 20, dy: 0)
        let after = try page([ink, moved])
        XCTAssertLessThanOrEqual(InkPicture.distance(after.at(100, 100), inkAlone), 6, "after the move the highlight is over the ink")
    }

    /// T2: an X drawn in one highlighter stroke has the same color at its crossing as on its arms.
    func testASelfCrossingHighlightHasOneColor() throws {
        let highlight = try draw(.highlighter, [(40, 40), (160, 160), (160, 40), (40, 160)])
        let picture = try page([highlight])
        let once = picture.at(70, 70)
        XCTAssertGreaterThan(InkPicture.distance(once, (255, 255, 255)), 8, "no highlight at (70, 70)")
        XCTAssertLessThanOrEqual(InkPicture.distance(picture.at(100, 100), (once.r, once.g, once.b)), 3,
                                 "the crossing is darker than the arms")
    }

    /// T3: on a dark page the highlight is screened onto the paper; on a light page it is drawn
    /// normally, and ink is never screened.
    func testAHighlightIsScreenedOnADarkPage() throws {
        let highlight = try draw(.highlighter, [(30, 100), (170, 100)])
        let ink = try draw(.ballpoint, [(30, 140), (170, 140)])
        XCTAssertEqual(CanvasRenderer.highlightBlend(highlight, darkPage: true), .screen)
        XCTAssertEqual(CanvasRenderer.highlightBlend(highlight, darkPage: false), .normal)
        XCTAssertEqual(CanvasRenderer.highlightBlend(ink, darkPage: true), .normal)

        let paper = UIColor(red: 0x1E / 255, green: 0x25 / 255, blue: 0x26 / 255, alpha: 1)
        var dark = CanvasRenderContext()
        dark.darkPage = true
        let screened = try page([highlight], context: dark, color: paper).at(100, 100)
        let plain = try page([highlight], color: paper).at(100, 100)
        let bare = try page([], color: paper).at(100, 100)
        XCTAssertGreaterThan(Int(screened.r) + Int(screened.g) + Int(screened.b), Int(bare.r) + Int(bare.g) + Int(bare.b) + 60,
                             "the highlight does not show on the dark page")
        // Screening lifts every channel at least as much as plain drawing does.
        XCTAssertGreaterThanOrEqual(Int(screened.r) + Int(screened.g) + Int(screened.b), Int(plain.r) + Int(plain.g) + Int(plain.b))
    }
}
