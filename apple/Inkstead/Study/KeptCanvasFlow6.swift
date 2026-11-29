// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Two of flow 6's owner-kept rows on the page itself:
// - `card-mark`: a tap on a card mark says which deck, when the card is due and how often it was reviewed, with
//   Review now, which opens a session of that one card (even before it is due). A popover from the mark on an iPad,
//   a short sheet on an iPhone (`card-mark-phone`).
// - `tape-menu` / `tape-peeled-menu`: a strip's long press menu (InkCanvasView) has Peel or Cover, the same for every
//   strip on the page, and Color and pattern…, which opens the tape's options (ToolOptions.swift) at the strip. The
//   core keeps a pattern per tool, not per strip, so the options set the tape for the next strips.

/// What opens at a spot on the page.
struct KeptCanvasPopover: Identifiable, Equatable {
    enum Kind: Equatable {
        case cardMark(PageCardMarkEntry)
        case tapeStyle
    }

    var kind: Kind
    /// Where it grows from, in the canvas's points.
    var point: CGPoint
    /// The card's schedule, once read.
    var state: CardStateEntry?
    var loaded = false

    var id: String {
        switch kind {
        case .cardMark(let mark): "card:" + mark.id
        case .tapeStyle: "tape"
        }
    }
}

extension NotebookEditorModel {
    /// Hands the page view what a card mark's tap and a strip's Color and pattern… open. Called with each page.
    func hookKeptCanvas() {
        guard let page = canvas?.pageView else { return }
        page.onCardMarkTapped = { [weak self] index, icon in self?.openCardMark(index, icon: icon) }
        page.onTapeStyle = { [weak self] _, box in self?.openTapeStyle(box) }
    }

    /// The card mark's popover, then its schedule.
    func openCardMark(_ index: Int, icon: CGRect) {
        guard pageCardMarks.indices.contains(index), let canvas, let study = library.study else { return }
        let mark = pageCardMarks[index]
        let point = canvas.viewPoint(ofPage: CGPoint(x: icon.midX, y: icon.midY))
        keptCanvasPopover = KeptCanvasPopover(kind: .cardMark(mark), point: point)
        Task { @MainActor [weak self] in
            // An ink card's first side has its block's id (core `side_id`).
            let state = await Task.detached { try? study.studyCardState(card: mark.block, nowMs: Date().studyMs) }.value
            guard let self, self.keptCanvasPopover?.kind == .cardMark(mark) else { return }
            self.keptCanvasPopover?.state = state
            self.keptCanvasPopover?.loaded = true
        }
    }

    /// Review now: a session of just that card, rated as usual, also when it is not due yet.
    func reviewCardMark(_ mark: PageCardMarkEntry) {
        keptCanvasPopover = nil
        let deck = OnlyMade.deckName(mark.deckFile)
        let request = StudySessionRequest(
            deck: "", title: deck.isEmpty ? title : deck,
            only: MadeCardInfo(deckFile: mark.deckFile, block: mark.block, line: 0), reviewAhead: true
        )
        // One presentation at a time: the session opens once the popover has gone.
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(350))
            self?.tapeSession = request
        }
    }

    /// Color and pattern…: the tape in hand and its options at the strip.
    func openTapeStyle(_ box: CGRect) {
        guard !isReadOnly, let canvas else { return }
        if tool != .pen(.tape) { selectTool(.pen(.tape)) }
        keptCanvasPopover = KeptCanvasPopover(kind: .tapeStyle, point: canvas.viewPoint(ofPage: CGPoint(x: box.midX, y: box.minY)))
    }
}

/// The words of a card mark's popover.
enum CardMarkWords {
    static func due(_ state: CardStateEntry?, nowMs: Int64 = Date().studyMs) -> String {
        guard let state else { return KeptStudyL10n.tr("Not studied yet.") }
        if state.suspended { return KeptStudyL10n.tr("Suspended.") }
        if state.phase == "new" { return KeptStudyL10n.tr("New, not studied yet.") }
        if state.dueMs <= nowMs { return KeptStudyL10n.tr("Due now.") }
        return KeptStudyL10n.format("Due %@.", SL.when(ms: state.dueMs))
    }

    /// How often it was reviewed; the core keeps no list of the last ratings for a card yet.
    static func history(_ state: CardStateEntry?) -> String? {
        guard let state, state.ratings > 0 else { return nil }
        if state.ratings == 1 { return KeptStudyL10n.tr("Reviewed once.") }
        return KeptStudyL10n.format("Reviewed %lld times.", state.ratings)
    }
}

/// Over the page: an anchor at the popover's spot, which grows it from there.
struct KeptCanvasPopoverAnchor: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.layoutDirection) private var direction
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geo in
            let point = model.keptCanvasPopover?.point ?? CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            Color.clear
                .frame(width: 24, height: 24)
                .popover(isPresented: Binding(
                    get: { model.keptCanvasPopover != nil },
                    set: { if !$0 { model.keptCanvasPopover = nil } }
                )) {
                    content
                        // A short sheet on an iPhone (`card-mark-phone`); full height at the accessibility sizes.
                        .presentationCompactAdaptation(.sheet)
                        .presentationDetents(typeSize.isAccessibilitySize ? [.large] : [.medium, .large])
                        .inkThemed()
                }
                // The point is the screen's; `position` mirrors in Arabic, so it is mirrored back.
                .position(direction == .rightToLeft ? CGPoint(x: geo.size.width - point.x, y: point.y) : point)
        }
    }

    @ViewBuilder private var content: some View {
        switch model.keptCanvasPopover?.kind {
        case .some(.cardMark(let mark)):
            CardMarkPopover(model: model, mark: mark)
        case .some(.tapeStyle):
            TapeStylePopover(model: model)
        case .none:
            EmptyView()
        }
    }
}

/// "Flashcard in Cell biology", "Due tomorrow at 9:00.", "Reviewed 3 times.", Review now.
struct CardMarkPopover: View {
    @Bindable var model: NotebookEditorModel
    let mark: PageCardMarkEntry
    @Environment(\.inkColors) private var colors

    private var deckName: String {
        let deck = OnlyMade.deckName(mark.deckFile)
        return deck.isEmpty ? model.title : deck
    }

    var body: some View {
        let popover = model.keptCanvasPopover
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s2) {
                Image(systemName: "rectangle.on.rectangle")
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
                Text(verbatim: KeptStudyL10n.format("Flashcard in %@", deckName))
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("cardMark.title")
            }
            if popover?.loaded == true {
                Text(verbatim: CardMarkWords.due(popover?.state))
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("cardMark.due")
                if let history = CardMarkWords.history(popover?.state) {
                    Text(verbatim: history)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("cardMark.history")
                }
            }
            // A suspended card is in no session.
            if popover?.state?.suspended != true {
                InkButton(KeptStudyL10n.tr("Review now"), systemImage: "play.fill") { model.reviewCardMark(mark) }
                    .fixedSize()
                    .padding(.top, Tokens.Spacing.s1)
                    .accessibilityIdentifier("cardMark.reviewNow")
            }
        }
        .padding(20)
        .frame(minWidth: 280, idealWidth: 320, maxWidth: 360, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cardMark.popover")
    }
}

/// The tape's color, pattern and width at the strip (`tape-menu`, Color and pattern…).
struct TapeStylePopover: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(keptStudy: "Color and pattern")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            Text(keptStudy: "For the next strips you draw.")
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
            TapeOptions(model: model)
        }
        .padding(20)
        .frame(minWidth: 280, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tape.stylePopover")
    }
}
