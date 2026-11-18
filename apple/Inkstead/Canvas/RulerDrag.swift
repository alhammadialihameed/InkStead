// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

/// How fingers move the ruler, set square and protractor (PEN-21; docs/spec/tools/ruler.md T4,
/// T5, T7), apart from the canvas so the tests reach it. Page points throughout.
enum RulerDrag {
    /// At least this much of the tool stays on screen, across and along (T7: 2 cm).
    static let keepVisible = CGFloat(Units.mm(20))

    /// A palm resting on the ruler does not move it; a finger does (T4).
    static func fingerMoves(radius: CGFloat, isPalmSized: (CGFloat) -> Bool) -> Bool {
        !isPalmSized(radius)
    }

    /// The size of the part of the tool's `body` inside `rect`: the box around the body cut to
    /// the rect. Zero when nothing of it shows.
    static func visibleSize(of body: [CGPoint], in rect: CGRect) -> CGSize {
        let clipped = clip(body, to: rect)
        guard let first = clipped.first else { return .zero }
        var box = CGRect(origin: first, size: .zero)
        for p in clipped.dropFirst() { box = box.union(CGRect(origin: p, size: .zero)) }
        return box.size
    }

    /// Whether enough of the tool shows: 2 cm each way, or all of it where the tool is smaller.
    static func showsEnough(_ body: [CGPoint], in rect: CGRect) -> Bool {
        guard body.count >= 3, !rect.isEmpty else { return true }
        let full = visibleSize(of: body, in: CGRect(x: -1e7, y: -1e7, width: 2e7, height: 2e7))
        let seen = visibleSize(of: body, in: rect)
        return seen.width + 0.5 >= min(keepVisible, full.width) && seen.height + 0.5 >= min(keepVisible, full.height)
    }

    /// The move from `old` to `new`, cut short where the tool would leave less than 2 cm on screen
    /// (T7). A tool already mostly off screen (after a zoom) may move back in freely.
    static func limited(from old: InkRulerPose, to new: InkRulerPose, visible: CGRect,
                        outline: (InkRulerPose) -> [CGPoint]) -> InkRulerPose {
        if showsEnough(outline(new), in: visible) || !showsEnough(outline(old), in: visible) { return new }
        var lo: Float = 0, hi: Float = 1
        func at(_ t: Float) -> InkRulerPose {
            var pose = new
            pose.x = old.x + (new.x - old.x) * t
            pose.y = old.y + (new.y - old.y) * t
            return pose
        }
        for _ in 0..<20 {
            let mid = (lo + hi) / 2
            if showsEnough(outline(at(mid)), in: visible) { lo = mid } else { hi = mid }
        }
        return at(lo)
    }

    /// An angle typed by the person (T5): "37.5", "37,5", "37.5°" or with Eastern Arabic digits,
    /// to 0.1°, in [0, 360). Nil when it is not a number.
    static func typedAngle(_ text: String) -> Double? {
        let eastern: [Character: Character] = ["٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4",
                                               "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9", "٫": ".", ",": "."]
        let plain = String(text.trimmingCharacters(in: .whitespaces).map { eastern[$0] ?? $0 })
            .replacingOccurrences(of: "°", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard let value = Double(plain), value.isFinite else { return nil }
        let rounded = (value * 10).rounded() / 10
        let turned = rounded.truncatingRemainder(dividingBy: 360)
        return turned < 0 ? turned + 360 : turned
    }

    /// The body cut to the rect (Sutherland–Hodgman).
    private static func clip(_ polygon: [CGPoint], to rect: CGRect) -> [CGPoint] {
        typealias Edge = (inside: (CGPoint) -> Bool, cross: (CGPoint, CGPoint) -> CGPoint)
        func atX(_ x: CGFloat) -> (CGPoint, CGPoint) -> CGPoint {
            { a, b in CGPoint(x: x, y: a.y + (b.y - a.y) * (x - a.x) / (b.x - a.x)) }
        }
        func atY(_ y: CGFloat) -> (CGPoint, CGPoint) -> CGPoint {
            { a, b in CGPoint(x: a.x + (b.x - a.x) * (y - a.y) / (b.y - a.y), y: y) }
        }
        let edges: [Edge] = [
            ({ $0.x >= rect.minX }, atX(rect.minX)),
            ({ $0.x <= rect.maxX }, atX(rect.maxX)),
            ({ $0.y >= rect.minY }, atY(rect.minY)),
            ({ $0.y <= rect.maxY }, atY(rect.maxY)),
        ]
        var out = polygon
        for edge in edges {
            guard let last = out.last else { break }
            let input = out
            out = []
            var prev = last
            for p in input {
                if edge.inside(p) {
                    if !edge.inside(prev) { out.append(edge.cross(prev, p)) }
                    out.append(p)
                } else if edge.inside(prev) {
                    out.append(edge.cross(prev, p))
                }
                prev = p
            }
        }
        return out
    }
}
