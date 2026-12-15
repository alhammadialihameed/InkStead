// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The ePub reader in the Lumen design (boards iPad-ePub, iPhone-ePub; gen/read/epub.js), behind LumenFlags.epub. Only
// the chrome, the library tile and the reading settings change. The book's own text, fonts and page direction are the
// book's and the reader's: nothing here draws over the text or turns a page.

/// The area's own strings, in Lumen/Epub/LumenEpub.xcstrings (en, nl, ar), in the in-app language.
enum LumenEpubStrings {
    static let table = "LumenEpub"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

enum LumenEpub {
    /// Whether the ePub reader draws its Lumen look (`LumenFlags.epub`, off by default).
    @MainActor static var isOn: Bool { LumenFlags.shared.epub }

    /// The title's second line (board `tp-sub`): the chapter, then the author, as far as each is known.
    static func subtitle(chapter: String?, author: String?) -> String? {
        let parts = [chapter, author].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    // Readium stores a multiplier. Show its equivalent on the default 16 px reading scale.
    static func textSize(_ scale: Double) -> String {
        L10n.number(Int((16 * EpubTextSize.clamped(scale)).rounded()))
    }

    /// The width of the progress bar (board `epbar`): 520 on an iPad, 330 on an iPhone, never wider than there is.
    static func progressWidth(isNarrow: Bool) -> CGFloat { isNarrow ? 330 : 520 }

    /// The name a book's tile sets on its cover: the file's name without `.epub`.
    static func coverTitle(_ fileName: String) -> String {
        fileName.lowercased().hasSuffix(".epub") ? String(fileName.dropLast(5)) : fileName
    }
}

// MARK: - Title

/// The book's title over its chapter and author (board `title-pill`): semibold 15 over medium 12, so both lines fit
/// the bar's glass group in the bar's muted
/// colour, leading on an iPad, centred on an iPhone. It wraps at the large text sizes; it never shrinks.
struct LumenEpubTitle: View {
    let title: String
    let subtitle: String?
    let centred: Bool
    let colors: Tokens.Color

    var body: some View {
        VStack(alignment: centred ? .center : .leading, spacing: 0) {
            Text(verbatim: title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .lineLimit(wrappingAtLargeSizes: 1)
            if let subtitle {
                Text(verbatim: subtitle)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
            }
        }
        .multilineTextAlignment(centred ? .center : .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Progress

/// "Page 205 of 502 · 41 % · 5 h 15 min left in book" under a 4 pt bar in the page's own ink (board `eprog`). Filled
/// from the side the book starts on: the caller draws it in screen points and passes the book's direction.
struct LumenEpubProgressBar: View {
    let progression: Double
    let rightToLeft: Bool
    let track: Color
    let fill: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: rightToLeft ? .trailing : .leading) {
                Capsule().fill(track)
                Capsule().fill(fill)
                    .frame(width: max(0, proxy.size.width * min(max(progression, 0), 1)))
            }
            .frame(height: 4)
            .frame(maxHeight: .infinity)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}

// MARK: - Hint

/// "Tap the middle of the page for controls" on a raised card over the page (board `ehint`), with OK to put it away.
/// Not glass: it is a note, not a control.
struct LumenEpubHint: View {
    let text: Text
    let onOK: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        HStack(spacing: Tokens.Spacing.s3) {
            text
                .font(.subheadline.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            InkButton(variant: .primary, action: onOK) { Text("OK") }
                .fixedSize()
                .accessibilityIdentifier("epub.hint.ok")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: 360)
        .background(shape.fill(colors.surfaceRaised))
        .lumenCardShadow(in: shape)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("epub.hint")
    }
}

// MARK: - Reading settings

/// One page colour of the reading settings (board `th-dot`): a 44 pt circle with "Aa" in the page's colours, its name
/// under it, the accent ring when chosen.
struct LumenEpubThemeDot<Swatch: View>: View {
    let name: Text
    let isOn: Bool
    let action: () -> Void
    @ViewBuilder var swatch: () -> Swatch

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            VStack(spacing: 5) {
                swatch()
                    .frame(width: 44, height: 44)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(colors.outlineStrong, lineWidth: 1))
                    .padding(3)
                    .overlay {
                        if isOn { Circle().strokeBorder(colors.accent, lineWidth: 2.5) }
                    }
                name
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(isOn ? colors.onSurface : colors.onSurfaceMuted)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minWidth: 56)
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }
}

/// A heading over a group of the reading settings (board `list-label`): semibold 13 in the muted colour.
struct LumenEpubSettingsLabel: View {
    let text: Text

    @Environment(\.inkColors) private var colors

    var body: some View {
        text
            .font(.footnote.weight(.semibold))
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Library tile

/// A book on a library tile (kit/tiles.js `epubCover`): the cover edge to edge with the spine's shade on the side the
/// book opens from. Without a cover, the title set in a serif on a quiet cover, so the tile reads as a book, not a
/// file.
struct LumenEpubCover: View {
    let title: String
    let cover: UIImage?
    /// The book opens from the right (an Arabic or Hebrew book): the spine is on the right.
    var rightToLeft = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            if let cover {
                Image(uiImage: cover)
                    .resizable()
                    .scaledToFill()
            } else {
                colors.accentContainer
                VStack(spacing: Tokens.Spacing.s2) {
                    Text(verbatim: title)
                        .font(.system(.footnote, design: .serif).weight(.semibold))
                        .foregroundStyle(colors.onAccentContainer)
                        .multilineTextAlignment(.center)
                        .lineLimit(4)
                        .minimumScaleFactor(0.8)
                    Capsule().fill(colors.onAccentContainer).frame(width: 18, height: 1.5)
                }
                .padding(Tokens.Spacing.s3)
            }
        }
        .overlay(alignment: rightToLeft ? .trailing : .leading) {
            // The spine's shade: the ink black, faint, fading into the cover.
            LinearGradient(colors: [Tokens.Ink.inkBlack, .clear],
                           startPoint: rightToLeft ? .trailing : .leading, endPoint: rightToLeft ? .leading : .trailing)
                .opacity(0.22)
                .frame(width: 7)
                .accessibilityHidden(true)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

struct LumenEpubFontChoice: View {
    let title: Text
    let selected: Bool
    let choose: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: choose) {
            title.font(.subheadline.weight(.semibold))
                .foregroundStyle(selected ? colors.surfaceRaised : colors.onSurface)
                .padding(.horizontal, Tokens.Spacing.s3)
                .padding(.vertical, Tokens.Spacing.s2)
                .background(Capsule().fill(selected ? colors.onSurface : colors.surfaceRaised))
                .overlay(Capsule().strokeBorder(selected ? colors.onSurface : colors.outlineStrong, lineWidth: 1))
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
