// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import SwiftUI

/// Paper templates (PAG-03). The core only stores a template's name; each
/// platform draws the pattern from the name and the `template-line` token.
enum PaperTemplate {
    /// The names the app knows how to draw, used when the core offers none.
    static let fallbackNames = ["blank", "lined", "dotted", "grid"]

    static func title(_ name: String) -> String {
        switch name {
        case "blank": L10n.tr("Blank")
        case "lined": L10n.tr("Lined")
        case "dotted": L10n.tr("Dotted")
        case "grid": L10n.tr("Grid")
        default: name.prefix(1).uppercased() + name.dropFirst().replacingOccurrences(of: "-", with: " ")
        }
    }

    // The positions are pinned in docs/formats/library-format.md § Templates,
    // so a page drawn here matches the core's SVG preview exactly.
    private static let lineWidth: CGFloat = 0.5
    private static let lineSpacing: CGFloat = 20.13  // 7.1 mm
    private static let firstLine: CGFloat = 60.38  // three spacings from the top
    private static let margin: CGFloat = 70.87  // 25 mm
    private static let gridSpacing: CGFloat = 14.17  // 5 mm
    private static let dotDiameter: CGFloat = 1.2

    // A board reports its full coordinate space. Only the viewport renderer can tile it.
    static func canDrawPage(_ size: CGSize) -> Bool {
        size.width > 0 && size.height > 0 && size.width < 1_000_000 && size.height < 1_000_000
    }

    /// Draws the pattern for `name` on a page of `size` points. The context is
    /// in page points. Unknown names draw nothing, like a blank page.
    /// `rtl` puts the margin of lined paper on the right.
    static func draw(_ name: String, in ctx: CGContext, size: CGSize, line: CGColor, rtl: Bool = false) {
        guard canDrawPage(size) else { return }
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.setStrokeColor(line)
        ctx.setFillColor(line)
        ctx.setLineWidth(lineWidth)

        switch name {
        case "lined":
            var segments: [CGPoint] = []
            var y = firstLine
            while y < size.height {
                segments += [CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y)]
                y += lineSpacing
            }
            let x = rtl ? size.width - margin : margin
            segments += [CGPoint(x: x, y: 0), CGPoint(x: x, y: size.height)]
            ctx.strokeLineSegments(between: segments)
        case "grid":
            var segments: [CGPoint] = []
            var x = gridSpacing
            while x < size.width {
                segments += [CGPoint(x: x, y: 0), CGPoint(x: x, y: size.height)]
                x += gridSpacing
            }
            var y = gridSpacing
            while y < size.height {
                segments += [CGPoint(x: 0, y: y), CGPoint(x: size.width, y: y)]
                y += gridSpacing
            }
            ctx.strokeLineSegments(between: segments)
        case "dotted":
            let r = dotDiameter / 2
            var y = gridSpacing
            while y < size.height {
                var x = gridSpacing
                while x < size.width {
                    ctx.addEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
                    x += gridSpacing
                }
                y += gridSpacing
            }
            ctx.fillPath()
        default:
            break
        }
    }
}

/// A small preview of a template, for the paper picker.
struct TemplatePreview: View {
    let name: String
    var pageSize: CGSize = Units.a4
    /// `#RRGGBBAA`; empty for the theme's page.
    var paperColor: String = ""
    /// A right-to-left notebook: the lined margin on the right, as on its pages.
    var rtl = false

    @Environment(\.inkColors) private var colors

    private var background: Color {
        paperColor.isEmpty ? colors.page : Color(uiColor: PaperColors.uiColor(paperColor))
    }

    var body: some View {
        Canvas { context, size in
            let line = PaperColors.isDark(paperColor)
                ? PaperColors.uiColor(PaperColors.darkLine).cgColor
                : InkColor(colors.templateLine).cgColor
            context.withCGContext { cg in
                let scale = min(size.width / pageSize.width, size.height / pageSize.height)
                cg.scaleBy(x: scale, y: scale)
                PaperTemplate.draw(name, in: cg, size: pageSize, line: line, rtl: rtl)
            }
        }
        .background(background)
        .aspectRatio(pageSize.width / pageSize.height, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                .strokeBorder(colors.outlineStrong, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }
}
