// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

/// The shape tool's drag and the last styling of each shape (PEN-19, docs/spec/tools/shapes.md
/// T5 and T6), kept apart from the canvas so they can be tested.
enum ShapeDrag {
    /// The box a drag from `start` to `point` draws a panel shape in: corner to corner; a held
    /// finger keeps the proportions (a square, a circle) or grows it from the centre (PEN-31).
    static func rect(from start: CGPoint, to point: CGPoint, behavior: FingerBehavior) -> CGRect {
        switch behavior {
        case .keepProportions:
            let side = max(abs(point.x - start.x), abs(point.y - start.y))
            return CGRect(x: point.x < start.x ? start.x - side : start.x,
                          y: point.y < start.y ? start.y - side : start.y, width: side, height: side)
        case .fromCenter:
            let dx = abs(point.x - start.x), dy = abs(point.y - start.y)
            return CGRect(x: start.x - dx, y: start.y - dy, width: 2 * dx, height: 2 * dy)
        default:
            return CGRect(x: min(start.x, point.x), y: min(start.y, point.y),
                          width: abs(point.x - start.x), height: abs(point.y - start.y))
        }
    }
}

/// The panel's styling of one shape kind: fill, arrowheads and line style. The color and width
/// come from the pen.
struct ShapeStyling: Equatable {
    var fill: String?
    var heads = "none"
    var lineStyle: InkLineStyle = .solid

    /// A shape not drawn before: no fill, no heads, a solid line (PEN-19).
    static let standard = ShapeStyling()
}
