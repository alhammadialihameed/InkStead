// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

/// The hover preview of PEN-06 (docs/spec/tools/pen.md T6): a circle as wide as the line the pen
/// will draw, in its color. The circle is drawn in page points, so the scroll view's zoom makes it
/// the line's own width on screen at every zoom.
enum HoverPreview {
    /// The circle's radius in page points for the tool in hand, or nil when the tool shows none.
    /// `altitude` is the Pencil's, in radians, when it reports one: a tilted pencil shows the
    /// wider line the tilt will give (Pencil T4).
    static func radius(tool: EditorTool, width: Float, eraserRadius: Float, altitude: CGFloat? = nil) -> CGFloat? {
        switch tool {
        case .pen(.pencil): max(0.5, CGFloat(width) * pencilTiltFactor(altitude: altitude) / 2)
        case .pen: max(0.5, CGFloat(width) / 2)
        case .eraser: CGFloat(eraserRadius)
        default: nil
        }
    }

    /// How much wider the pencil draws when tilted (Pencil T2): the core's rule (`radius` in
    /// core/crates/inkstead-core/src/ink/geometry.rs). Under 30° altitude the line widens, up to
    /// 4× with the pen flat. An unknown altitude (nil, negative or NaN) is upright.
    static func pencilTiltFactor(altitude: CGFloat?) -> CGFloat {
        guard let altitude, altitude >= 0 else { return 1 }
        let degrees = altitude * 180 / .pi
        return degrees < 30 ? 1 + 3 * (30 - degrees) / 30 : 1
    }

    /// How wide the circle is on screen, in points, at `zoom` (1 is 100 %).
    static func screenDiameter(radius: CGFloat, zoom: CGFloat) -> CGFloat {
        2 * radius * zoom
    }
}
