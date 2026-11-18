// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

/// The hover preview of PEN-06 (docs/spec/tools/pen.md T6): a circle as wide as the line the pen
/// will draw, in its color. The circle is drawn in page points, so the scroll view's zoom makes it
/// the line's own width on screen at every zoom.
enum HoverPreview {
    /// The circle's radius in page points for the tool in hand, or nil when the tool shows none.
    static func radius(tool: EditorTool, width: Float, eraserRadius: Float) -> CGFloat? {
        switch tool {
        case .pen: max(0.5, CGFloat(width) / 2)
        case .eraser: CGFloat(eraserRadius)
        default: nil
        }
    }

    /// How wide the circle is on screen, in points, at `zoom` (1 is 100 %).
    static func screenDiameter(radius: CGFloat, zoom: CGFloat) -> CGFloat {
        2 * radius * zoom
    }
}
