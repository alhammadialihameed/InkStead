// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

/// How to draw one watercolor stroke (PEN-34), as the core's `watercolor_paint` gives it: the
/// layers' strengths, the pigment pools and the paper texture's strength.
struct InkWatercolorPaint: Equatable {
    /// `#RRGGBBAA`, already lightened on a dark page.
    var color: String
    var bodyAlpha: Float
    var edgeAlpha: Float
    var edgeWidthPt: Float
    var bleedPt: Float
    var bleedAlpha: Float
    /// 0 with the texture off and in e-ink mode.
    var textureStrength: Float
    /// x, y, radius, alpha per pool, in page points.
    var stamps: [Float]
}

/// The paper the watercolor lies on: 64 × 64 values from the core, repeating from the page's
/// corner, one value per `cellPt` points.
struct InkWatercolorTile: Equatable {
    static let size = 64

    var values: [UInt8]
    var cellPt: Double

    /// A plain paper, for a core without the brush: the texture changes nothing.
    static let flat = InkWatercolorTile(values: [UInt8](repeating: 128, count: size * size), cellPt: 0.75)

    /// The tile's value, 0 to 1, under the page point (x, y).
    func value(x: Double, y: Double) -> Double {
        guard values.count == Self.size * Self.size, cellPt > 0 else { return 0.5 }
        let n = Self.size
        let cx = ((Int((x / cellPt).rounded(.down)) % n) + n) % n
        let cy = ((Int((y / cellPt).rounded(.down)) % n) + n) % n
        return Double(values[cy * n + cx]) / 255
    }
}

/// Draws a watercolor stroke (PEN-34, docs/spec/tools/watercolor.md T2 to T7) the way the core's
/// reference render does: the bleed, the body filled once, the darker rim, the pools and the paper,
/// combined into one coverage mask that the stroke's color is filled through. One stroke never
/// darkens itself where it crosses itself; two strokes do. Made once per stroke and scale.
enum WatercolorRenderer {
    /// The most pixels one stroke's mask holds; a bigger stroke is drawn at a lower resolution.
    static let maxPixels = 4_000_000

    private final class Mask {
        let image: CGImage
        let rect: CGRect
        /// The paint's color without its alpha, which is in the mask.
        let color: CGColor
        init(image: CGImage, rect: CGRect, color: CGColor) {
            self.image = image
            self.rect = rect
            self.color = color
        }
    }

    /// The core's paper tile, once it was fetched (the editor fetches it).
    nonisolated(unsafe) static var tile: InkWatercolorTile?

    nonisolated(unsafe) private static let masks: NSCache<NSString, Mask> = {
        let cache = NSCache<NSString, Mask>()
        cache.countLimit = 200
        // A mask costs a byte per pixel: at most 64 MB of them.
        cache.totalCostLimit = 64 << 20
        return cache
    }()

    /// How far the bleed reaches past the outline: three box blurs of radius about σ√3.
    static func margin(_ paint: InkWatercolorPaint) -> CGFloat {
        CGFloat(paint.bleedPt) * 3 * 1.8 + 2
    }

    /// Draws `stroke` with `paint` into `ctx`. `key` names the stroke's look for the cache.
    static func draw(_ stroke: InkStroke, paint: () -> InkWatercolorPaint?, tile: InkWatercolorTile, key: String, in ctx: CGContext) {
        let device = ctx.userSpaceToDeviceSpaceTransform
        let fullKey = cacheKey(key, device: device) as NSString
        let mask: Mask
        if let hit = masks.object(forKey: fullKey) {
            mask = hit
        } else {
            guard let paint = paint(), let made = makeMask(stroke.outline, paint: paint, tile: tile, box: stroke.bbox, device: device) else {
                // No paint (an older core): the see-through outline, as while the pen is down.
                ctx.saveGState()
                ctx.addPath(InkGeometry.path(outline: stroke.outline))
                ctx.setFillColor(CanvasRenderer.cgColor(stroke.style.color, opacity: Double(stroke.opacity)))
                ctx.fillPath(using: .winding)
                ctx.restoreGState()
                return
            }
            mask = Mask(image: made.image, rect: made.rect, color: opaque(paint.color))
            masks.setObject(mask, forKey: fullKey, cost: made.image.width * made.image.height)
        }
        ctx.saveGState()
        ctx.clip(to: mask.rect, mask: mask.image)
        ctx.setFillColor(mask.color)
        ctx.fill(mask.rect)
        ctx.restoreGState()
    }

    /// The cache key of a stroke's mask: its look and the zoom it was made at. Not where the page
    /// sits on screen: the mask is placed in page points, so a pan reuses it instead of blurring
    /// every visible stroke again.
    static func cacheKey(_ key: String, device: CGAffineTransform) -> String {
        "\(key)|\(device.a),\(device.b),\(device.c),\(device.d)"
    }

    private static func opaque(_ hex: String) -> CGColor {
        guard let color = InkColor(hex: hex) else { return CGColor(gray: 0, alpha: 1) }
        return CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: 1)
    }

    /// The mask over the stroke's box, grown by the bleed, on whole device pixels.
    private static func makeMask(
        _ outline: [Float], paint: InkWatercolorPaint, tile: InkWatercolorTile, box: CGRect, device: CGAffineTransform
    ) -> (image: CGImage, rect: CGRect)? {
        guard outline.count >= 6, !box.isNull, box.width.isFinite, box.height.isFinite else { return nil }
        let grown = box.insetBy(dx: -margin(paint), dy: -margin(paint))
        var pixels = grown.applying(device).integral
        var rect = pixels.applying(device.inverted())
        guard pixels.width >= 1, pixels.height >= 1 else { return nil }
        if pixels.width * pixels.height > CGFloat(maxPixels) {
            let k = (CGFloat(maxPixels) / (pixels.width * pixels.height)).squareRoot()
            pixels.size = CGSize(width: (pixels.width * k).rounded(.down), height: (pixels.height * k).rounded(.down))
            rect = grown
        }
        let w = Int(pixels.width), h = Int(pixels.height)
        guard w > 0, h > 0, let alpha = coverage(outline, paint: paint, tile: tile, rect: rect, width: w, height: h) else { return nil }
        // Bottom row first: the canvas draws in a flipped (y down) context and
        // `clip(to:mask:)` puts an image's first row at the rect's bottom.
        var bytes = [UInt8](repeating: 0, count: w * h)
        for row in 0..<h {
            let from = (h - 1 - row) * w
            for x in 0..<w {
                bytes[row * w + x] = UInt8((alpha[from + x] * 255).rounded())
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return (image, rect)
    }

    /// How much paint covers each pixel of a `width` × `height` grid over `rect` (page points), top
    /// row first, 0 to 1, with the color's own alpha in. The core's reference render, in Swift.
    static func coverage(
        _ outline: [Float], paint: InkWatercolorPaint, tile: InkWatercolorTile, rect: CGRect, width w: Int, height h: Int
    ) -> [Float]? {
        let sx = CGFloat(w) / rect.width, sy = CGFloat(h) / rect.height
        let scale = Double(min(sx, sy))
        let path = InkGeometry.path(outline: outline)
        // The page in the grid, top row first in memory.
        let toGrid = CGAffineTransform(translationX: 0, y: CGFloat(h)).scaledBy(x: 1, y: -1)
            .scaledBy(x: sx, y: sy).translatedBy(x: -rect.minX, y: -rect.minY)
        guard var body = draw(width: w, height: h, transform: toGrid, { ctx in
            ctx.addPath(path)
            ctx.fillPath(using: .winding)
        }) else { return nil }
        var bleed = body
        blur(&bleed, w, h, sigma: Double(paint.bleedPt) * scale)
        var edge = [Float](repeating: 0, count: w * h)
        if paint.edgeWidthPt > 0, let band = draw(width: w, height: h, transform: toGrid, { ctx in
            // Within the edge's width of the outline, inside: a stroke twice as wide, then clipped.
            ctx.addPath(path)
            ctx.setLineWidth(CGFloat(paint.edgeWidthPt) * 2)
            ctx.setLineJoin(.round)
            ctx.strokePath()
        }) {
            for i in 0..<edge.count { edge[i] = band[i] * body[i] }
            blur(&edge, w, h, sigma: Double(paint.edgeWidthPt) * scale / 2)
            for i in 0..<edge.count { edge[i] *= body[i] }
        }
        // Soft pools: full in the middle, nothing at the rim.
        var pools = [Float](repeating: 0, count: w * h)
        var s = 0
        while s + 3 < paint.stamps.count {
            let cx = (Double(paint.stamps[s]) - Double(rect.minX)) * Double(sx)
            let cy = (Double(paint.stamps[s + 1]) - Double(rect.minY)) * Double(sy)
            let r = Double(paint.stamps[s + 2]) * scale
            let a = paint.stamps[s + 3]
            s += 4
            guard r > 0 else { continue }
            let x0 = max(0, Int((cx - r).rounded(.down))), x1 = min(w, Int((cx + r).rounded(.up)))
            let y0 = max(0, Int((cy - r).rounded(.down))), y1 = min(h, Int((cy + r).rounded(.up)))
            guard x0 < x1, y0 < y1 else { continue }
            for y in y0..<y1 {
                for x in x0..<x1 {
                    let d = hypot(Double(x) + 0.5 - cx, Double(y) + 0.5 - cy)
                    if d <= r {
                        let k = Float(1 - d / r) * a
                        let i = y * w + x
                        pools[i] = 1 - (1 - pools[i]) * (1 - k)
                    }
                }
            }
        }
        let colorAlpha = Float(InkColor(hex: paint.color)?.alpha ?? 1)
        let texture = paint.textureStrength > 0
        for y in 0..<h {
            let py = Double(rect.minY) + (Double(y) + 0.5) / Double(sy)
            for x in 0..<w {
                let i = y * w + x
                let b = body[i]
                var a = bleed[i] * paint.bleedAlpha * (1 - b)
                a = 1 - (1 - a) * (1 - b * paint.bodyAlpha)
                a = 1 - (1 - a) * (1 - edge[i] * paint.edgeAlpha)
                a = 1 - (1 - a) * (1 - pools[i] * b)
                if texture {
                    let px = Double(rect.minX) + (Double(x) + 0.5) / Double(sx)
                    let t = tile.value(x: px, y: py)
                    a *= Float(max(0, 1 + Double(paint.textureStrength) * (t - 0.5) * 2))
                }
                body[i] = min(max(a, 0), 1) * colorAlpha
            }
        }
        return body
    }

    /// Draws into a `width` × `height` coverage grid, top row first.
    private static func draw(width w: Int, height h: Int, transform: CGAffineTransform, _ body: (CGContext) -> Void) -> [Float]? {
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.setFillColor(gray: 1, alpha: 1)
        ctx.setStrokeColor(gray: 1, alpha: 1)
        ctx.concatenate(transform)
        body(ctx)
        guard let data = ctx.data else { return nil }
        // Row 0 of a bitmap context's memory is the top of its space.
        let bytes = data.bindMemory(to: UInt8.self, capacity: w * h)
        return (0..<(w * h)).map { Float(bytes[$0]) / 255 }
    }

    /// Three box blurs of radius about σ√3 each way: close to a Gaussian, as the core blurs.
    static func blur(_ a: inout [Float], _ w: Int, _ h: Int, sigma: Double) {
        guard sigma >= 0.5 else { return }
        let r = max(1, Int((sigma * 3.0.squareRoot()).rounded()))
        for _ in 0..<3 {
            boxPass(&a, w, h, r, horizontal: true)
            boxPass(&a, w, h, r, horizontal: false)
        }
    }

    private static func boxPass(_ a: inout [Float], _ w: Int, _ h: Int, _ r: Int, horizontal: Bool) {
        let (outer, inner) = horizontal ? (h, w) : (w, h)
        func at(_ o: Int, _ i: Int) -> Int { horizontal ? o * w + i : i * w + o }
        var out = [Float](repeating: 0, count: a.count)
        let n = Float(2 * r + 1)
        for o in 0..<outer {
            var sum: Float = 0
            for i in 0...min(r, inner - 1) { sum += a[at(o, i)] }
            for i in 0..<inner {
                out[at(o, i)] = sum / n
                if i + r + 1 < inner { sum += a[at(o, i + r + 1)] }
                if i >= r { sum -= a[at(o, i - r)] }
            }
        }
        a = out
    }
}
