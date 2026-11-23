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
