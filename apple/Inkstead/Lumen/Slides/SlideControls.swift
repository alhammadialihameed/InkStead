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
    let edit: () -> Void
    let split: () -> Void
    let export: () -> Void
    let present: (Int) -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            HStack {
                InkIconButton(Text(verbatim: LumenSlidesStrings.tr("Edit the note")), systemImage: "square.and.pencil", action: edit)
                Text(verbatim: title).font(.headline).lineLimit(2)
                Spacer()
                InkButton(variant: .secondary, action: split) { Text(verbatim: LumenSlidesStrings.tr("Split")) }
                    .accessibilityIdentifier("slides.deck.split")
                InkIconButton(Text(k: "Export as PDF"), systemImage: "square.and.arrow.up", action: export)
                    .accessibilityIdentifier("slides.deck.export")
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: sizeClass == .compact ? 145 : 224), spacing: 16)], spacing: 20) {
                    ForEach(deck.slides.indices, id: \.self) { index in
                        InkTapArea { present(index) } label: {
                            VStack(alignment: .leading) {
                                SlideWebView(html: SlidePage.document(deck.slides[index], deck: deck, colors: colors))
                                    .allowsHitTesting(false)
                                    .aspectRatio(deck.aspectRatio, contentMode: .fit)
                                    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.m))
                                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).strokeBorder(colors.outline))
                                Text(verbatim: L10n.number(index + 1)).font(.subheadline.monospacedDigit())
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityLabel(Text(verbatim: LumenSlides.slideOf(index: index, count: deck.slides.count)))
                        .accessibilityIdentifier("slides.deck.\(index)")
                    }
                }
            }
            InkButton { present(0) } label: {
                Label(LumenSlidesStrings.tr("Present"), systemImage: "play.fill")
            }
            .accessibilityIdentifier("slides.deck.present")
        }
        .padding()
        .foregroundStyle(colors.onSurface)
        .background(colors.surfaceGrouped.ignoresSafeArea())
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
