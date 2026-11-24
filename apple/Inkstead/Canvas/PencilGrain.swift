// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// The pencil's grain (PEN-07, pencil T3): the core's `ink::grain` in Swift, so a renderer can fill a
/// mask cell by cell without a call into the core per cell. The same integer steps as the core;
/// `PencilGrainTests` checks them against the core's reference values.
enum PencilGrain {
    /// One grain cell on the paper, in pt.
    static let cellPt: Double = 0.5

    /// FNV-1a over the stroke id's UTF-8 bytes: the same on every device.
    static func seed(_ strokeId: String) -> UInt32 {
        var h: UInt32 = 0x811c_9dc5
        for b in strokeId.utf8 {
            h ^= UInt32(b)
            h = h &* 0x0100_0193
        }
        return h
    }

    private static func mix(_ v: UInt32) -> UInt32 {
        var x = v
        x ^= x >> 16
        x = x &* 0x7feb_352d
        x ^= x >> 15
        x = x &* 0x846c_a68b
        x ^= x >> 16
        return x
    }

    /// How much graphite the paper takes in the cell at (`x`, `y`) pt: 0 (paper shows) to 1.
    static func at(_ seed: UInt32, x: Double, y: Double) -> Float {
        let cx = UInt32(truncatingIfNeeded: Int64((x / cellPt).rounded(.down)))
        let cy = UInt32(truncatingIfNeeded: Int64((y / cellPt).rounded(.down)))
        let h = mix(seed ^ mix((cx &* 0x27d4_eb2d) ^ mix(cy &+ 0x1656_67b1)))
        return Float(h >> 8) / 16_777_215
    }
}

import CoreGraphics

extension PencilGrain {
    /// The most cells one stroke's grain image holds; a bigger stroke is filled plainly.
    static let maxCells = 1_000_000

    private final class Mask {
        let image: CGImage
        let rect: CGRect
        init(image: CGImage, rect: CGRect) {
            self.image = image
            self.rect = rect
        }
    }

    nonisolated(unsafe) private static let masks: NSCache<NSString, Mask> = {
        let cache = NSCache<NSString, Mask>()
        cache.countLimit = 400
        return cache
    }()

    /// The grain of stroke `strokeId` over `box` (pt) as a mask, one pixel per cell: white where
    /// the paper takes all the graphite, black where it stays clear. Made once per stroke. The
    /// rows run bottom to top, because the canvas draws in a flipped (y down) context and
    /// `CGContext.clip(to:mask:)` puts an image's first row at the rect's bottom.
    static func mask(strokeId: String, box: CGRect) -> (image: CGImage, rect: CGRect)? {
        guard box.width > 0, box.height > 0, box.minX.isFinite, box.minY.isFinite else { return nil }
        let x0 = Int((Double(box.minX) / cellPt).rounded(.down))
        let y0 = Int((Double(box.minY) / cellPt).rounded(.down))
        let w = Int((Double(box.maxX) / cellPt).rounded(.down)) - x0 + 1
        let h = Int((Double(box.maxY) / cellPt).rounded(.down)) - y0 + 1
        guard w > 0, h > 0, w * h <= maxCells else { return nil }
        let key = "\(strokeId)|\(x0)|\(y0)|\(w)|\(h)" as NSString
        if let hit = masks.object(forKey: key) { return (hit.image, hit.rect) }
        let seed = seed(strokeId)
        var bytes = [UInt8](repeating: 0, count: w * h)
        for j in 0..<h {
            let row = (h - 1 - j) * w
            let y = (Double(y0 + j) + 0.5) * cellPt
            for i in 0..<w {
                bytes[row + i] = UInt8((at(seed, x: (Double(x0 + i) + 0.5) * cellPt, y: y) * 255).rounded())
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        let rect = CGRect(x: Double(x0) * cellPt, y: Double(y0) * cellPt, width: Double(w) * cellPt, height: Double(h) * cellPt)
        masks.setObject(Mask(image: image, rect: rect), forKey: key)
        return (image, rect)
    }
}

extension PencilGrain {
    /// Cells per side of one block of the wet stroke's grain: 64 pt. The wet pencil gets its grain
    /// block by block as it reaches new paper, so the work per touch event stays small however long
    /// the stroke gets.
    static let blockCells = 128

    /// One block's side on the paper, in pt.
    static var blockPt: Double { Double(blockCells) * cellPt }

    /// The blocks (column, row) that `rect` (pt) touches.
    static func blocks(covering rect: CGRect) -> [(x: Int, y: Int)] {
        guard !rect.isNull, rect.minX.isFinite, rect.minY.isFinite, rect.maxX.isFinite, rect.maxY.isFinite
        else { return [] }
        let x0 = Int((Double(rect.minX) / blockPt).rounded(.down))
        let y0 = Int((Double(rect.minY) / blockPt).rounded(.down))
        let x1 = Int((Double(rect.maxX) / blockPt).rounded(.down))
        let y1 = Int((Double(rect.maxY) / blockPt).rounded(.down))
        // A stroke never spans more than a page of blocks; anything wider is not a pen stroke.
        guard x1 - x0 < 64, y1 - y0 < 64 else { return [] }
        var out: [(x: Int, y: Int)] = []
        for y in y0...y1 {
            for x in x0...x1 { out.append((x, y)) }
        }
        return out
    }

    /// The most blocks a pencil stroke spans a side (1,024 pt) and keeps its grain, while written and
    /// once kept, as on Android (`GrainAtlas.MAX_SIDE`). A wider stroke is filled plainly on both paths,
    /// so it never changes look when the pen lifts.
    static let maxSideBlocks = 16

    /// Whether a stroke whose box is `rect` (pt) keeps its grain.
    static func grainFits(_ rect: CGRect) -> Bool {
        guard !rect.isNull, rect.minX.isFinite, rect.minY.isFinite, rect.maxX.isFinite, rect.maxY.isFinite else { return false }
        let span = { (lo: CGFloat, hi: CGFloat) in Int((Double(hi) / blockPt).rounded(.down)) - Int((Double(lo) / blockPt).rounded(.down)) + 1 }
        return span(rect.minX, rect.maxX) <= maxSideBlocks && span(rect.minY, rect.maxY) <= maxSideBlocks
    }

    /// The pieces a kept stroke's grain is drawn in: its box when one mask holds it, else the box cut
    /// along the blocks (the same cells as the wet stroke's blocks). Nil: the stroke is filled plainly.
    static func pieces(of box: CGRect) -> [CGRect]? {
        guard box.width > 0, box.height > 0, grainFits(box) else { return nil }
        let w = Int((Double(box.maxX) / cellPt).rounded(.down)) - Int((Double(box.minX) / cellPt).rounded(.down)) + 1
        let h = Int((Double(box.maxY) / cellPt).rounded(.down)) - Int((Double(box.minY) / cellPt).rounded(.down)) + 1
        if w * h <= maxCells { return [box] }
        return blocks(covering: box).map { blockRect(x: $0.x, y: $0.y).intersection(box) }.filter { !$0.isEmpty }
    }

    /// The rect (pt) of block (`x`, `y`).
    static func blockRect(x: Int, y: Int) -> CGRect {
        CGRect(x: Double(x) * blockPt, y: Double(y) * blockPt, width: blockPt, height: blockPt)
    }

    /// Block (`x`, `y`) of the grain of stroke `seed` in the opaque `color`, as a layer's contents:
    /// one pixel per cell, rows top to bottom (a layer's first row is at its top), each pixel the
    /// color at the cell's grain, premultiplied. The same cells as `mask`, so the wet stroke and
    /// the kept one show the same grain.
    static func block(seed: UInt32, x: Int, y: Int, color: CGColor) -> CGImage? {
        guard let srgb = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let c = color.converted(to: srgb, intent: .defaultIntent, options: nil)?.components ?? [0, 0, 0, 1]
        let rgb = c.count >= 3 ? (Double(c[0]), Double(c[1]), Double(c[2])) : (Double(c[0]), Double(c[0]), Double(c[0]))
        let n = blockCells
        let cx0 = x * n
        let cy0 = y * n
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        for j in 0..<n {
            let py = (Double(cy0 + j) + 0.5) * cellPt
            for i in 0..<n {
                let a = Double(at(seed, x: (Double(cx0 + i) + 0.5) * cellPt, y: py))
                let k = (j * n + i) * 4
                bytes[k] = UInt8((rgb.0 * a * 255).rounded())
                bytes[k + 1] = UInt8((rgb.1 * a * 255).rounded())
                bytes[k + 2] = UInt8((rgb.2 * a * 255).rounded())
                bytes[k + 3] = UInt8((a * 255).rounded())
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: n * 4, space: srgb,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}
