// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The Font picker (design/elements/font-picker.json, group 1 Controls). Apple step: own style, a list in a popover (a
// sheet on iPhone) with our rows; each name is set in its own font. A system Menu is not used: its rows can't take our
// colors or show Paper and E-ink. UIFontPickerViewController is not used: it shows only fonts installed on the device.
// VoiceOver: "Atkinson Hyperlegible, selected, button"; "More fonts…, button". HIG: Menus, Lists.

/// A font in the menu: its name (also the PostScript or family name to draw it with) and where it is from.
public struct InkFontChoice: Identifiable, Hashable, Sendable {
    public let name: String
    public let fontName: String?

    public var id: String { name }

    /// - Parameter fontName: the font to draw the name in; nil draws it in the system font.
    public init(_ name: String, fontName: String? = nil) {
        self.name = name
        self.fontName = fontName
    }
}

/// The font menu: built-in fonts, then fonts downloaded into this library, then More fonts…
public struct InkFontMenu: View {
    @Binding private var selection: String
    private let builtIn: [InkFontChoice]
    private let downloaded: [InkFontChoice]
    private let moreLabel: Text
    private let moreUnavailable: Text?
    private let onMore: () -> Void

    @Environment(\.inkColors) private var colors

    /// - Parameter moreUnavailable: why More fonts… can't open (Offline); nil while it can.
    public init(
        selection: Binding<String>,
        builtIn: [InkFontChoice],
        downloaded: [InkFontChoice],
        moreLabel: Text,
        moreUnavailable: Text? = nil,
        onMore: @escaping () -> Void
    ) {
        _selection = selection
        self.builtIn = builtIn
        self.downloaded = downloaded
        self.moreLabel = moreLabel
        self.moreUnavailable = moreUnavailable
        self.onMore = onMore
    }

    public var body: some View {
        VStack(spacing: 0) {
            ForEach(builtIn) { row($0) }
            if !downloaded.isEmpty {
                divider
                ForEach(downloaded) { row($0) }
            }
            divider
            Button(action: onMore) {
                HStack {
                    moreLabel.foregroundStyle(moreUnavailable == nil ? FontPickerTokens.more(colors) : FontPickerTokens.disabled(colors))
                    Spacer()
                    if let moreUnavailable {
                        moreUnavailable.font(.footnote).foregroundStyle(FontPickerTokens.meta(colors))
                    }
                }
                .modifier(InkFontRowFrame())
            }
            .buttonStyle(InkFontRowButton())
            .disabled(moreUnavailable != nil)
        }
    }

    private var divider: some View {
        Rectangle().fill(FontPickerTokens.divider(colors)).frame(height: 1).accessibilityHidden(true)
    }

    private func row(_ font: InkFontChoice) -> some View {
        let chosen = font.name == selection
        return Button {
            selection = font.name
        } label: {
            HStack {
                Text(verbatim: font.name)
                    .font(font.fontName.map { .custom($0, size: Tokens.TypeSize.body, relativeTo: .body) } ?? .body)
                    .foregroundStyle(FontPickerTokens.name(colors))
                Spacer()
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(FontPickerTokens.check(colors))
                    .opacity(chosen ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .modifier(InkFontRowFrame())
        }
        .buttonStyle(InkFontRowButton())
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A row of the catalog or of Settings: the name in its font, a line in it (the person's own words), what it is, and
/// Get with its progress ring while it downloads.
public struct InkFontCatalogRow: View {
    private let font: InkFontChoice
    private let preview: Text
    private let details: Text
    private let getLabel: Text
    private let progress: Double?
    private let onGet: (() -> Void)?

    @Environment(\.inkColors) private var colors

    /// - Parameters:
    ///   - progress: 0…1 while it downloads, nil otherwise.
    ///   - onGet: nil once the font is in the library.
    public init(_ font: InkFontChoice, preview: Text, details: Text, getLabel: Text, progress: Double? = nil, onGet: (() -> Void)? = nil) {
        self.font = font
        self.preview = preview
        self.details = details
        self.getLabel = getLabel
        self.progress = progress
        self.onGet = onGet
    }

    public var body: some View {
        let face: Font = font.fontName.map { .custom($0, size: Tokens.TypeSize.body, relativeTo: .body) } ?? .body
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: font.name).font(face.weight(.semibold)).foregroundStyle(FontPickerTokens.name(colors))
                // The preview wraps rather than cutting the person's own words off (the app passes one short line).
                preview.font(face).foregroundStyle(FontPickerTokens.preview(colors))
                details.font(.footnote).foregroundStyle(FontPickerTokens.meta(colors))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Tokens.Spacing.s2)
            if let progress {
                InkFontProgress(progress: progress)
                    .accessibilityLabel(Text(verbatim: font.name))
                    .accessibilityValue(Text(Double(progress), format: .percent.precision(.fractionLength(0))))
            } else if let onGet {
                // The token button style gives Get its 44 pt (56 in e-ink) target, focus ring and disabled color; as a
                // plain button only its glyphs counted (the audit measured a target far under 44 pt).
                Button(action: onGet) { getLabel }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: FontPickerTokens.get(colors), disabledFill: nil,
                                                     disabledLabel: FontPickerTokens.disabled(colors), focus: FontPickerTokens.focus(colors)))
            }
        }
        .padding(.vertical, Tokens.Spacing.s2)
    }
}

/// The ring that fills while a font downloads.
struct InkFontProgress: View {
    let progress: Double

    @Environment(\.inkColors) private var colors

    var body: some View {
        ZStack {
            Circle().stroke(FontPickerTokens.track(colors), lineWidth: 3)
            Circle().trim(from: 0, to: progress).stroke(FontPickerTokens.progress(colors), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 24, height: 24)
        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
    }
}

private struct InkFontRowFrame: ViewModifier {
    @Environment(\.inkEInk) private var eink

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget, alignment: .leading)
            .contentShape(Rectangle())
    }
}

/// The highlight under the pointer or the finger (`font-picker-hover`); the focus ring with a keyboard.
private struct InkFontRowButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkFontRowBody(label: configuration.label, pressed: configuration.isPressed)
    }
}

private struct InkFontRowBody<Label: View>: View {
    let label: Label
    let pressed: Bool

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        label
            .background { if pressed || hovering { shape.fill(FontPickerTokens.hover(colors)) } }
            .modifier(InkFocusRing(shape: shape, color: FontPickerTokens.focus(colors), isFocused: isFocused))
            .onHover { hovering = $0 }
    }
}
