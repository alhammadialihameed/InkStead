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
}
