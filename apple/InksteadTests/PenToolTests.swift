// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import UIKit
import XCTest
@testable import Inkstead

/// The pen on the iPad and iPhone (docs/spec/tools/pen.md): its picture is the core's outline (T3),
/// double tap follows the person's setting (T5), the hover circle is as wide as the line (T6) and
/// the iPhone fan shows each tool's own glyph (T8).
final class PenToolTests: XCTestCase {
    private var library: StubLibraryBackend!
    private var model: NotebookEditorModel!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Pens")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
    }

    // MARK: T5 double tap

    /// Double tap with "Follow system" does what Settings > Apple Pencil says; a fake preference
    /// stands in for the system's.
    func testDoubleTapFollowsTheSystemPreference() {
        model.selectTool(.pen(.fountain))
        model.systemDoubleTap(preferred: .switchEraser)
        XCTAssertEqual(model.tool, .eraser, "switch eraser")
        model.systemDoubleTap(preferred: .switchEraser)
        XCTAssertEqual(model.tool, .pen(.fountain), "and back to the pen")

        model.selectTool(.pen(.pencil))
        model.systemDoubleTap(preferred: .switchPrevious)
        XCTAssertEqual(model.tool, .pen(.fountain), "switch previous")

        model.systemDoubleTap(preferred: .ignore)
        XCTAssertEqual(model.tool, .pen(.fountain), "off")
        XCTAssertFalse(model.showsPenBox)

        model.systemDoubleTap(preferred: .showColorPalette)
        XCTAssertTrue(model.showsPenBox, "the color palette")
        XCTAssertEqual(model.tool, .pen(.fountain), "showing the palette changes no tool")
        model.systemDoubleTap(preferred: .showColorPalette)
        XCTAssertFalse(model.showsPenBox)
    }

    /// The app's own choice comes first; "Follow system" is the default.
    func testDoubleTapIsTheSystemsUnlessTheSettingSaysOtherwise() {
        let saved = CanvasSettings.shared.doubleTapAction
        defer { CanvasSettings.shared.doubleTapAction = saved }
        CanvasSettings.shared.doubleTapAction = "eraser"
        model.selectTool(.pen(.ballpoint))
        model.canvasPencilTap()
        XCTAssertEqual(model.tool, .eraser)
        CanvasSettings.shared.doubleTapAction = "nothing"
        model.canvasPencilTap()
        XCTAssertEqual(model.tool, .eraser)
    }

    // MARK: T6 hover

    func testTheHoverCircleIsAsWideAsTheLineAt50100And400Percent() throws {
        let width: Float = 3 * 72 / 25.4
        for zoom: CGFloat in [0.5, 1, 4] {
            let radius = try XCTUnwrap(HoverPreview.radius(tool: .pen(.ballpoint), width: width, eraserRadius: 10))
            XCTAssertEqual(HoverPreview.screenDiameter(radius: radius, zoom: zoom), CGFloat(width) * zoom, accuracy: 0.0001,
                           "at \(Int(zoom * 100)) %")
        }
        // The eraser shows its own size; tools that draw nothing show no circle.
        XCTAssertEqual(HoverPreview.radius(tool: .eraser, width: width, eraserRadius: 10), 10)
        XCTAssertNil(HoverPreview.radius(tool: .lasso, width: width, eraserRadius: 10))
        XCTAssertNil(HoverPreview.radius(tool: .text, width: width, eraserRadius: 10))
    }

    // MARK: T8 the iPhone fan

    /// The fan of `f12-fan-phone`: six tools and More, each with its own glyph from the design.
    func testTheFanShowsEachToolsOwnGlyph() {
        let fan = PhoneLayout.fanTools(model.toolbarTools)
        XCTAssertEqual(fan.count, PhoneLayout.maxTools + 1)
        XCTAssertEqual(fan.last, .more)
        XCTAssertEqual(ToolbarTool.more.icon, .tools)
        for item in fan {
            switch item.editorTool {
            case .pen(let pen)?: XCTAssertEqual(item.icon, InkIcon.forTool(pen), item.id)
            case .eraser?: XCTAssertEqual(item.icon, .eraser)
            case .lasso?: XCTAssertEqual(item.icon, .lasso)
            default: break
            }
        }
        // The four drawing pens each have a glyph of their own.
        let pens: [InkTool] = [.ballpoint, .fountain, .pencil, .highlighter]
        XCTAssertEqual(Set(pens.map { InkIcon.forTool($0) }).count, pens.count)
    }

    /// T8 (Ali, 27 Nov): the iPhone's fan shows the drawn tools as the iPad's tray does; only More tools is a glyph.
    func testEveryFanToolButMoreHasADrawing() {
        for item in PhoneLayout.fanTools(model.toolbarTools) {
            if item == .more {
                XCTAssertNil(TrayGlyph(item.icon), "More tools stays a glyph")
            } else {
                XCTAssertNotNil(TrayGlyph(item.icon), "\(item.id) has no drawing")
            }
        }
    }

    // MARK: T3 each pen's picture

    /// What the renderer draws for a ballpoint and a fountain stroke is the core's outline,
    /// filled; and the two pens give the same line different shapes.
    func testBallpointAndFountainAreDrawnAsTheCoresOutline() throws {
        let ballpoint = try stroke(.ballpoint, y: 70)
        let fountain = try stroke(.fountain, y: 130)
        for line in [ballpoint, fountain] {
            let drawn = try InkPicture.render { ctx in
                CanvasRenderer.drawStroke(line, in: ctx, context: CanvasRenderContext())
            }
            let reference = try InkPicture.render { ctx in
                ctx.addPath(Self.polygon(line.outline))
                ctx.setFillColor(CanvasRenderer.cgColor(line.style.color, opacity: Double(line.opacity)))
                ctx.fillPath(using: .winding)
            }
            XCTAssertLessThan(drawn.mismatch(reference), 0.002, "\(line.style.tool) is not the core's outline")
            XCTAssertGreaterThan(drawn.inked, 100, "\(line.style.tool) drew nothing")
        }
        let sameLine = try stroke(.fountain, y: 70)
        let a = try InkPicture.render { CanvasRenderer.drawStroke(ballpoint, in: $0, context: CanvasRenderContext()) }
        let b = try InkPicture.render { CanvasRenderer.drawStroke(sameLine, in: $0, context: CanvasRenderContext()) }
        XCTAssertNotEqual(a.inkMask, b.inkMask, "the fountain pen has the ballpoint's shape")
    }

    /// A slow wave with rising pressure, as the pen `tool` draws it through the editor.
    private func stroke(_ tool: InkTool, y: Float, altitude: Float = 1.2) throws -> InkStroke {
        model.selectTool(.pen(tool))
        let points = (0...40).map { i in
            InkSample(x: 20 + Float(i) * 4, y: y + 12 * sin(Float(i) / 6), pressure: 0.2 + 0.6 * Float(i) / 40,
                      altitude: altitude, azimuth: 0, tMs: UInt32(i * 8))
        }
        return try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: points), "no \(tool) stroke")
    }

    static func polygon(_ flat: [Float]) -> CGPath {
        let path = CGMutablePath()
        guard flat.count >= 2 else { return path }
        path.move(to: CGPoint(x: CGFloat(flat[0]), y: CGFloat(flat[1])))
        for k in 1..<(flat.count / 2) { path.addLine(to: CGPoint(x: CGFloat(flat[2 * k]), y: CGFloat(flat[2 * k + 1]))) }
        path.closeSubpath()
        return path
    }
}

/// A small RGBA picture on a page color, for comparing what the renderer draws.
struct InkPicture {
    static let size = 200
    let pixels: [UInt8]
    let page: (UInt8, UInt8, UInt8)

    /// Draws `body` at 100 % on a page of `page` (white by default), with page points as pixels
    /// from the top left, as on screen.
    static func render(page: UIColor = .white, _ body: (CGContext) -> Void) throws -> InkPicture {
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        try bytes.withUnsafeMutableBytes { raw in
            let ctx = try XCTUnwrap(CGContext(
                data: raw.baseAddress, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            ctx.setFillColor(page.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: size, height: size))
            ctx.translateBy(x: 0, y: CGFloat(size))
            ctx.scaleBy(x: 1, y: -1)
            body(ctx)
        }
        var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1, a: CGFloat = 1
        page.getRed(&r, green: &g, blue: &b, alpha: &a)
        return InkPicture(pixels: bytes, page: (UInt8(r * 255), UInt8(g * 255), UInt8(b * 255)))
    }

    /// The color at a pixel, top-left origin as the bitmap holds it.
    func at(_ x: Int, _ y: Int) -> (r: UInt8, g: UInt8, b: UInt8) {
        let k = (y * Self.size + x) * 4
        return (pixels[k], pixels[k + 1], pixels[k + 2])
    }

    /// Where the picture differs from the page.
    var inkMask: [Bool] {
        (0..<(Self.size * Self.size)).map { k in
            let p = at(k % Self.size, k / Self.size)
            return Self.distance(p, page) > 8
        }
    }

    var inked: Int { inkMask.filter { $0 }.count }

    /// The share of pixels that differ from `other` by more than a few levels.
    func mismatch(_ other: InkPicture) -> Double {
        var off = 0
        for k in 0..<(Self.size * Self.size) where Self.distance(at(k % Self.size, k / Self.size), other.at(k % Self.size, k / Self.size)) > 8 {
            off += 1
        }
        return Double(off) / Double(Self.size * Self.size)
    }

    static func distance(_ p: (r: UInt8, g: UInt8, b: UInt8), _ q: (UInt8, UInt8, UInt8)) -> Int {
        max(abs(Int(p.r) - Int(q.0)), abs(Int(p.g) - Int(q.1)), abs(Int(p.b) - Int(q.2)))
    }
}
