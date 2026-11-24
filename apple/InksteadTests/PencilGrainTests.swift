// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

final class PencilGrainTests: XCTestCase {
    /// core/crates/inkstead-core/src/ink/grain.rs: shaders_can_check_themselves_against_these_values
    func testMatchesTheCoresReferenceValues() {
        XCTAssertEqual(PencilGrain.seed(""), 0x811c_9dc5)
        let seed = PencilGrain.seed("s-test")
        XCTAssertEqual(seed, 0xf529_8b5d)
        let cells = [(0.0, 0.0), (0.5, 0.0), (0.0, 0.5), (123.4, 567.8)].map {
            Int((PencilGrain.at(seed, x: $0.0, y: $0.1) * 16_777_215).rounded())
        }
        XCTAssertEqual(cells, [4_058_969, 7_832_548, 12_091_307, 5_114_111])
    }

    func testTheGrainSitsOnThePaper() {
        let seed = PencilGrain.seed("s-test")
        XCTAssertEqual(PencilGrain.at(seed, x: 10, y: 20), PencilGrain.at(seed, x: 10.49, y: 20.49))
        XCTAssertNotEqual(PencilGrain.at(seed, x: -0.25, y: -0.25), PencilGrain.at(seed, x: 0.25, y: 0.25))
    }

    /// The mask the canvas draws the pencil through: in a UIKit (y down) context, each cell shows
    /// the core's grain for that cell, not the row mirrored.
    func testTheMaskShowsEachCellsGrainOnTheCanvas() throws {
        let box = CGRect(x: 10, y: 20, width: 20, height: 12)
        let grain = try XCTUnwrap(PencilGrain.mask(strokeId: "s-grain", box: box))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2 // one pixel per 0.5 pt cell
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40), format: format).image { context in
            let ctx = context.cgContext
            ctx.clip(to: grain.rect, mask: grain.image)
            ctx.setFillColor(UIColor.black.cgColor)
            ctx.fill(grain.rect)
        }
        let cg = try XCTUnwrap(image.cgImage)
        let ctx = try XCTUnwrap(CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
                                          space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        let data = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
        let seed = PencilGrain.seed("s-grain")
        var checked = 0
        for (x, y) in [(12.25, 22.25), (20.75, 25.25), (28.25, 30.75), (15.75, 21.25), (25.25, 28.25)] {
            let expected = PencilGrain.at(seed, x: x, y: y)
            let px = Int(x * 2), py = Int(y * 2)
            let alpha = Float(data[(py * cg.width + px) * 4 + 3]) / 255
            XCTAssertEqual(alpha, expected, accuracy: 0.03, "cell at (\(x), \(y))")
            checked += 1
        }
        XCTAssertEqual(checked, 5)
    }

    /// The wet pencil's grain (pencil T3): a block is one pixel per cell, rows top to bottom as a
    /// layer shows them, each pixel the stroke's color at the core's grain for that cell.
    func testAWetBlockHoldsEachCellsGrainTopToBottom() throws {
        let seed = PencilGrain.seed("s-wet")
        let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
        let image = try XCTUnwrap(PencilGrain.block(seed: seed, x: 1, y: -2, color: red))
        XCTAssertEqual(image.width, PencilGrain.blockCells)
        XCTAssertEqual(image.height, PencilGrain.blockCells)
        let data = try XCTUnwrap(image.dataProvider?.data) as Data
        let n = PencilGrain.blockCells
        for (i, j) in [(0, 0), (5, 0), (0, 7), (127, 127), (64, 3)] {
            // Block (1, -2) starts at 64 pt, -128 pt; cell (i, j) of it is at its centre.
            let x = 64 + (Double(i) + 0.5) * PencilGrain.cellPt
            let y = -128 + (Double(j) + 0.5) * PencilGrain.cellPt
            let expected = Double(PencilGrain.at(seed, x: x, y: y))
            let k = (j * n + i) * 4
            XCTAssertEqual(Double(data[k + 3]) / 255, expected, accuracy: 0.003, "alpha of cell (\(i), \(j))")
            XCTAssertEqual(Double(data[k]) / 255, expected, accuracy: 0.003, "red, premultiplied, of cell (\(i), \(j))")
            XCTAssertEqual(data[k + 1], 0)
            XCTAssertEqual(data[k + 2], 0)
        }
        XCTAssertEqual(PencilGrain.blockRect(x: 1, y: -2), CGRect(x: 64, y: -128, width: 64, height: 64))
    }

    /// The wet pencil gets its grain block by block as it reaches new paper, never twice for the
    /// same block; other pens get none.
    /// A kept pencil stroke too big for one grain image (here 520 pt square, about 1.08 M cells) is
    /// drawn in pieces along the blocks, each the core's grain for its cells; before, it was a plain
    /// fill while the wet stroke had shown its grain.
    func testABigKeptPencilStrokeKeepsItsGrainInPieces() throws {
        let box = CGRect(x: 40, y: 60, width: 520, height: 520)
        XCTAssertNil(PencilGrain.mask(strokeId: "s-big", box: box), "one image does not hold it")
        let pieces = try XCTUnwrap(PencilGrain.pieces(of: box))
        XCTAssertGreaterThan(pieces.count, 1)
        XCTAssertEqual(pieces.reduce(CGRect.null) { $0.union($1) }, box)
        let seed = PencilGrain.seed("s-big")
        for (x, y) in [(41.25, 61.25), (300.75, 299.25), (559.25, 579.75)] {
            let piece = try XCTUnwrap(pieces.first { $0.contains(CGPoint(x: x, y: y)) })
            let grain = try XCTUnwrap(PencilGrain.mask(strokeId: "s-big", box: piece))
            // The mask's rows run bottom to top; one pixel per 0.5 pt cell.
            let cg = grain.image
            let ctx = try XCTUnwrap(CGContext(data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            let data = try XCTUnwrap(ctx.data).assumingMemoryBound(to: UInt8.self)
            let i = Int((x - Double(grain.rect.minX)) / PencilGrain.cellPt)
            let jTop = Int((y - Double(grain.rect.minY)) / PencilGrain.cellPt)
            // The bitmap context's first row is the image's top row, which is the mask's last (bottom-to-top) row.
            let value = Float(data[(cg.height - 1 - jTop) * cg.width + i]) / 255
            XCTAssertEqual(value, PencilGrain.at(seed, x: x, y: y), accuracy: 0.01, "cell at (\(x), \(y))")
        }
    }

    /// The wet and the kept pencil keep their grain up to the same size (16 blocks a side, 1,024 pt, as
    /// on Android) and are plain past it, so a stroke never changes look when the pen lifts.
    func testTheWetAndKeptPencilShareOneGrainLimit() {
        let layer = WetInkLayer()
        layer.begin(color: UIColor.darkGray.cgColor, transforms: [.identity], grainSeed: PencilGrain.seed("s-wide"))
        let band: (Float, Float, Float) -> [Float] = { x0, x1, y in [x0, y, x1, y, x1, y + 3, x0, y + 3] }
        layer.add(piece: band(10, 1000, 10))
        XCTAssertTrue(layer.grained)
        XCTAssertNotNil(PencilGrain.pieces(of: CGRect(x: 10, y: 10, width: 990, height: 3)))
        layer.add(piece: band(1000, 1040, 10))
        XCTAssertFalse(layer.grained, "past 16 blocks the wet stroke is plain")
        XCTAssertEqual(layer.grainBlockCount, 16)
        XCTAssertNil(PencilGrain.pieces(of: CGRect(x: 10, y: 10, width: 1030, height: 3)), "and so is the kept one")
    }

    func testTheWetPencilGetsItsGrainAsItReachesNewPaper() {
        let layer = WetInkLayer()
        layer.begin(color: UIColor.darkGray.cgColor, transforms: [.identity], grainSeed: PencilGrain.seed("s-wet"))
        let band: (Float, Float, Float) -> [Float] = { x0, x1, y in [x0, y, x1, y, x1, y + 3, x0, y + 3] }
        layer.add(piece: band(10, 150, 10))
        XCTAssertEqual(layer.grainBlockCount, 3)
        XCTAssertEqual(layer.grainRect, CGRect(x: 0, y: 0, width: 192, height: 64))
        layer.add(piece: band(20, 120, 20))
        XCTAssertEqual(layer.grainBlockCount, 3)
        layer.setLive(band(150, 160, 70))
        XCTAssertEqual(layer.grainBlockCount, 4)
        XCTAssertEqual(layer.grainRect, CGRect(x: 0, y: 0, width: 192, height: 128))
        layer.clear()
        XCTAssertEqual(layer.grainBlockCount, 0)
        layer.begin(color: UIColor.black.cgColor, transforms: [.identity])
        layer.add(piece: band(10, 150, 10))
        XCTAssertEqual(layer.grainBlockCount, 0)
    }

    /// The zoom window shows the wet pencil's grain too: the layer hands over each block it made, with
    /// its page rect, and a new stroke starts with none.
    func testTheZoomWindowGetsTheWetPencilsGrain() {
        let layer = WetInkLayer()
        layer.begin(color: UIColor.darkGray.cgColor, transforms: [.identity], grainSeed: PencilGrain.seed("s-zoom"))
        let first = layer.generation
        let band: (Float, Float, Float) -> [Float] = { x0, x1, y in [x0, y, x1, y, x1, y + 3, x0, y + 3] }
        layer.add(piece: band(10, 150, 10))
        XCTAssertEqual(layer.grainTiles.count, 3)
        XCTAssertEqual(layer.grainTiles.map(\.rect).reduce(CGRect.null) { $0.union($1) }, layer.grainRect)
        // In the window, a block sits where its page rect is, magnified.
        let t = CGAffineTransform(scaleX: 3, y: 3).translatedBy(x: -40, y: -5)
        XCTAssertEqual(ZoomWindowView.tileFrame(CGRect(x: 64, y: 0, width: 64, height: 64), transform: t), CGRect(x: 72, y: -15, width: 192, height: 192))
        layer.begin(color: UIColor.black.cgColor, transforms: [.identity])
        XCTAssertNotEqual(layer.generation, first)
        layer.add(piece: band(10, 150, 10))
        XCTAssertTrue(layer.grainTiles.isEmpty, "a plain pen has no grain")
    }

    /// The stroke keeps the id the canvas made at pen-down, so its grain does not change when the
    /// pen lifts.
    func testTheCommittedStrokeKeepsThePenDownId() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Wet grain")
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        model.selectTool(.pen(.pencil))
        let id = StrokeIds.next()
        XCTAssertTrue(id.hasPrefix("s-"))
        let points = (0...30).map { i in InkSample(x: 20 + Float(i) * 4, y: 60, pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(i * 8)) }
        let change = try XCTUnwrap(model.canvasCommit(style: model.activePenStyle, points: points, strokeId: id))
        XCTAssertEqual(change.added.map(\.id), [id])
        XCTAssertNotEqual(StrokeIds.next(), id)
    }
}
