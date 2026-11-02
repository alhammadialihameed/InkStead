// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The Inkstead mark from design/logo: an arch in the accent color with a
/// highlighter-yellow door and a dot cut out above it.
struct BrandMark: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            MarkArch().fill(colors.accent, style: FillStyle(eoFill: true))
            MarkDoor().fill(Tokens.Ink.hlYellow)
        }
        .aspectRatio(MarkGeometry.width / MarkGeometry.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The mark next to the wordmark, as at the top of the sidebar.
struct BrandHeader: View {
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            BrandMark()
                .frame(height: 26)
            Text(verbatim: "Inkstead")
                .font(.reading(size: 20, weight: .semibold, relativeTo: .title3))
                .foregroundStyle(colors.onSurface)
        }
        // The bar item would squeeze the wordmark to its first letters.
        .fixedSize()
        // It sits in the navigation bar, which grows only so far.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Inkstead"))
        .accessibilityIdentifier("brand")
        .accessibilityAddTraits(.isHeader)
    }
}

/// The arch in its own box: 56 wide, 66 high (the SVG's 120 grid, cropped).
private enum MarkGeometry {
    static let width: CGFloat = 56
    static let height: CGFloat = 66

    static func transform(in rect: CGRect) -> CGAffineTransform {
        let scale = min(rect.width / width, rect.height / height)
        let dx = rect.minX + (rect.width - width * scale) / 2
        let dy = rect.minY + (rect.height - height * scale) / 2
        return CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale)
    }

    /// A rounded top: straight sides from `bottom` up to a half circle whose
    /// highest point is `top`.
    static func archPath(left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) -> Path {
        let radius = (right - left) / 2
        let center = CGPoint(x: left + radius, y: top + radius)
        var path = Path()
        path.move(to: CGPoint(x: left, y: bottom))
        path.addLine(to: CGPoint(x: left, y: center.y))
        // Angles grow clockwise on screen (y points down): 180° is the left
        // end, 270° the top, 360° the right end.
        path.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addLine(to: CGPoint(x: right, y: bottom))
        path.closeSubpath()
        return path
    }
}

private struct MarkArch: Shape {
    func path(in rect: CGRect) -> Path {
        var path = MarkGeometry.archPath(left: 0, right: 56, top: 0, bottom: 66)
        // The dot of the i, cut out with the even-odd rule.
        path.addEllipse(in: CGRect(x: 23, y: 11, width: 10, height: 10))
        return path.applying(MarkGeometry.transform(in: rect))
    }
}

private struct MarkDoor: Shape {
    func path(in rect: CGRect) -> Path {
        MarkGeometry.archPath(left: 20, right: 36, top: 34, bottom: 66)
            .applying(MarkGeometry.transform(in: rect))
    }
}
