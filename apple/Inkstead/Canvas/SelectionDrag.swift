// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

/// The lasso selection's handles and where a dragged selection lands (PEN-13, docs/spec/tools/lasso.md
/// T3 and T4), kept apart from the canvas so they can be tested.
enum SelectionDrag {
    /// The rotation handle snaps every 15°.
    static let rotationStep = CGFloat.pi / 12
    /// How close to a step the handle is caught.
    static let rotationCatch = 4 * CGFloat.pi / 180

    /// The turn for the rotation handle dragged `angle` radians: caught on a 15° step within 4°,
    /// free in between and when snapping is off.
    static func rotation(_ angle: CGFloat, snaps: Bool) -> CGFloat {
        guard snaps, let step = step(of: angle) else { return angle }
        return CGFloat(step) * rotationStep
    }

    /// The 15° step the turn is caught on, or nil between steps; a new step gives a haptic tap.
    static func step(of angle: CGFloat) -> Int? {
        let nearest = (angle / rotationStep).rounded()
        return abs(angle - nearest * rotationStep) < rotationCatch ? Int(nearest) : nil
    }

    /// A corner handle scales evenly around the opposite corner, so the selection keeps its
    /// proportions: the scale is how far the handle is from `anchor` now against at the start.
    static func cornerScale(anchor: CGPoint, from start: CGPoint, to now: CGPoint) -> CGAffineTransform {
        let before = hypot(start.x - anchor.x, start.y - anchor.y)
        let after = hypot(now.x - anchor.x, now.y - anchor.y)
        let s = max(0.1, min(10, after / max(before, 1)))
        return CGAffineTransform(translationX: -anchor.x, y: -anchor.y)
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: anchor.x, y: anchor.y))
    }

    /// Where a selection dragged on the live page lands in the page flow (T4): when the middle of
    /// `bounds` moved by `moved` is over another page's slot, that page and the move in its own
    /// points; nil when it stays on the live page. `slots` are the pages' places in the flow.
    static func dropPage(bounds: CGRect, moved: CGAffineTransform, live: Int, slots: [CGRect]) -> (page: Int, transform: CGAffineTransform)? {
        guard live >= 0, live < slots.count, !bounds.isNull else { return nil }
        let origin = slots[live].origin
        let middle = CGPoint(x: bounds.midX, y: bounds.midY).applying(moved)
        let inFlow = CGPoint(x: middle.x + origin.x, y: middle.y + origin.y)
        if slots[live].contains(inFlow) { return nil }
        guard let k = slots.firstIndex(where: { $0.contains(inFlow) }), k != live else { return nil }
        let shift = CGAffineTransform(translationX: origin.x - slots[k].minX, y: origin.y - slots[k].minY)
        return (k, moved.concatenating(shift))
    }
}
