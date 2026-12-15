// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Slides in the Lumen design (board proto/lumen/gen/ink/slides.js), behind `LumenFlags.slides`, off by default. Only
// our chrome around the slides changes: the split chooser, the control bar over the slide, the presenter view's frame
// and the empty state. The slides keep their own look and reading direction. Presentation only: every action here is a
// closure the slide show passes in; nothing in this file presents, exports, saves or reaches a key
// (`LumenSlidesTests` keeps it that way).

/// The Lumen slides' own strings, in Lumen/Slides/LumenSlides.xcstrings (en, nl, ar), in the in-app language.
enum LumenSlidesStrings {
    static let table = "LumenSlides"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

enum LumenSlides {
    /// Whether the slide show draws its Lumen chrome (`LumenFlags.slides`, off by default).
    @MainActor static var isOn: Bool { LumenFlags.shared.slides }

    static func name(_ mode: SlideSplitMode, short: Bool = false) -> String {
        switch mode {
        case .dividers: short ? LumenSlidesStrings.tr("Slide breaks") : LumenSlidesStrings.tr("Slide breaks (---)")
        case .heading1: LumenSlidesStrings.tr("Level 1 headings")
        case .heading2: LumenSlidesStrings.tr("Level 2 headings")
        case .singleScrolling: LumenSlidesStrings.tr("One scrolling slide")
        }
    }

    /// Use only audience markup. In particular, never fall back to the source Markdown or speaker notes.
    static func caption(_ slide: SlideEntry) -> String {
        let html = slide.html
        let first = html.range(of: #"<(h[1-6]|p|li)\b[^>]*>.*?</\1>"#, options: [.regularExpression, .caseInsensitive])
        let content = first.map { String(html[$0]) } ?? String(html.prefix(512))
        let plain = content.replacingOccurrences(of: "<[^>]*>", with: "", options: .regularExpression)
        return plain.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&").split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// What each way of splitting does, under its name in the chooser (board `splitSheet`).
    static func detail(_ mode: SlideSplitMode) -> String {
        switch mode {
        case .dividers: LumenSlidesStrings.tr("A line of three dashes starts a new slide")
        case .heading1: LumenSlidesStrings.tr("Each # heading starts a new slide")
        case .heading2: LumenSlidesStrings.tr("Each ## heading starts a new slide")
        case .singleScrolling: LumenSlidesStrings.tr("The whole note on one slide that scrolls")
        }
    }

    /// "3 / 14" in the bar, in the in-app language's digits.
    static func counter(index: Int, count: Int) -> String {
        L10n.number(index + 1) + " / " + L10n.number(count)
    }

    /// "Slide 3 of 14" in the presenter view.
    static func slideOf(index: Int, count: Int) -> String {
        LumenSlidesStrings.tr("Slide \(L10n.number(index + 1)) of \(L10n.number(count))")
    }
}

// MARK: Split chooser

/// "Split into slides" (board `splitSheet`): what it does, the four split rows in one card with live slide counts and
/// checkmark, the miniature slide strip at the foot, and Done.
struct LumenSlideSplitChooser: View {
    let modes: [SlideSplitMode]
    let count: (SlideSplitMode) -> Int?
    var current: SlideSplitMode? = nil
    var loading = false
    var warning: String? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    let onChoose: (SlideSplitMode) -> Void
    let onCancel: () -> Void

    @Environment(\.inkColors) private var colors

    private var activeCount: Int? {
        current.flatMap(count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                    Text(verbatim: LumenSlidesStrings.tr("Split into slides"))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(colors.onSurface)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Tokens.Spacing.s2)
                    InkTapArea(action: onCancel) {
                        Text(k: "Done")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(colors.accent)
                            .frame(minWidth: Tokens.Size.hitTarget, minHeight: Tokens.Size.hitTarget, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("slides.split.cancel")
                }
                Text(verbatim: LumenSlidesStrings.tr("Choose where a new slide starts. Stored with this note."))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let warning {
                HStack(alignment: .top, spacing: Tokens.Spacing.s2) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(colors.accent)
                        .accessibilityHidden(true)
                    Text(verbatim: warning)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Tokens.Spacing.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 0.5))
                .accessibilityIdentifier("slides.split.warning")
            }
            VStack(spacing: 0) {
                ForEach(Array(modes.enumerated()), id: \.element) { index, mode in
                    if index > 0 {
                        Rectangle().fill(colors.outline).frame(height: 0.5)
                            .padding(.leading, Tokens.Spacing.s4)
                            .accessibilityHidden(true)
                    }
                    row(mode)
                }
            }
            .lumenCard(radius: Tokens.Radius.card, padding: 0)
            if let current, let activeCount, activeCount > 0 {
                slideStrip(mode: current, count: activeCount)
            }
        }
        .padding(Tokens.Spacing.s6)
        .frame(maxWidth: 540)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.sheet, style: .continuous).fill(colors.surfaceGrouped))
        .padding(Tokens.Spacing.s4)
        // The whole screen is the slide show's stage, not only the card's frame.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("slides.splitChooser")
    }

    private func slideStrip(mode: SlideSplitMode, count: Int) -> some View {
        let shown = mode == .singleScrolling ? 1 : min(6, count)
        let label = mode == .singleScrolling
            ? LumenSlidesStrings.tr("1 scrolling slide")
            : (count == 1 ? L10n.number(1) + " " + LumenSlidesStrings.tr("slide") : L10n.number(count) + " " + LumenSlidesStrings.tr("slides"))
        return HStack(spacing: 6) {
            ForEach(0..<shown, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(colors.surfaceRaised)
                    .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(colors.outlineStrong, lineWidth: 1))
                    .frame(width: 40, height: 22.5)
                    .accessibilityHidden(true)
            }
            Text(verbatim: label)
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.leading, 4)
        }
        .padding(.horizontal, 6)
        .padding(.top, 2)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("slides.split.strip")
    }

    private func row(_ mode: SlideSplitMode) -> some View {
        let slides = count(mode)
        return InkTapArea {
            onChoose(mode)
        } label: {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                                     : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
            layout {
                Image(systemName: mode.systemImage)
                    .foregroundStyle(current == mode ? colors.accent : colors.onSurfaceMuted)
                    .frame(width: 26)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: LumenSlides.name(mode))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                    Text(verbatim: LumenSlides.detail(mode))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if let slides {
                    Text(k: slides == 1 ? "1 slide" : "\(slides) slides")
                        .font(.subheadline.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(current == mode ? colors.accent : colors.onSurfaceMuted)
                        .accessibilityIdentifier("slides.count.\(mode.rawValue)")
                } else if loading {
                    ProgressView()
                } else {
                    Image(systemName: "exclamationmark.triangle")
                        .accessibilityLabel(LumenSlidesStrings.tr("Could not count slides"))
                }
                if current == mode { Image(systemName: "checkmark").foregroundStyle(colors.accent) }
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s3)
            .frame(minHeight: 64)
            .inkSelected(mode == current, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(current == mode ? .isSelected : [])
        .accessibilityIdentifier("slides.split.\(mode.rawValue)")
    }
}

// MARK: Control bar over the slide

/// The bar over the slide while it fills the screen (board "Slide only" `slideBar`): back, where you are, forward,
/// then the tools, then End. Solid, never glass: it sits on the slide's own content, which must not show through.
struct LumenSlideControlBar<Tools: View>: View {
    let counter: String
    let canGoBack: Bool
    let canGoForward: Bool
    let onBack: () -> Void
    let onForward: () -> Void
    let onEnd: () -> Void
    @ViewBuilder let tools: () -> Tools

    @Environment(\.inkColors) private var colors
    @Environment(\.inkEInk) private var eink
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.horizontalSizeClass) private var sizeClass

    /// An iPhone's width: tighter, so the whole bar fits beside the screen's edges (End wrapped one letter a line).
    private var narrow: Bool { sizeClass == .compact }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: narrow ? 0 : Tokens.Spacing.s1) {
                navigation
                divider
                tools()
                divider
                end
            }
            VStack(spacing: 0) {
                HStack(spacing: 0) { navigation }
                HStack(spacing: 0) {
                    tools()
                    end
                }
            }
        }
        .padding(.horizontal, narrow ? Tokens.Spacing.s1 : Tokens.Spacing.s2)
        .padding(.vertical, Tokens.Spacing.s1)
        .background(Capsule().fill(colors.surfaceRaised))
        // An edge in every theme: the bar sits on the slide's paper, which can be the same white as the bar.
        .overlay(Capsule().strokeBorder(colors.outlineStrong, lineWidth: contrast == .increased || eink ? 2 : 1))
        .lumenCardShadow(in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("slides.bar")
    }

    @ViewBuilder private var navigation: some View {
        iconButton(Text(k: "Previous slide"), "chevron.backward", enabled: canGoBack, action: onBack)
            .accessibilityIdentifier("slides.bar.previous")
        Text(verbatim: counter)
            .font(.subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(colors.onSurface)
            .lineLimit(1)
            .fixedSize()
            .frame(minWidth: narrow ? 40 : 56)
            .accessibilityIdentifier("slides.bar.counter")
        iconButton(Text(k: "Next slide"), "chevron.forward", enabled: canGoForward, action: onForward)
            .accessibilityIdentifier("slides.bar.next")
    }

    private var end: some View {
        InkTapArea(action: onEnd) {
            Text(k: "End")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.danger)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, narrow ? Tokens.Spacing.s2 : Tokens.Spacing.s3)
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(k: "End presentation"))
        .accessibilityIdentifier("slides.bar.end")
    }

    private var divider: some View {
        Rectangle().fill(colors.outline).frame(width: 0.5, height: 24).padding(.horizontal, narrow ? 2 : Tokens.Spacing.s1)
            .accessibilityHidden(true)
    }

    private func iconButton(_ label: Text, _ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(enabled ? colors.onSurface : colors.onSurfaceDisabled)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// A tool of the bar: its symbol, on the accent container with the accent edge while it is on.
struct LumenSlideToolLabel: View {
    let systemImage: String
    var isOn = false

    @Environment(\.inkColors) private var colors

    var body: some View {
        Image(systemName: systemImage)
            .font(.body.weight(.medium))
            .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
            .background {
                if isOn {
                    Circle().fill(colors.accentContainer)
                        .overlay(Circle().strokeBorder(colors.accent, lineWidth: 1.5))
                        .padding(4)
                }
            }
            .contentShape(Rectangle())
    }
}

// MARK: Presenter view

/// The presenter view's colours (board `present`): a dark stage in every theme, as the audience's screen around the
/// slide, from the dark theme's tokens.
enum LumenPresenterLook {
    static var colors: Tokens.Color { Tokens.dark }
}

/// End in the presenter view: the danger fill as a capsule (board `End`).
struct LumenPresenterEndLabel: View {
    var body: some View {
        let colors = LumenPresenterLook.colors
        Text(k: "End")
            .font(.headline)
            .foregroundStyle(colors.onDanger)
            .padding(.horizontal, Tokens.Spacing.s5)
            .frame(minHeight: Tokens.Size.hitTarget)
            .background(Capsule().fill(colors.danger))
            .contentShape(Capsule())
    }
}

/// Next in the presenter view: the filled accent capsule (board `Next`).
struct LumenPresenterNextLabel: View {
    var body: some View {
        let colors = LumenPresenterLook.colors
        Label { Text(k: "Next") } icon: { Image(systemName: "chevron.forward") }
            .font(.headline)
            .foregroundStyle(colors.onAccentFill)
            .padding(.horizontal, Tokens.Spacing.s6)
            .frame(minHeight: 52)
            .background(Capsule().fill(colors.accentFill))
            .contentShape(Capsule())
    }
}

/// A round or capsule control of the presenter view on the dark stage (Previous, Laser, Black screen).
struct LumenPresenterChip<Label: View>: View {
    var isOn = false
    @ViewBuilder let label: () -> Label

    var body: some View {
        let colors = LumenPresenterLook.colors
        label()
            .font(.headline)
            .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s4)
            .frame(minWidth: 52, minHeight: 52)
            .background(Capsule().fill(isOn ? colors.accentContainer : colors.surfaceRaised))
            .overlay { if isOn { Capsule().strokeBorder(colors.accent, lineWidth: 1.5) } }
            .contentShape(Capsule())
    }
}

/// The speaker notes on the dark stage (board `notesCard`): a raised card with its caption.
struct LumenPresenterNotesCard: View {
    let notes: String
    @State private var size = 1
    private let styles: [Font.TextStyle] = [.body, .title3, .title2, .title, .largeTitle]

    var body: some View {
        let colors = LumenPresenterLook.colors
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: 0) {
                Text(k: "Speaker notes")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                Spacer()
                InkIconButton(Text("Smaller text"), systemImage: "textformat.size.smaller") { size -= 1 }
                    .disabled(size == 0)
                    .accessibilityIdentifier("slides.notes.smaller")
                InkIconButton(Text("Larger text"), systemImage: "textformat.size.larger") { size += 1 }
                    .disabled(size == styles.count - 1)
                    .accessibilityIdentifier("slides.notes.larger")
            }
            ScrollView {
                Text(verbatim: notes)
                    .font(.reading(styles[size]))
                    .foregroundStyle(colors.onSurface)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous).fill(colors.surfaceRaised))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("slides.presenter.notes")
    }
}

// MARK: Empty state

/// No slides in the note (board `empty`): the slides symbol on a soft tile, what happened, and back to the note.
struct LumenSlidesEmptyState: View {
    let message: String
    let onEditNote: () -> Void
    let onSplit: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: "rectangle.on.rectangle.slash")
                .font(.system(size: 34, weight: .medium))
                .foregroundStyle(colors.accent)
                .frame(width: 84, height: 84)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(colors.tintSoft))
                .accessibilityHidden(true)
                .padding(.bottom, Tokens.Spacing.s2)
            Text(verbatim: LumenSlidesStrings.tr("No slides yet"))
                .font(.title2.weight(.bold))
                .foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: message)
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            InkButton(variant: .primary, action: onEditNote) {
                Label(LumenSlidesStrings.tr("Edit the note"), systemImage: "square.and.pencil")
            }
            .padding(.top, Tokens.Spacing.s3)
            .accessibilityIdentifier("slides.empty.edit")
            InkButton(variant: .secondary, action: onSplit) {
                Text(verbatim: LumenSlidesStrings.tr("Split by headings"))
            }
            .accessibilityIdentifier("slides.empty.split")
        }
        .padding(Tokens.Spacing.s8)
        .frame(maxWidth: 460)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.sheet, style: .continuous).fill(colors.surfaceGrouped))
        .padding(Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("slides.empty")
    }
}
