// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The brand tile of the Lumen boards (`sb-mark`): the Lumen Arch app icon, a blue tile with the white arch and its
/// yellow door. The FirstRun welcome shows it large (76 or 66, radius 21) with its mark drawn in; the sidebar's library
/// header shows it at 30, radius 9. It is the app icon's art, so it looks the same in every theme. Decoration: hidden
/// from VoiceOver, the words next to it say what it is.
struct LumenBrandTile<Mark: View>: View {
    let side: CGFloat
    let radius: CGFloat
    let mark: Mark

    init(side: CGFloat, radius: CGFloat, @ViewBuilder mark: () -> Mark) {
        self.side = side
        self.radius = radius
        self.mark = mark()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            LinearGradient(colors: LumenBrandArt.tile, startPoint: .topLeading, endPoint: .bottomTrailing)
            // The icon's soft highlight over its upper half.
            LinearGradient(colors: LumenBrandArt.highlight, startPoint: .top, endPoint: .bottom)
                .frame(height: side / 2)
                .frame(maxHeight: .infinity, alignment: .top)
            // The arch sits at 32...88 by 30...96 on the icon's 120 grid: 55 % of the tile high, a little below centre.
            mark
                .frame(height: side * 66 / 120)
                .offset(y: side * 3 / 120)
        }
        .frame(width: side, height: side)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LumenBrandArt.edge, lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

extension LumenBrandTile where Mark == LumenBrandArch {
    /// The tile with its still mark.
    init(side: CGFloat, radius: CGFloat) {
        self.init(side: side, radius: radius) { LumenBrandArch() }
    }
}

/// The icon's arch: white, with the dot of the i cut out and the yellow door, in the arch's own 56 by 66 box.
struct LumenBrandArch: View {
    var body: some View {
        ZStack {
            LumenArchShape(cutsDot: true).fill(LumenBrandArt.arch, style: FillStyle(eoFill: true))
            LumenArchShape(door: true).fill(LumenBrandArt.door)
        }
        .aspectRatio(56.0 / 66.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The arch (56 by 66, a half circle on straight sides) or its door, scaled into the rect.
struct LumenArchShape: Shape {
    var door = false
    var cutsDot = false

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / 56, rect.height / 66)
        let dx = rect.minX + (rect.width - 56 * scale) / 2
        let dy = rect.minY + (rect.height - 66 * scale) / 2
        var path = door ? Self.arch(left: 18.5, right: 37.5, top: 33.5, bottom: 66) : Self.arch(left: 0, right: 56, top: 0, bottom: 66)
        if cutsDot, !door { path.addEllipse(in: CGRect(x: 22.5, y: 10.5, width: 11, height: 11)) }
        return path.applying(CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale))
    }

    private static func arch(left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) -> Path {
        let radius = (right - left) / 2
        let center = CGPoint(x: left + radius, y: top + radius)
        var path = Path()
        path.move(to: CGPoint(x: left, y: bottom))
        path.addLine(to: CGPoint(x: left, y: center.y))
        path.addArc(center: center, radius: radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addLine(to: CGPoint(x: right, y: bottom))
        path.closeSubpath()
        return path
    }
}

/// The Lumen Arch icon's colors (design/logo, kit/brand/lumen-arch-icon.svg).
enum LumenBrandArt {
    // ink-content-begin: the app icon's own art, drawn the same in every theme as the icon on the Home Screen
    static let tile = [Color(hex: 0x4F86FF), Color(hex: 0x1F5EFF), Color(hex: 0x1236B8)]
    static let highlight = [Color(hex: 0xFFFFFF, opacity: 0.22), Color(hex: 0xFFFFFF, opacity: 0)]
    static let arch = Color(hex: 0xFFFFFF)
    static let door = Color(hex: 0xFFE24D)
    static let edge = Color(hex: 0x000000, opacity: 0.1)
    // ink-content-end
}
