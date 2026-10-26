// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import SwiftUI

/// Converts between PDFKit's page space and the document space of the core.
///
/// PDFKit gives positions in page space: PDF user units, y up, origin at the
/// MediaBox origin, before /Rotate. The core, the ink and the `.md` use the
/// visible page: origin at the top left of the CropBox after /Rotate, y down
/// (DOC-02). Both are in points, so the conversion is a flip and a rotation.
struct PageSpace: Equatable {
    /// The page's CropBox in page space.
    var crop: CGRect
    /// /Rotate, normalized to 0, 90, 180 or 270.
    var rotation: Int

    init(crop: CGRect, rotation: Int) {
        self.crop = crop.standardized
        let r = ((rotation % 360) + 360) % 360
        self.rotation = (r / 90) * 90
    }

    /// The visible page size, after rotation.
    var visibleSize: CGSize {
        rotation == 90 || rotation == 270 ? CGSize(width: crop.height, height: crop.width) : crop.size
    }

    /// A page-space point in visible coordinates.
    func toVisible(_ p: CGPoint) -> CGPoint {
        let c = crop
        switch rotation {
        case 90: return CGPoint(x: p.y - c.minY, y: p.x - c.minX)
        case 180: return CGPoint(x: c.maxX - p.x, y: p.y - c.minY)
        case 270: return CGPoint(x: c.maxY - p.y, y: c.maxX - p.x)
        default: return CGPoint(x: p.x - c.minX, y: c.maxY - p.y)
        }
    }

    /// A visible point in page space.
    func toPage(_ v: CGPoint) -> CGPoint {
        let c = crop
        switch rotation {
        case 90: return CGPoint(x: v.y + c.minX, y: v.x + c.minY)
        case 180: return CGPoint(x: c.maxX - v.x, y: v.y + c.minY)
        case 270: return CGPoint(x: c.maxX - v.y, y: c.maxY - v.x)
        default: return CGPoint(x: v.x + c.minX, y: c.maxY - v.y)
        }
    }

    func toVisible(_ r: CGRect) -> CGRect {
        bounding([r.origin, CGPoint(x: r.maxX, y: r.maxY)].map(toVisible))
    }

    func toPage(_ r: CGRect) -> CGRect {
        bounding([r.origin, CGPoint(x: r.maxX, y: r.maxY)].map(toPage))
    }

    private func bounding(_ points: [CGPoint]) -> CGRect {
        let xs = points.map(\.x), ys = points.map(\.y)
        guard let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() else { return .null }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

/// The five highlight colors of DOC-03, stored as `#RRGGBBAA`.
enum HighlightPalette {
    struct Entry: Identifiable, Hashable {
        /// English name, for the screen reader through the color catalog.
        let name: String
        let hex: String
        var id: String { hex }
        var color: Color { InkColor(hex: hex)?.color ?? .yellow }
        var title: String { L10n.color(name) }
    }

    static let all: [Entry] = [
        Entry(name: "Yellow", hex: InkColor(Tokens.Ink.hlYellow).hex),
        Entry(name: "Green", hex: InkColor(Tokens.Ink.hlGreen).hex),
        Entry(name: "Blue", hex: InkColor(Tokens.Ink.hlBlue).hex),
        Entry(name: "Pink", hex: InkColor(Tokens.Ink.hlPink).hex),
        Entry(name: "Orange", hex: "#FFB86BFF"),
    ]

    static var defaultHex: String { all[0].hex }

    static func entry(for hex: String) -> Entry? {
        let normalized = InkColor.normalized(hex)
        return all.first { $0.hex == normalized }
    }

    /// The fill for a highlight drawn over a page with multiply blending.
    static func fill(for hex: String) -> CGColor {
        let c = InkColor(hex: hex) ?? InkColor(red: 1, green: 0.88, blue: 0.3)
        return CGColor(srgbRed: c.red, green: c.green, blue: c.blue, alpha: 0.55)
    }
}

/// Unit conversions for the reader.
enum DocumentUnits {
    /// Pixels per point for a 300 dpi image (DOC-10), capped so the long side
    /// stays at most 2,400 pixels.
    static func excerptScale(for rect: CGRect) -> CGFloat {
        let dpiScale: CGFloat = 300 / 72
        let longSide = max(rect.width, rect.height, 1)
        return min(dpiScale, 2400 / longSide)
    }

    /// The margin widths the sheet offers, as a share of the page width (DOC-05: 10 to 100 %).
    static let marginShares: ClosedRange<Double> = 0.1...1.0
    static let defaultMarginShare = 0.4
    /// DOC-05: capped at 2,000 points on very large pages.
    static let maxMargin: CGFloat = 2000

    static func marginWidth(share: Double, pageWidth: CGFloat) -> CGFloat {
        min(maxMargin, (pageWidth * CGFloat(share)).rounded())
    }
}
