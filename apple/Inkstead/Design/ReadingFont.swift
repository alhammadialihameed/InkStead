// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Inkstead Text, the bundled reading font (Literata with the Arabic of
/// Markazi Text). Used for document titles, Markdown and the reader; the
/// interface keeps the system font. See design/fonts/README.md.
enum ReadingFont {
    static let family = "Inkstead Text"

    static func postScriptName(weight: UIFont.Weight, italic: Bool) -> String {
        if italic { return "InksteadText-Italic" }
        if weight >= .bold { return "InksteadText-Bold" }
        if weight >= .semibold { return "InksteadText-SemiBold" }
        return "InksteadText-Regular"
    }

    static func uiFont(size: CGFloat, weight: UIFont.Weight = .regular, italic: Bool = false) -> UIFont {
        if let font = UIFont(name: postScriptName(weight: weight, italic: italic), size: size) { return font }
        // Missing from the bundle: fall back to the system serif rather than crash.
        let base = UIFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.serif) else { return base }
        return UIFont(descriptor: descriptor, size: size)
    }

    /// Adds bold or italic to a reading font. Bold and italic together have no
    /// face, so italic wins there, like the reader on the other platforms.
    static func adding(_ trait: UIFontDescriptor.SymbolicTraits, to font: UIFont) -> UIFont? {
        guard font.fontName.hasPrefix("InksteadText-") else { return nil }
        let italic = trait.contains(.traitItalic) || font.fontName == "InksteadText-Italic"
        var weight = weight(of: font)
        if trait.contains(.traitBold) { weight = .bold }
        return uiFont(size: font.pointSize, weight: weight, italic: italic)
    }

    private static func weight(of font: UIFont) -> UIFont.Weight {
        switch font.fontName {
        case "InksteadText-Bold": .bold
        case "InksteadText-SemiBold": .semibold
        default: .regular
        }
    }

    /// Default sizes of the text styles at the standard Dynamic Type setting.
    static func size(of style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
    }
}

extension Font {
    /// The reading font at a text style's size, scaled with Dynamic Type.
    static func reading(_ style: Font.TextStyle, weight: UIFont.Weight = .regular) -> Font {
        .custom(ReadingFont.postScriptName(weight: weight, italic: false), size: ReadingFont.size(of: style), relativeTo: style)
    }

    static func reading(size: CGFloat, weight: UIFont.Weight = .regular) -> Font {
        .custom(ReadingFont.postScriptName(weight: weight, italic: false), fixedSize: size)
    }

    /// `size` at the default text size, growing and shrinking with Dynamic Type like `style`.
    static func reading(size: CGFloat, weight: UIFont.Weight = .regular, relativeTo style: Font.TextStyle) -> Font {
        .custom(ReadingFont.postScriptName(weight: weight, italic: false), size: size, relativeTo: style)
    }
}
