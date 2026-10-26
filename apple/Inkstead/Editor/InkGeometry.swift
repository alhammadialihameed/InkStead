// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

/// Small geometry helpers for outlines and lasso loops in page points.
enum InkGeometry {
    /// Pairs of floats as points.
    static func points(_ flat: [Float]) -> [CGPoint] {
        stride(from: 0, to: flat.count - 1, by: 2).map {
            CGPoint(x: CGFloat(flat[$0]), y: CGFloat(flat[$0 + 1]))
        }
    }

    static func flatten(_ points: [CGPoint]) -> [Float] {
        points.flatMap { [Float($0.x), Float($0.y)] }
    }

    /// A closed path through the outline's points.
    static func path(outline: [Float]) -> CGPath {
        let path = CGMutablePath()
        let pts = points(outline)
        guard let first = pts.first else { return path }
        path.move(to: first)
        path.addLines(between: pts)
        path.closeSubpath()
        return path
    }

    /// Even-odd point in polygon test.
    static func polygon(_ polygon: [CGPoint], contains p: CGPoint) -> Bool {
        guard polygon.count >= 3 else { return false }
        var inside = false
        var j = polygon.count - 1
        for i in polygon.indices {
            let a = polygon[i], b = polygon[j]
            if (a.y > p.y) != (b.y > p.y),
               p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x {
                inside.toggle()
            }
            j = i
        }
        return inside
    }

    static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let lengthSquared = dx * dx + dy * dy
        guard lengthSquared > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lengthSquared))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    /// True when `p` is inside the outline polygon or within `radius` of its edge.
    static func outline(_ outline: [Float], isWithin radius: CGFloat, of p: CGPoint) -> Bool {
        let pts = points(outline)
        guard !pts.isEmpty else { return false }
        let box = StubGeometry.bbox(of: outline).insetBy(dx: -radius, dy: -radius)
        guard box.contains(p) else { return false }
        if polygon(pts, contains: p) { return true }
        var j = pts.count - 1
        for i in pts.indices {
            if distance(from: p, toSegment: pts[j], pts[i]) <= radius { return true }
            j = i
        }
        return false
    }

    static func union(_ rects: [CGRect]) -> CGRect {
        rects.reduce(CGRect.null) { $0.union($1) }
    }
}
