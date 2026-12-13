// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The coloured tile in front of a Settings group (Lumen board settings.js `row-icon`, kit css.js): a 30 pt rounded
// square, 8 pt corners, with a white symbol. Each group keeps its own hue in every theme, as Settings on iPadOS and iOS
// does, so a group is found by its colour as well as its name. With Increase Contrast and in e-ink mode the hues give
// way to the Settings rows' own tile (accent fill, on-accent-fill symbol), which is checked at 3:1 in every theme.
// Decoration: the group's name beside it says what it is.

/// The hue of a Settings group's tile (Lumen board settings.js `PAGES`).
public enum LumenTileHue: String, CaseIterable, Sendable {
    case gray, blue, orange, slate, teal, green, red, pink, purple, yellow, cobalt, brown, navy

    /// The board's fill, the same in light and dark.
    public var fill: Color {
        switch self {
        case .gray: Color(hex: 0x8B8D98)
        case .blue: Color(hex: 0x1F5EFF)
        case .orange: Color(hex: 0xE8772E)
        case .slate: Color(hex: 0x5B6B8C)
        case .teal: Color(hex: 0x12A594)
        case .green: Color(hex: 0x46A758)
        case .red: Color(hex: 0xE5484D)
        case .pink: Color(hex: 0xE07A98)
        case .purple: Color(hex: 0x8E4EC6)
        case .yellow: Color(hex: 0xE3AE2A)
        case .cobalt: Color(hex: 0x2F6FDB)
        case .brown: Color(hex: 0xA07553)
        case .navy: Color(hex: 0x1B2547)
        }
    }
}

public enum LumenSettingsTileLook {
    /// The largest a tile grows with Dynamic Type: a 44 pt target's size, about AX1.
    public static let maxSide: CGFloat = 44

    /// Whether the tile drops its hue for the Settings rows' tile: Increase Contrast and e-ink mode.
    public static func isPlain(increasedContrast: Bool, eink: Bool) -> Bool {
        increasedContrast || eink
    }
}

/// A Settings group's tile: `LumenSettingsTile("lock", hue: .navy)`.
public struct LumenSettingsTile: View {
    private let systemImage: String
    private let hue: LumenTileHue

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 30
    // The boards draw a 17 pt line icon (stroke 1.9 on a 24 grid) in the 30 pt tile: about a 14 pt symbol at medium
    // weight. 16 pt semibold filled the tile beside the board's rows.
    @ScaledMetric(relativeTo: .body) private var symbol: CGFloat = 14

    public init(_ systemImage: String, hue: LumenTileHue) {
        self.systemImage = systemImage
        self.hue = hue
    }

    public var body: some View {
        let plain = LumenSettingsTileLook.isPlain(increasedContrast: contrast == .increased, eink: eink)
        // The tile grows with the text up to the accessibility sizes, then stops: at the largest size an 80 pt tile
        // left the row's name a few letters a line ("Gener-al").
        let side = min(self.side, LumenSettingsTileLook.maxSide)
        let symbol = min(self.symbol, LumenSettingsTileLook.maxSide * 14 / 30)
        Image(systemName: systemImage)
            .font(.system(size: symbol, weight: .medium))
            .foregroundStyle(plain ? SettingsRowsTokens.tileSymbol(colors) : Color(hex: 0xFFFFFF))
            .frame(width: side, height: side)
            .background(RoundedRectangle(cornerRadius: side * 8 / 30, style: .continuous)
                .fill(plain ? SettingsRowsTokens.tile(colors) : hue.fill))
            .accessibilityHidden(true)
    }
}
