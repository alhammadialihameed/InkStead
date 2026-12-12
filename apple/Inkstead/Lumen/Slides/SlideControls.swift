// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum SlideViewChoice {
    case automatic, presenter, slide

    func showsNotes(connected: Bool, captured: Bool) -> Bool {
        !captured && (self == .presenter || (self == .automatic && connected))
    }
}

struct SlideTimer {
    private var accumulated: TimeInterval = 0
    private var start: Date?

    init(now: Date = .now) { start = now }

    var paused: Bool { start == nil }

    func elapsed(at now: Date) -> TimeInterval {
        accumulated + (start.map { max(0, now.timeIntervalSince($0)) } ?? 0)
    }

    mutating func toggle(at now: Date) {
        accumulated = elapsed(at: now)
        start = paused ? now : nil
    }

    mutating func reset(at now: Date) {
        accumulated = 0
        if !paused { start = now }
    }
}

struct SlideTimerControls: View {
    @Binding var timer: SlideTimer

    var body: some View {
        HStack(spacing: 0) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(verbatim: Duration.seconds(timer.elapsed(at: context.date).rounded(.down))
                    .formatted(.time(pattern: .minuteSecond)))
                    .font(.headline.monospacedDigit())
            }
            InkIconButton(Text(verbatim: timer.paused ? LumenSlidesStrings.tr("Resume timer") : LumenSlidesStrings.tr("Pause timer")),
                          systemImage: timer.paused ? "play.fill" : "pause.fill") { timer.toggle(at: .now) }
                .accessibilityIdentifier("slides.timer.pause")
            InkIconButton(Text(verbatim: LumenSlidesStrings.tr("Reset timer")), systemImage: "arrow.counterclockwise") {
                timer.reset(at: .now)
            }
            .accessibilityIdentifier("slides.timer.reset")
        }
    }
}

struct LumenDeckGrid: View {
    let title: String
    let deck: SlideDeckInfo
    let colors: Tokens.Color
    let mode: SlideSplitMode
    @Binding var selected: Int?
    let edit: () -> Void
    let split: () -> Void
    let export: () -> Void
    let present: (Int) -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage("lumen.slides.explanationDismissed") private var dismissed = false

    private var phone: Bool { sizeClass == .compact }
    private var compact: Bool { phone || typeSize.isAccessibilitySize }
    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: phone ? 8 : 10, style: .continuous) }
    private var splitName: String { LumenSlides.name(mode, short: true) }

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.horizontal, 16)
                .padding(.vertical, phone ? 8 : 12)
            ScrollView {
                VStack(spacing: phone ? 18 : 26) {
                    if !dismissed { explanation }
                    let gap: CGFloat = phone ? 12 : 22
                    let minimum: CGFloat = typeSize.isAccessibilitySize ? 290 : (phone ? 145 : 224)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: gap)],
                              alignment: .center, spacing: phone ? 20 : 28) {
                        ForEach(deck.slides.indices, id: \.self) { index in
                            thumbnail(at: index)
                        }
                    }
                    .frame(maxWidth: phone ? 370 : 1082)
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, compact ? 100 : 32)
            }
            .overlay(alignment: .bottom) {
                if compact { presentButton.padding(.bottom, 16) }
            }
        }
        .foregroundStyle(colors.onSurface)
        .background(colors.surface.ignoresSafeArea())
        .onChange(of: deck.slides.count) {
            if let selected, !deck.slides.indices.contains(selected) { self.selected = nil }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                InkIconButton(Text(verbatim: LumenSlidesStrings.tr("Edit the note")), systemImage: "chevron.backward", action: edit)
                if !compact { heading.padding(.trailing, 16) }
            }
            .modifier(LumenWritingSurface(shape: Capsule()))
            if compact { heading.frame(maxWidth: .infinity) } else { Spacer(minLength: 4) }
            if compact {
                InkMenuButton {
                    InkMenuItemButton(action: split) {
                        Label(LumenSlidesStrings.tr("Split into slides"), systemImage: "rectangle.split.2x1")
                    }
                    .accessibilityIdentifier("slides.deck.split")
                    InkMenuItemButton(action: export) {
                        Label { Text(k: "Export as PDF") } icon: { Image(systemName: "square.and.arrow.up") }
                    }
                    .accessibilityIdentifier("slides.deck.export")
                } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(LumenSlidesStrings.tr("More"))
                .accessibilityIdentifier("slides.deck.more")
                .modifier(LumenWritingSurface(shape: Circle()))
            } else {
                HStack(spacing: 0) {
                    InkTapArea(action: split) {
                        Label(LumenSlidesStrings.tr("Split") + " · " + splitName, systemImage: "rectangle.split.2x1")
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .foregroundStyle(colors.accent)
                            .padding(.horizontal, 12)
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(LumenSlidesStrings.tr("Split into slides"))
                    .accessibilityValue(splitName)
                    .accessibilityIdentifier("slides.deck.split")
                    InkIconButton(Text(k: "Export as PDF"), systemImage: "square.and.arrow.up", action: export)
                        .accessibilityIdentifier("slides.deck.export")
                }
                .modifier(LumenWritingSurface(shape: Capsule()))
            }
            if !compact { presentButton }
        }
    }

    private var heading: some View {
        VStack(alignment: compact ? .center : .leading, spacing: 1) {
            Text(verbatim: title).font(.subheadline.weight(.semibold)).lineLimit(1)
            HStack(spacing: 4) {
                Text(k: deck.slides.count == 1 ? "1 slide" : "\(deck.slides.count) slides")
                Text(verbatim: "· " + splitName)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(colors.onSurfaceMuted)
            .lineLimit(1)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("slides.deck.title")
        .accessibilityShowsLargeContentViewer { Text(verbatim: title + " · " + splitName) }
    }

    private var presentButton: some View {
        InkButton(variant: .primary, action: { present(selected ?? 0) }) {
            Label(LumenSlidesStrings.tr("Present"), systemImage: "play.fill")
                .padding(.horizontal, phone ? 16 : 4)
        }
        .accessibilityValue(LumenSlides.slideOf(index: selected ?? 0, count: deck.slides.count))
        .accessibilityIdentifier("slides.deck.present")
    }

    private var explanation: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                                                 : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Image(systemName: "info.circle").accessibilityHidden(true)
            Text(verbatim: LumenSlidesStrings.tr("Slides come from the note. Edit the note to change them; nothing here changes the note."))
                .font(.footnote.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            InkTapArea(action: edit) {
                Text(verbatim: LumenSlidesStrings.tr("Edit the note"))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(minWidth: 44, minHeight: 44)
            }
            InkIconButton(Text(verbatim: LumenSlidesStrings.tr("Dismiss explanation")), systemImage: "xmark") {
                dismissed = true
            }
            .accessibilityIdentifier("slides.deck.dismiss")
        }
        .foregroundStyle(colors.onSurfaceMuted)
        .padding(.leading, phone ? 12 : 16)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(colors.outlineStrong, lineWidth: 0.5))
        .frame(maxWidth: phone ? 370 : 760)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("slides.deck.explanation")
    }

    private func thumbnail(at index: Int) -> some View {
        let slide = deck.slides[index]
        let caption = LumenSlides.caption(slide)
        let active = selected == index
        return InkTapArea {
            present(index)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                SlideWebView(html: SlidePage.document(slide, deck: deck, colors: colors,
                                                       scrolling: mode == .singleScrolling, lumenPaper: true))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .aspectRatio(deck.aspectRatio, contentMode: .fit)
                    .clipShape(shape)
                    .overlay(shape.strokeBorder(active ? colors.accent : colors.outlineStrong, lineWidth: active ? 3 : 0.5))
                    .lumenCardShadow(in: shape)
                HStack(spacing: 8) {
                    Text(verbatim: L10n.number(index + 1))
                        .font(.footnote.weight(.semibold).monospacedDigit())
                        .foregroundStyle(colors.onSurface)
                    Text(verbatim: caption)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(verbatim: LumenSlides.slideOf(index: index, count: deck.slides.count) + " " + caption))
        .accessibilityHint(LumenSlidesStrings.tr("Present from here"))
        .accessibilityAddTraits(active ? .isSelected : [])
        .contextMenu {
            InkMenuItemButton(action: { selected = index }) {
                Label(LumenSlidesStrings.tr("Set as first slide"), systemImage: "play.fill")
            }
            .accessibilityIdentifier("slides.deck.first")
        }
        .accessibilityIdentifier("slides.deck.\(index)")
    }
}

enum SlidePen: CaseIterable {
    case red, blue, highlighter

    var color: Color {
        switch self {
        case .red: Tokens.Ink.inkRed
        case .blue: Tokens.Ink.inkBlue
        case .highlighter: .yellow // ink-content: the yellow highlighter in the pen palette
        }
    }

    var name: String {
        switch self {
        case .red: LumenSlidesStrings.tr("Red")
        case .blue: LumenSlidesStrings.tr("Blue")
        case .highlighter: LumenSlidesStrings.tr("Highlighter")
        }
    }
}

struct SlidePalette: View {
    @Binding var pen: SlidePen
    let hasInk: Bool
    let undo: () -> Void
    let clear: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            ForEach(SlidePen.allCases, id: \.self) { choice in
                InkTapArea { pen = choice } label: {
                    Circle().fill(choice.color).frame(width: 24, height: 24)
                        .padding(4)
                        .overlay { if pen == choice { Circle().strokeBorder(colors.onSurface, lineWidth: 2) } }
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(Text(verbatim: choice.name))
                .accessibilityAddTraits(pen == choice ? .isSelected : [])
            }
            InkIconButton(Text(verbatim: LumenSlidesStrings.tr("Undo")), systemImage: "arrow.uturn.backward", action: undo)
                .disabled(!hasInk)
            InkIconButton(Text(verbatim: LumenSlidesStrings.tr("Clear slide")), systemImage: "trash", action: clear)
                .disabled(!hasInk)
        }
        .padding(.horizontal, Tokens.Spacing.s2)
        .background(Capsule().fill(colors.surfaceRaised))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("slides.palette")
    }
}

struct SlidePDFOptions {
    enum Layout: String, CaseIterable {
        case slides, notes, handout

        var title: String {
            switch self {
            case .slides: LumenSlidesStrings.tr("Slides")
            case .notes: LumenSlidesStrings.tr("With notes")
            case .handout: LumenSlidesStrings.tr("Handout")
            }
        }
    }

    var layout = Layout.slides
    var marks = true
    var numbers = true
}

struct SlidePDFPanel: View {
    let hasMarks: Bool
    let captured: Bool
    let export: (SlidePDFOptions) -> Void
    @State private var options = SlidePDFOptions()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(spacing: Tokens.Spacing.s4) {
                Text(k: "Export as PDF").font(.title2.bold())
                ForEach(SlidePDFOptions.Layout.allCases, id: \.self) { layout in
                    InkTapArea { options.layout = layout } label: {
                        HStack {
                            Text(verbatim: layout.title)
                            Spacer()
                            Image(systemName: options.layout == layout ? "checkmark.circle.fill" : "circle")
                        }
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                    }
                    .disabled(captured && layout == .notes)
                    .accessibilityAddTraits(options.layout == layout ? .isSelected : [])
                    .accessibilityIdentifier("slides.pdf.\(layout.rawValue)")
                }
                InkToggle(LumenSlidesStrings.tr("Include pen marks"), isOn: $options.marks).disabled(!hasMarks)
                InkToggle(LumenSlidesStrings.tr("Slide numbers"), isOn: $options.numbers)
                InkButton { export(options) } label: { Text(verbatim: LumenSlidesStrings.tr("Export PDF")) }
                    .disabled(captured && options.layout == .notes)
                InkButton(variant: .secondary, action: { dismiss() }) { Text(k: "Cancel") }
                    .accessibilityIdentifier("slides.pdf.cancel")
            }
            .padding(Tokens.Spacing.s6)
        }
        .presentationDetents([.medium, .large])
    }
}
