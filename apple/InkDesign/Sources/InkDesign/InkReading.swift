// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Group 6 Notes and reading, batch C: Extra margin, Excerpt, PDF form field, ePub reader settings and Look up card
// (design/elements/*.json). iOS has no control for these (PDFKit's widgets keep their own editing; we draw the form
// field's edges around them), so they are our own views from the element tokens. The same names as on Android and
// HarmonyOS.

/// A button that draws only its label in the element's tokens (disabled colors included) with the press scale; unlike
/// `.plain` it doesn't fade a disabled button (#237: disabled uses on-surface-disabled, never opacity).
private struct InkReadingPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        InkReadingPressBody(configuration: configuration)
    }
}

private struct InkReadingPressBody: View {
    let configuration: ButtonStyleConfiguration

    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.inkReduceMotion) private var appReduceMotion
    @Environment(\.inkEInk) private var eink

    var body: some View {
        let motion = InkElementMotion(reduced: systemReduceMotion || appReduceMotion, eink: eink)
        configuration.label
            .scaleEffect(configuration.isPressed && motion.moves ? 0.96 : 1)
            .animation(motion.movement(Tokens.Motion.select), value: configuration.isPressed)
    }
}

// MARK: Extra margin

/// The numbers of an extra margin: the width as a share of the page, kept between 10 and 100 percent in 10 % steps.
public enum InkMarginWidth {
    public static func step(_ share: Double, up: Bool) -> Double {
        min(1, max(0.1, ((share * 10).rounded() + (up ? 1 : -1)) / 10))
    }
}

/// Extra margin (group 6, element 12), the pull handle on the page edge: its grip, adjustable for VoiceOver ("Extra
/// margin, 40 percent of the page, adjustable", `label` and `value`). The paper beside the page is `InkMarginPaper`.
public struct InkMarginHandle: View {
    let label: Text
    let value: Text
    let onAdjust: (_ wider: Bool) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isFocused) private var isFocused

    public init(label: Text, value: Text, onAdjust: @escaping (_ wider: Bool) -> Void) {
        self.label = label
        self.value = value
        self.onAdjust = onAdjust
    }

    public var body: some View {
        let shape = Capsule()
        VStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { _ in
                Capsule().fill(isEnabled ? ExtraMarginTokens.grip(colors) : ExtraMarginTokens.disabled(colors)).frame(width: 10, height: 2)
            }
        }
        .frame(width: 20, height: 56)
        .background(shape.fill(ExtraMarginTokens.handle(colors)))
        .overlay(shape.strokeBorder(isEnabled ? ExtraMarginTokens.handleEdge(colors) : ExtraMarginTokens.disabled(colors), lineWidth: 1))
        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget + 16)
        .contentShape(Rectangle())
        .modifier(InkFocusRing(shape: shape, color: ExtraMarginTokens.focus(colors), isFocused: isFocused))
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            guard isEnabled else { return }
            switch direction {
            case .increment: onAdjust(true)
            case .decrement: onAdjust(false)
            @unknown default: break
            }
        }
    }
}

/// The margin's own paper, its lines and the lasso line where it joins the page (on the leading edge).
public struct InkMarginPaper: View {
    let lineGap: CGFloat

    @Environment(\.inkColors) private var colors

    public init(lineGap: CGFloat = 28) {
        self.lineGap = lineGap
    }

    public var body: some View {
        ZStack(alignment: .leading) {
            ExtraMarginTokens.paper(colors)
            InkMarginLines(gap: lineGap).stroke(ExtraMarginTokens.lines(colors), lineWidth: 1)
            Rectangle().fill(ExtraMarginTokens.join(colors)).frame(width: 2)
        }
        .accessibilityHidden(true)
    }
}

private struct InkMarginLines: Shape {
    let gap: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        var y = gap
        while y < rect.height {
            p.move(to: CGPoint(x: rect.minX, y: y))
            p.addLine(to: CGPoint(x: rect.maxX, y: y))
            y += gap
        }
        return p
    }
}

// MARK: Excerpt

/// Excerpt (group 6, element 13): the clipping as it is on the page's paper, and the footer that names the source
/// and opens it; a missing source is dimmed with the words. VoiceOver: "Excerpt, image: … From Mechanics, page 112,
/// link." (`spoken`).
public struct InkExcerpt: View {
    let clipping: Image
    let source: Text
    let isMissing: Bool
    let spoken: Text
    let onSource: () -> Void

    @Environment(\.inkColors) private var colors

    public init(clipping: Image, source: Text, isMissing: Bool = false, spoken: Text, onSource: @escaping () -> Void) {
        self.clipping = clipping
        self.source = source
        self.isMissing = isMissing
        self.spoken = spoken
        self.onSource = onSource
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
        VStack(spacing: 0) {
            clipping.resizable().scaledToFit()
                .frame(maxWidth: .infinity)
                .background(ExcerptTokens.clip(colors))
                .accessibilityHidden(true)
            Button(action: onSource) {
                HStack(spacing: 4) {
                    Image(systemName: isMissing ? "link.badge.plus" : "link").font(.caption)
                    source.font(.caption)
                }
                .foregroundStyle(isMissing ? ExcerptTokens.disabled(colors) : ExcerptTokens.source(colors))
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .padding(.horizontal, Tokens.Spacing.s2)
                .background(ExcerptTokens.footer(colors))
                .contentShape(Rectangle())
            }
            .buttonStyle(InkReadingPressStyle())
            .disabled(isMissing)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(ExcerptTokens.edge(colors), lineWidth: 1))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(isMissing ? [] : .isLink)
    }
}

// MARK: PDF form field

/// PDF form field (group 6, element 14): the edge we draw around one of PDFKit's widgets while Highlight fields is on,
/// the doubled edge with its ring on the focused field, and a signature field's dashed edge. PDFKit keeps the field's
/// own editing and accessibility; the field keeps the PDF's box.
public struct InkFormFieldFrame: View {
    let isFocused: Bool
    let isSignature: Bool
    let isShown: Bool

    @Environment(\.inkColors) private var colors

    public init(isFocused: Bool = false, isSignature: Bool = false, isShown: Bool = true) {
        self.isFocused = isFocused
        self.isSignature = isSignature
        self.isShown = isShown
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 2, style: .continuous)
        ZStack {
            if isShown || isFocused {
                if isSignature {
                    shape.strokeBorder(PdfFormFieldTokens.disabled(colors), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                } else {
                    shape.strokeBorder(PdfFormFieldTokens.edge(colors), lineWidth: isFocused ? 2 : 1)
                }
            }
            if isFocused {
                shape.inset(by: -4).stroke(PdfFormFieldTokens.focus(colors), lineWidth: 2)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: ePub reader settings

/// ePub reader settings (group 6, element 15), a page color: the color with its Aa sample in the reading text color,
/// its edge, and the accent ring around the chosen one. VoiceOver: "Sepia, page color, selected, 2 of 4" (`label`).
public struct InkPageColorOption: View {
    let page: Color
    let ink: Color
    let label: Text
    let isChosen: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isFocused) private var isFocused

    public init(page: Color, ink: Color, label: Text, isChosen: Bool, action: @escaping () -> Void) {
        self.page = page
        self.ink = ink
        self.label = label
        self.isChosen = isChosen
        self.action = action
    }

    public var body: some View {
        let shape = Circle()
        Button(action: action) {
            Text(verbatim: "Aa").font(.headline).foregroundStyle(ink)
                .frame(width: 48, height: 48)
                .background(shape.fill(page))
                .overlay(shape.strokeBorder(EpubReaderSettingsTokens.swatchEdge(colors), lineWidth: 1))
                .overlay { if isChosen { shape.inset(by: -4).stroke(EpubReaderSettingsTokens.chosen(colors), lineWidth: 2.5) } }
                .frame(width: 60, height: 60)
        }
        .buttonStyle(InkReadingPressStyle())
        .modifier(InkFocusRing(shape: shape, color: EpubReaderSettingsTokens.focus(colors), isFocused: isFocused))
        .accessibilityLabel(label)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// A reading choice (a typeface, columns): the sunken option, the chosen one with its accent edge. Dimmed where it
/// can't apply (two columns on a narrow screen).
public struct InkReaderOption: View {
    let label: Text
    let isChosen: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.isEnabled) private var isEnabled

    public init(_ label: Text, isChosen: Bool, action: @escaping () -> Void) {
        self.label = label
        self.isChosen = isChosen
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        Button(action: action) {
            label.font(.subheadline)
                .foregroundStyle(isEnabled ? EpubReaderSettingsTokens.text(colors) : EpubReaderSettingsTokens.disabled(colors))
                .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget)
                .background(shape.fill(EpubReaderSettingsTokens.option(colors)))
                .overlay { if isChosen { shape.strokeBorder(EpubReaderSettingsTokens.chosen(colors), lineWidth: 2) } }
        }
        .buttonStyle(InkReadingPressStyle())
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

// MARK: Look up card

/// A way on from a Look up card: Search this book (6 results), Your notes, Search the web; dimmed with why (offline).
public struct InkLookUpAction: Identifiable {
    public let id: String
    let label: Text
    let detail: Text?
    let isAvailable: Bool
    let action: () -> Void

    public init(_ id: String, label: Text, detail: Text? = nil, isAvailable: Bool = true, action: @escaping () -> Void) {
        self.id = id
        self.label = label
        self.detail = detail
        self.isAvailable = isAvailable
        self.action = action
    }
}

/// Look up card (group 6, element 16): the word and what it is, the meaning, the ways on and Close. A footnote or a
/// translation uses the same card with its own actions.
public struct InkLookUpCard: View {
    let word: Text
    let meta: Text?
    let text: Text
    let actions: [InkLookUpAction]
    let closeLabel: Text
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors

    public init(word: Text, meta: Text? = nil, text: Text, actions: [InkLookUpAction], closeLabel: Text, onClose: @escaping () -> Void) {
        self.word = word
        self.meta = meta
        self.text = text
        self.actions = actions
        self.closeLabel = closeLabel
        self.onClose = onClose
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    word.font(.title3.weight(.semibold)).foregroundStyle(LookUpCardTokens.word(colors))
                    if let meta { meta.font(.footnote).foregroundStyle(LookUpCardTokens.meta(colors)) }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(action: onClose) { Image(systemName: "xmark").font(.body.weight(.semibold)) }
                    .buttonStyle(InkTokenButtonStyle(fill: nil, label: LookUpCardTokens.action(colors), disabledFill: nil,
                                                     disabledLabel: LookUpCardTokens.disabled(colors), focus: LookUpCardTokens.focus(colors)))
                    .accessibilityLabel(closeLabel)
            }
            text.font(.body).foregroundStyle(LookUpCardTokens.text(colors))
            ForEach(actions) { action in
                Button(action: action.action) {
                    HStack {
                        action.label
                        Spacer()
                        if let detail = action.detail { detail.font(.footnote) }
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold))
                    }
                    .font(.subheadline)
                    .foregroundStyle(action.isAvailable ? LookUpCardTokens.action(colors) : LookUpCardTokens.disabled(colors))
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                        .strokeBorder(LookUpCardTokens.actionEdge(colors), lineWidth: 1))
                    .contentShape(Rectangle())
                }
                .buttonStyle(InkReadingPressStyle())
                .disabled(!action.isAvailable)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(Tokens.Spacing.s4)
        .background(shape.fill(LookUpCardTokens.card(colors)))
        .overlay(shape.strokeBorder(LookUpCardTokens.edge(colors), lineWidth: 1))
    }
}
