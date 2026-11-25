// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import SwiftUI
import UIKit

/// The words on a collaborator's own color (avatar initials, name tag, pointer ring, "Following" pill): the ink
/// palette's black or the light theme's page white, whichever contrasts more. A light person color (yellow, light
/// green) gets dark words and a deep one light words; every palette color reaches 4.5:1. Android does the same
/// (`onPeerColor`).
enum PeerColor {
    static let dark = UIColor(Tokens.Ink.inkBlack)
    static let light = UIColor(Tokens.Theme.light.colors.page)

    static func words(on color: UIColor) -> UIColor {
        contrast(color, dark) >= contrast(color, light) ? dark : light
    }

    static func words(onARGB argb: UInt32) -> Color {
        Color(uiColor: words(on: UIColor(argb: argb)))
    }

    /// WCAG contrast ratio of two opaque colors.
    static func contrast(_ a: UIColor, _ b: UIColor) -> Double {
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// WCAG relative luminance, from the sRGB components.
    static func luminance(_ color: UIColor) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func linear(_ c: CGFloat) -> Double {
            let c = Double(min(max(c, 0), 1))
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
}
