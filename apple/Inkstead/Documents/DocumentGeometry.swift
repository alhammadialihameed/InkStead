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

    /// In the design's order (flow 4 `HLC`): Yellow, Green, Pink, Blue, and Orange as the fifth (decision 2 A).
    static let all: [Entry] = [
        Entry(name: "Yellow", hex: InkColor(Tokens.Ink.hlYellow).hex),
        Entry(name: "Green", hex: InkColor(Tokens.Ink.hlGreen).hex),
        Entry(name: "Pink", hex: InkColor(Tokens.Ink.hlPink).hex),
        Entry(name: "Blue", hex: InkColor(Tokens.Ink.hlBlue).hex),
        Entry(name: "Orange", hex: orangeHex),
    ]

    /// The design's orange highlighter, #ffb766.
    static let orangeHex = "#FFB766FF"
    /// The orange highlights were stored with before the design's value; they still read as Orange.
    static let earlierHexes: [String: String] = ["#FFB86BFF": orangeHex]

    static var defaultHex: String { all[0].hex }

    static func entry(for hex: String) -> Entry? {
        var normalized = InkColor.normalized(hex)
        if let current = earlierHexes[normalized] { normalized = current }
        return all.first { $0.hex == normalized }
    }

    /// Whether a stored color is this palette entry (an earlier orange counts as Orange).
    static func matches(_ hex: String, _ entry: Entry) -> Bool {
        self.entry(for: hex)?.hex == entry.hex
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

    /// A share as "33 %", the way the flow 4 boards write it, in the
    /// in-app language's digits.
    static func percentLabel(_ share: Double) -> String {
        L10n.number(Int((share * 100).rounded())) + " %"
    }

    static func marginWidth(share: Double, pageWidth: CGFloat) -> CGFloat {
        min(maxMargin, (pageWidth * CGFloat(share)).rounded())
    }
}

/// Pulling the page edge for a margin (flow 4, Margin A2): the width
/// follows the finger, as a share of the page, and on release it is kept
/// when it is at least a tenth of the page.
enum MarginPull {
    /// The widest pull: a little over half the page.
    static let maxShare = 0.55
    /// Narrower than this on release: no margin.
    static let minShare = 0.1
    /// Widths land on steps of a sixtieth of the page (10 points on a
    /// 600-point page).
    static let steps = 60.0

    /// The share while dragging: where it started plus how far the finger
    /// moved, measured against the page's width on screen.
    static func share(start: Double, translation: CGFloat, pageWidthOnScreen: CGFloat) -> Double {
        guard pageWidthOnScreen > 0 else { return start }
        return min(max(0, start + Double(translation / pageWidthOnScreen)), maxShare)
    }

    /// The share kept on release, nil when the margin goes (or never came).
    static func committed(_ share: Double) -> Double? {
        let stepped = (share * steps).rounded() / steps
        return stepped >= minShare - 0.000_1 ? stepped : nil
    }

    /// "Margin 40 %": the share as a whole percentage.
    static func percent(_ share: Double) -> Int {
        Int((share * 100).rounded())
    }

    /// "40 %", in the in-app language's digits.
    static func label(_ share: Double) -> String {
        DocumentUnits.percentLabel(share)
    }

    /// Whether letting go now keeps a margin ("Release to add") or not
    /// ("Pull further").
    static func willAdd(_ share: Double) -> Bool {
        committed(share) != nil
    }
}
