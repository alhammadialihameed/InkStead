// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Scan in the Lumen design (boards/apple/iPad-Scan and iPhone-Scan), behind its Lumen flag, off by default. The
// camera is the system's document camera and stays as it is; this restyles only the app's own surfaces around it:
// Review scan's bar buttons (glass over the light surface) and page tools (solid, 26 pt corners, over the dark stage),
// the start and camera-off card, and the save sheet's choices and buttons. Presentation only: the pages, the crop, the filters, saving and text recognition are
// the ScanSession's, unchanged.

/// The Lumen Scan words (table "LumenScan").
enum LumenScanStrings {
    static let table = "LumenScan"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

/// A control floating over the camera or the scanned page. Lumen: Liquid Glass (solid with Reduce Transparency,
/// Increase Contrast, in e-ink and before iOS 26). Classic: the raised fill with its outline, as before.
struct ScanControlSurface<S: InsettableShape>: ViewModifier {
    let lumen: Bool
    let shape: S
    var shadow = false

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if lumen {
            content.lumenGlass(in: shape, interactive: false)
        } else if shadow {
            content
                .background(shape.fill(colors.surfaceRaised))
                .overlay(shape.strokeBorder(colors.outline))
                .shadow(color: .black.opacity(0.18), radius: 14, y: 6)
        } else {
            content
                .background(shape.fill(colors.surfaceRaised))
                .overlay(shape.strokeBorder(colors.outline))
        }
    }
}

/// A wide button of the scan screens: filled (the accent), outlined or plain. Lumen: a capsule; classic: 12 pt corners.
struct ScanWideButtonShape: ViewModifier {
    let lumen: Bool
    let filled: Bool
    let plain: Bool

    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        let radius: CGFloat = lumen ? 100 : 12
        content.background {
            if filled {
                RoundedRectangle(cornerRadius: radius, style: .continuous).fill(colors.accent)
            } else if !plain {
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(colors.outline)
            }
        }
    }
}

extension View {
    /// A scan control's surface: glass in Lumen, the raised fill and outline otherwise.
    func scanControlSurface<S: InsettableShape>(_ shape: S, lumen: Bool, shadow: Bool = false) -> some View {
        modifier(ScanControlSurface(lumen: lumen, shape: shape, shadow: shadow))
    }

    /// A scan screen's wide button: a capsule in Lumen, 12 pt corners otherwise.
    func scanWideButton(lumen: Bool, filled: Bool, plain: Bool = false) -> some View {
        modifier(ScanWideButtonShape(lumen: lumen, filled: filled, plain: plain))
    }
}

/// Lumen: the save sheet's choice as a hue tile (a new PDF red, notebook pages orange, a note attachment blue).
enum LumenScanTile {
    static func hue(_ destination: ScanDestination) -> LumenTileHue {
        switch destination {
        case .pdf: .red
        case .notebook: .orange
        case .attachment: .blue
        }
    }
}
