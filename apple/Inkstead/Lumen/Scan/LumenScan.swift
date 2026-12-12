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

/// Lumen: the filters' short names on the page tools (review 3: "Black and white" pushed the bar wide on an iPhone).
/// VoiceOver keeps the full name (`ScanFilter.title`).
enum LumenScanFilterName {
    static func short(_ filter: ScanFilter) -> String {
        switch filter {
        case .original: LumenScanStrings.tr("Original")
        case .greyscale: LumenScanStrings.tr("Gray")
        case .blackAndWhite: LumenScanStrings.tr("B&W")
        }
    }
}

/// Lumen: a file name or path shown in a right-to-left language with its left-to-right runs ("2026-12-11.pdf")
/// held left to right between two left-to-right marks, so a date and its extension read in order (the date came
/// isolated on its own from the localized name, which put ".pdf" on the far side of it). The display text only; the
/// name saved is untouched.
enum LumenScanText {
    private static let runs = try? NSRegularExpression(pattern: "[\\p{Latin}\\p{Nd}](?:[\\p{Latin}\\p{Nd}._\\- /]*[\\p{Latin}\\p{Nd}])?")

    /// The direction marks a localized format puts around its arguments (the date in "Scan %@" comes isolated), which
    /// would cut ".pdf" off from the date; the run gets its own marks instead.
    private static let marks: Set<Unicode.Scalar> = ["\u{200E}", "\u{200F}", "\u{2066}", "\u{2067}", "\u{2068}", "\u{2069}"]

    static func isolatingRuns(_ text: String) -> String {
        guard let runs else { return text }
        var plain = String.UnicodeScalarView()
        plain.append(contentsOf: text.unicodeScalars.filter { !marks.contains($0) })
        let source = String(plain) as NSString
        var out = ""
        var last = 0
        for match in runs.matches(in: source as String, range: NSRange(location: 0, length: source.length)) {
            out += source.substring(with: NSRange(location: last, length: match.range.location - last))
            out += "\u{200E}" + source.substring(with: match.range) + "\u{200E}"
            last = match.range.location + match.range.length
        }
        return out + source.substring(from: last)
    }
}
