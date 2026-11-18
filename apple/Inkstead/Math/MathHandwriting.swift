// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// The handwriting a formula is read from, as the math sheet shows it (Formula T3, #171): the
/// strokes' outlines filled in the theme's ink color on the sheet's color, drawn as paths at the
/// screen's scale, so they are sharp and never white blobs on a dark sheet.
enum MathHandwriting {
    /// The tallest the preview gets, in points.
    static let maxHeight: CGFloat = 96

    /// The point size of the preview of strokes with these bounds, at most `maxWidth` wide and
    /// `maxHeight` tall, keeping their proportions, with a margin of 4 pt.
    static func size(of bounds: CGRect, maxWidth: CGFloat) -> CGSize {
        guard bounds.width > 0, bounds.height > 0 else { return .zero }
        let fit = min((maxWidth - 8) / bounds.width, (maxHeight - 8) / bounds.height, 1.5)
        return CGSize(width: ceil(bounds.width * fit + 8), height: ceil(bounds.height * fit + 8))
    }

    /// The strokes fitted into `size`, `scale` pixels per point; `background` nil leaves it clear.
    static func image(strokes: [InkStroke], size: CGSize, scale: CGFloat, ink: UIColor, background: UIColor?) -> UIImage? {
        let bounds = strokes.reduce(CGRect.null) { $0.union($1.bbox) }
        guard !strokes.isEmpty, !bounds.isNull, size.width > 8, size.height > 8 else { return nil }
        let fit = min((size.width - 8) / max(bounds.width, 1), (size.height - 8) / max(bounds.height, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            if let background {
                cg.setFillColor(background.cgColor)
                cg.fill(CGRect(origin: .zero, size: size))
            }
            // Centred in the image.
            cg.translateBy(x: (size.width - bounds.width * fit) / 2, y: (size.height - bounds.height * fit) / 2)
            cg.scaleBy(x: fit, y: fit)
            cg.translateBy(x: -bounds.minX, y: -bounds.minY)
            cg.setFillColor(ink.cgColor)
            for stroke in strokes {
                cg.addPath(InkGeometry.path(outline: stroke.outline))
                cg.fillPath(using: .winding)
            }
        }
    }
}
