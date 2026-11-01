// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// A stroke color as the core stores it: `#RRGGBBAA` in sRGB.
struct InkColor: Hashable {
    var red: Double
    var green: Double
    var blue: Double
    var alpha: Double

    /// Parses `#RRGGBBAA` or `#RRGGBB`. Returns nil for anything else.
    init?(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6 || text.count == 8, let value = UInt64(text, radix: 16) else { return nil }
        let rgba = text.count == 6 ? (value << 8) | 0xFF : value
        red = Double((rgba >> 24) & 0xFF) / 255
        green = Double((rgba >> 16) & 0xFF) / 255
        blue = Double((rgba >> 8) & 0xFF) / 255
        alpha = Double(rgba & 0xFF) / 255
    }

    /// A near-black or dark gray ink, which would vanish on the dark UI.
    var isDarkNeutral: Bool {
        let hi = max(red, green, blue), lo = min(red, green, blue)
        return hi - lo < 0.1 && hi < 0.35
    }

    /// The color to show in the UI chrome: dark inks are lifted to the display cap
    /// in the dark theme, as on a tinted page (design/dark-pages.md).
    func uiColor(scheme: ColorScheme, colors: Tokens.Color) -> Color {
        scheme == .dark && isDarkNeutral ? colors.inkDisplayCap : color
    }

    init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    /// The sRGB components of a SwiftUI color, such as one from the tokens.
    init(_ color: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(
            red: min(max(Double(r), 0), 1), green: min(max(Double(g), 0), 1),
            blue: min(max(Double(b), 0), 1), alpha: min(max(Double(a), 0), 1)
        )
    }

    var hex: String {
        func byte(_ v: Double) -> Int { Int((v * 255).rounded()) }
        return String(format: "#%02X%02X%02X%02X", byte(red), byte(green), byte(blue), byte(alpha))
    }

    var cgColor: CGColor {
        CGColor(srgbRed: red, green: green, blue: blue, alpha: alpha)
    }

    var color: Color {
        Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    /// Same color, `#RRGGBBAA`, for comparing values that differ only in case or alpha notation.
    static func normalized(_ hex: String) -> String {
        InkColor(hex: hex)?.hex ?? hex.uppercased()
    }
}

/// The default palette of PEN-08, taken from the generated tokens, with the
/// names the screen reader announces.
enum InkPalette {
    struct Entry: Identifiable, Hashable {
        let name: String
        let hex: String
        var id: String { hex }
        var color: Color { InkColor(hex: hex)?.color ?? .black }
        /// The name in the interface language; `name` stays English.
        var title: String { L10n.color(name) }
    }

    static let pens: [Entry] = [
        entry("Black", Tokens.Ink.inkBlack),
        entry("Gray", Tokens.Ink.inkGray),
        entry("Blue", Tokens.Ink.inkBlue),
        entry("Light blue", Tokens.Ink.inkLightBlue),
        entry("Red", Tokens.Ink.inkRed),
        entry("Pink", Tokens.Ink.inkPink),
        entry("Green", Tokens.Ink.inkGreen),
        entry("Olive", Tokens.Ink.inkOlive),
        entry("Orange", Tokens.Ink.inkOrange),
        entry("Brown", Tokens.Ink.inkBrown),
        entry("Purple", Tokens.Ink.inkPurple),
        entry("White", Tokens.Ink.inkWhite),
    ]

    static let highlighters: [Entry] = [
        entry("Yellow", Tokens.Ink.hlYellow),
        entry("Green", Tokens.Ink.hlGreen),
        entry("Pink", Tokens.Ink.hlPink),
        entry("Blue", Tokens.Ink.hlBlue),
    ]

    static func colors(for tool: InkTool) -> [Entry] {
        tool == .highlighter ? highlighters : pens
    }

    /// The three quick colors in the tool tray for a pen.
    static func quickColors(for tool: InkTool) -> [Entry] {
        tool == .highlighter ? Array(highlighters.prefix(3)) : [pens[0], pens[2], pens[4]]
    }

    /// A palette color by its own name; any other color by the closest one
    /// in the palette (UI-20 item 12), never its code.
    static func name(for hex: String) -> String {
        let normalized = InkColor.normalized(hex)
        let all = pens + highlighters
        if let exact = all.first(where: { $0.hex == normalized }) { return exact.name }
        guard let color = InkColor(hex: hex) else { return normalized }
        return all.min { distance($0, color) < distance($1, color) }?.name ?? normalized
    }

    /// Weighted for the eye, as on Android and HarmonyOS: green counts
    /// most, blue least. Alpha is left out.
    private static func distance(_ entry: Entry, _ color: InkColor) -> Double {
        guard let other = InkColor(hex: entry.hex) else { return .infinity }
        let dr = (other.red - color.red) * 255, dg = (other.green - color.green) * 255, db = (other.blue - color.blue) * 255
        return 2 * dr * dr + 4 * dg * dg + 3 * db * db
    }

    /// The color's name in the interface language.
    static func title(for hex: String) -> String {
        L10n.color(name(for: hex))
    }

    private static func entry(_ name: String, _ color: Color) -> Entry {
        Entry(name: name, hex: InkColor(color).hex)
    }
}

extension UIColor {
    /// `#RRGGBBAA` of the color's sRGB components.
    var inkHex: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return InkColor(
            red: min(max(Double(r), 0), 1), green: min(max(Double(g), 0), 1),
            blue: min(max(Double(b), 0), 1), alpha: min(max(Double(a), 0), 1)
        ).hex
    }
}
