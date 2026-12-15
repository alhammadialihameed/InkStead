// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The filled folder from the kit's 24-unit icon grid. Custom symbols take
/// precedence and an uncoloured folder follows the library accent.
struct LumenFolderGlyph: View {
    let entry: LibraryEntry
    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 20

    var body: some View {
        Group {
            if let symbol = entry.folderSymbol {
                Image(systemName: symbol.systemImage)
                    .font(.system(size: size * 0.85))
            } else {
                LumenFolderShape()
                    .fill()
                    .overlay {
                        LumenFolderShape().stroke(style: StrokeStyle(lineWidth: size / 20, lineJoin: .round))
                    }
            }
        }
        .frame(width: size, height: size)
        .foregroundStyle(entry.folderColor?.color ?? colors.accent)
        .accessibilityHidden(true)
    }
}

private struct LumenFolderShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 3.5, y: 6.5))
        path.addArc(center: CGPoint(x: 5, y: 6.5), radius: 1.5, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        path.addLine(to: CGPoint(x: 9.2, y: 5))
        path.addLine(to: CGPoint(x: 11.2, y: 7.2))
        path.addLine(to: CGPoint(x: 19, y: 7.2))
        path.addArc(center: CGPoint(x: 19, y: 8.7), radius: 1.5, startAngle: .degrees(-90), endAngle: .zero, clockwise: false)
        path.addLine(to: CGPoint(x: 20.5, y: 18))
        path.addArc(center: CGPoint(x: 19, y: 18), radius: 1.5, startAngle: .zero, endAngle: .degrees(90), clockwise: false)
        path.addLine(to: CGPoint(x: 5, y: 19.5))
        path.addArc(center: CGPoint(x: 5, y: 18), radius: 1.5, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        path.closeSubpath()
        return path.applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)
            .scaledBy(x: rect.width / 24, y: rect.height / 24))
    }
}

/// Keep the count in the same column for places and folders.
struct LumenSidebarCount: View {
    let value: Int
    let selected: Bool
    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .subheadline) private var size: CGFloat = 14

    var body: some View {
        Text(verbatim: L10n.number(value))
            .font(.system(size: size, weight: selected ? .semibold : .medium).monospacedDigit())
            .foregroundStyle(selected ? colors.accent : SidebarTokens.subtitle(colors))
            .fixedSize()
    }
}
