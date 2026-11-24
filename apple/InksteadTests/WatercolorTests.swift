// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The watercolor brush on the iPad and iPhone (PEN-34, docs/spec/tools/watercolor.md): in the pen
/// box and More tools (T1), the core's layers drawn on the page (T2), wetness and texture kept in
/// the stroke (T4, T9), the render within 2 % of the core's reference (T5), and e-ink and dark
/// pages (T7).
final class WatercolorTests: XCTestCase {
    // MARK: T1 in the pen box

    func testTheBrushIsInThePenBoxAndMoreTools() throws {
        XCTAssertTrue(InkTool.notebookPens.contains(.watercolor))
        XCTAssertFalse(InkTool.allCases.contains(.watercolor), "the M1 pen list grew")
        XCTAssertTrue(DisplaySettings.toolbarChoices.available.contains("watercolor"))
        XCTAssertEqual(InkIcon.forTool(.watercolor), .watercolor)
        XCTAssertEqual(TrayGlyph(.watercolor), .watercolor)
        XCTAssertEqual(InkTool.watercolor.name, CanvasL10n.tr("Watercolor"))
        let style = try XCTUnwrap(NotebookEditorModel.m4Styles()[.watercolor])
        XCTAssertEqual(Double(style.width), Units.mm(14), accuracy: 0.01, "the design's 14 mm")
        XCTAssertTrue(InkTool.watercolor.widthRange.contains(Double(style.width)))
        // See-through while the pen is down, as the core's stroke view (T6).
        XCTAssertEqual(StubGeometry.opacity(for: .watercolor), 0.36, accuracy: 0.001)
    }

    func testWetnessAndTextureAreThePensAndGoToTheCore() {
        let pen = InkPenStyle(tool: .watercolor, color: "#2F6FD0FF", width: 40)
        XCTAssertEqual(pen.wetness, 0.5, "Medium is the default")
        XCTAssertTrue(pen.texture, "the paper texture is on by default")
        #if canImport(InksteadCore)
        var wet = pen
        wet.wetness = 1
        wet.texture = false
        XCTAssertEqual(wet.core.wetness, 1)
        XCTAssertFalse(wet.core.texture)
        XCTAssertEqual(wet.core.tool, .watercolor)
        XCTAssertEqual(InkTool(PenTool.watercolor), .watercolor)
        XCTAssertEqual(InksteadCore.watercolorWetnessSteps(), [0, 0.5, 1])
        #endif
    }

    // MARK: T2 the layers

    /// A straight band 24 pt wide, as the core's own test draws it.
    private static let band: [Float] = [20, 38, 160, 38, 160, 62, 20, 62]

    private static let paint = InkWatercolorPaint(
        color: "#1F5FBFFF", bodyAlpha: 0.36, edgeAlpha: 0.26, edgeWidthPt: 3.36, bleedPt: 2.88, bleedAlpha: 0.15,
        textureStrength: 0, stamps: []
    )

    func testTheRimIsDarkerThanTheMiddleAndTheBleedShowsOutside() throws {
        let (w, h) = (180, 100)
        let alpha = try XCTUnwrap(WatercolorRenderer.coverage(
            Self.band, paint: Self.paint, tile: .flat, rect: CGRect(x: 0, y: 0, width: 180, height: 100), width: w, height: h
        ))
        func at(_ x: Int, _ y: Int) -> Float { alpha[y * w + x] }
        XCTAssertEqual(at(90, 5), 0, accuracy: 0.001, "paint far from the stroke")
        XCTAssertGreaterThan(at(90, 50), 0.3, "the body is see-through paint")
        XCTAssertLessThan(at(90, 50), 0.6)
        XCTAssertGreaterThan(at(90, 39), at(90, 50), "the rim is no darker than the middle")
        XCTAssertGreaterThan(at(90, 64), 0, "no bleed just outside the outline")
        XCTAssertLessThan(at(90, 64), at(90, 50))
    }

    func testPoolsDarkenOnlyInsideAndThePaperChangesTheAlpha() throws {
        var paint = Self.paint
        paint.stamps = [90, 50, 8, 0.5, 90, 20, 8, 0.5]
        let rect = CGRect(x: 0, y: 0, width: 180, height: 100)
        let plain = try XCTUnwrap(WatercolorRenderer.coverage(Self.band, paint: Self.paint, tile: .flat, rect: rect, width: 180, height: 100))
        let pooled = try XCTUnwrap(WatercolorRenderer.coverage(Self.band, paint: paint, tile: .flat, rect: rect, width: 180, height: 100))
        XCTAssertGreaterThan(pooled[50 * 180 + 90], plain[50 * 180 + 90], "a pool inside darkens the paint")
        XCTAssertEqual(pooled[20 * 180 + 90], plain[20 * 180 + 90], accuracy: 0.0001, "a pool outside the outline shows")
        // The paper: a light cell takes more paint than a dark one.
        var tile = InkWatercolorTile.flat
        tile.values[0] = 255
        tile.values[1] = 0
        paint.stamps = []
        paint.textureStrength = 0.35
        let textured = try XCTUnwrap(WatercolorRenderer.coverage(
            [0, 0, 1.5, 0, 1.5, 0.75, 0, 0.75], paint: paint, tile: tile, rect: CGRect(x: 0, y: 0, width: 1.5, height: 0.75), width: 2, height: 1
        ))
        XCTAssertGreaterThan(textured[0], textured[1])
    }

    func testTheBlurSpreadsEvenlyAndKeepsThePaint() {
        let (w, h) = (21, 21)
        var a = [Float](repeating: 0, count: w * h)
        a[10 * w + 10] = 1
        WatercolorRenderer.blur(&a, w, h, sigma: 2)
        XCTAssertEqual(a.reduce(0, +), 1, accuracy: 0.01)
        XCTAssertEqual(a[10 * w + 7], a[10 * w + 13], accuracy: 0.0001)
        XCTAssertEqual(a[7 * w + 10], a[13 * w + 10], accuracy: 0.0001)
        XCTAssertGreaterThan(a[10 * w + 10], a[10 * w + 12])
    }

    func testTheTileRepeatsFromThePageCorner() {
        var tile = InkWatercolorTile.flat
        tile.values[0] = 200
        XCTAssertEqual(tile.value(x: 0.1, y: 0.1), 200.0 / 255, accuracy: 0.001)
        XCTAssertEqual(tile.value(x: 0.1 + 48, y: 0.1 - 48), 200.0 / 255, accuracy: 0.001, "one tile is 64 cells of 0.75 pt")
        XCTAssertEqual(tile.value(x: 1, y: 0.1), 128.0 / 255, accuracy: 0.001)
    }

    // MARK: T5 the same on every platform

    /// The app's render of a stroke against the core's reference render: under 2 % of the pixels
    /// may differ. Needs the core.
    func testTheRenderIsWithinTwoPercentOfTheCoresReference() throws {
        #if canImport(InksteadCore)
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "watercolor-\(UUID().uuidString)")
        let data = temp.appending(path: "watercolor-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let item = try library.createNotebook(title: "Watercolor")
        let notebook = try library.openNotebook(id: item.id)
        let info = try XCTUnwrap(try notebook.pages().first)
        let page = try XCTUnwrap(try notebook.openPage(id: info.id) as? CanvasPageBackend)
        let pen = InkPenStyle(tool: .watercolor, color: "#2F6FD0FF", width: Float(Units.mm(14)))
        let points = (0...40).map { i in
            InkSample(x: 60 + Float(i) * 1.5, y: 60 + 4 * sin(Float(i) / 8), pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(i * 8))
        }
        let result = try page.commit(style: pen, points: points, options: InkCommitOptions(scribble: false, mirror: nil, ruler: nil))
        let stroke = try XCTUnwrap(result.change.added.first)
        XCTAssertNotNil(try page.watercolorPaint(stroke.id, darkPage: false, eInk: false))
        XCTAssertNil(try page.watercolorPaint(stroke.id + "x", darkPage: false, eInk: false), "a stroke that isn't there has no paint")

        let size = CGSize(width: 180, height: 120)
        let scale: CGFloat = 2
        let (w, h) = (Int(size.width * scale), Int(size.height * scale))
        let reference = try XCTUnwrap(try page.watercolorReference(stroke.id, origin: .zero, width: w, height: h, scale: Float(scale), darkPage: false))
        var context = CanvasRenderContext()
        context.watercolorPaint = { id, dark in (try? page.watercolorPaint(id, darkPage: dark, eInk: false)) ?? nil }
        context.watercolorTile = library.watercolorTile()
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ui in
            UIColor(white: 1, alpha: 1).setFill()
            ui.fill(CGRect(origin: .zero, size: size))
            CanvasRenderer.drawStroke(stroke, in: ui.cgContext, context: context)
        }
        let cg = try XCTUnwrap(image.cgImage)
        XCTAssertEqual(cg.width, w)
        let ctx = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        let mine = Data(bytes: try XCTUnwrap(ctx.data), count: w * h * 4)
        // The stroke shows at all: the middle is paint, not paper.
        let middle = (Int(60 * scale) * w + Int(90 * scale)) * 4
        XCTAssertLessThan(mine[middle], 240, "no paint in the middle of the stroke")
        let diff = library.watercolorImageDiff(mine, reference, tolerance: 12)
        XCTAssertLessThan(diff, 0.02, "\(diff * 100) % of the pixels differ from the core's render")
        #else
        throw XCTSkip("needs the core")
        #endif
    }

    // MARK: T7 e-ink and dark pages

    /// T7: in e-ink mode the page's paint for a stroke is a flat tint (no rim, bleed, pools or
    /// paper), drawn evenly; on a dark page the color is lighter. With the core when it is linked,
    /// else the stub, which follows the same rules.
    func testEInkIsAFlatTintAndADarkPageLightensThePaint() throws {
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "watercolor-t7-\(UUID().uuidString)")
        let data = temp.appending(path: "watercolor-t7-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        #if canImport(InksteadCore)
        let library: LibraryBackend = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        #else
        let library: LibraryBackend = StubLibraryBackend()
        #endif
        let item = try library.createNotebook(title: "Watercolor T7")
        let notebook = try library.openNotebook(id: item.id)
        let info = try XCTUnwrap(try notebook.pages().first)
        let page = try XCTUnwrap(try notebook.openPage(id: info.id) as? CanvasPageBackend)
        let pen = InkPenStyle(tool: .watercolor, color: "#2F6FD0FF", width: Float(Units.mm(14)))
        let points = (0...40).map { i in
            InkSample(x: 60 + Float(i) * 1.5, y: 60, pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(i * 8))
        }
        let result = try page.commit(style: pen, points: points, options: InkCommitOptions(scribble: false, mirror: nil, ruler: nil))
        let id = try XCTUnwrap(result.change.added.first?.id)

        let eInk = try XCTUnwrap(try page.watercolorPaint(id, darkPage: false, eInk: true))
        XCTAssertEqual(eInk.edgeAlpha, 0, "no rim in e-ink")
        XCTAssertEqual(eInk.bleedPt, 0, "no bleed in e-ink")
        XCTAssertEqual(eInk.textureStrength, 0, "no paper in e-ink")
        XCTAssertTrue(eInk.stamps.isEmpty, "no pools in e-ink")
        XCTAssertGreaterThan(eInk.bodyAlpha, 0)
        // Drawn, the tint is even: the edge is no darker than the middle.
        let alpha = try XCTUnwrap(WatercolorRenderer.coverage(
            Self.band, paint: eInk, tile: .flat, rect: CGRect(x: 0, y: 0, width: 180, height: 100), width: 180, height: 100
        ))
        let middle = alpha[50 * 180 + 90]
        let nearEdge = alpha[40 * 180 + 90]
        XCTAssertEqual(Double(nearEdge), Double(middle), accuracy: 0.02, "the e-ink tint has a rim")

        let light = try XCTUnwrap(try page.watercolorPaint(id, darkPage: false, eInk: false))
        let dark = try XCTUnwrap(try page.watercolorPaint(id, darkPage: true, eInk: false))
        let l = try XCTUnwrap(InkColor(hex: light.color))
        let d = try XCTUnwrap(InkColor(hex: dark.color))
        XCTAssertGreaterThan(d.red + d.green + d.blue, l.red + l.green + l.blue, "a dark page did not lighten the paint")
        XCTAssertGreaterThan(light.edgeAlpha, 0, "a light page lost its rim")
    }

    /// A pan reuses each stroke's mask: only the zoom is in its cache key, not where the page sits.
    func testAPanReusesTheMasksAndAZoomMakesNewOnes() {
        let here = CGAffineTransform(a: 2, b: 0, c: 0, d: -2, tx: 0, ty: 1600)
        let panned = CGAffineTransform(a: 2, b: 0, c: 0, d: -2, tx: -340, ty: 1210)
        let zoomed = CGAffineTransform(a: 3, b: 0, c: 0, d: -3, tx: 0, ty: 1600)
        XCTAssertEqual(WatercolorRenderer.cacheKey("s-1", device: here), WatercolorRenderer.cacheKey("s-1", device: panned))
        XCTAssertNotEqual(WatercolorRenderer.cacheKey("s-1", device: here), WatercolorRenderer.cacheKey("s-1", device: zoomed))
    }
}

