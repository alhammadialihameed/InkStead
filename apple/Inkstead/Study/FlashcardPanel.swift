// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The "New flashcard" panel beside the page (flow 6 "Make" A1 and A2): the
// question from the lasso, the answer selected on the page, typed or
// written, the deck, the direction, text recognition and quick mode.

struct FlashcardPanel: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors
    @State private var decks: [String] = []
    @State private var unreadQuestion: InkSelectionInfo?
    @FocusState private var questionFocused: Bool
    /// On the iPhone the inspector is a sheet: it drops to a peek while Select on page waits for a lasso (F10).
    @State private var detent = PresentationDetent.medium
    private let written = ScratchModel()

    /// Tall enough for the title and what to lasso, low enough to lasso on the page above it.
    static let peek = PresentationDetent.height(140)

    var body: some View {
        if let draft = model.cardDraft {
            content(draft)
                // Ignored beside the page on the iPad, where the inspector is a column.
                .presentationDetents([Self.peek, .medium, .large], selection: $detent)
                .presentationBackgroundInteraction(.enabled(upThrough: Self.peek))
                .presentationDragIndicator(.visible)
                .onAppear { detent = draft.waitingForAnswer ? Self.peek : .medium }
                .onChange(of: draft.waitingForAnswer) { _, waiting in
                    withInkAnimation(Tokens.Motion.sheet) { detent = waiting ? Self.peek : .medium }
                }
        }
    }

    private func binding<T>(_ key: WritableKeyPath<CardDraft, T>) -> Binding<T> {
        Binding(
            get: { model.cardDraft?[keyPath: key] ?? CardDraft()[keyPath: key] },
            set: { model.cardDraft?[keyPath: key] = $0 }
        )
    }

    private func content(_ draft: CardDraft) -> some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s: draft.quick ? "Quick mode" : "New flashcard").font(.headline)
                    // What the lasso picks next, readable while the sheet is down to its peek (F10).
                    if draft.waitingForAnswer {
                        Text(s: "Now lasso its answer").font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                Spacer()
                InkIconButton(Text(s: "Close"), systemImage: "xmark") { model.endCards() }
            }
            .padding(Tokens.Spacing.s4)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    if draft.quick {
                        quickHint(draft)
                    }
                    section(SL.tr("Question, from your lasso")) {
                        sidePicture(draft.question, empty: SL.tr("Lasso the question on the page"))
                            .overlay(alignment: .topTrailing) {
                                // What becomes of the ink, as the prototype says it.
                                if draft.question != nil, !draft.convertQuestion {
                                    Text(s: "Ink, kept as drawn")
                                        .font(.caption2)
                                        .foregroundStyle(colors.onSurfaceMuted)
                                        .padding(.horizontal, Tokens.Spacing.s2)
                                        .padding(.top, 6)
                                }
                            }
                    }
                    InkToggle(SL.tr("Convert question to text"), isOn: binding(\.convertQuestion))
                    if draft.convertQuestion {
                        if let selection = draft.question?.selection, unreadQuestion == selection, draft.questionText.isEmpty, !questionFocused {
                            Text(s: "Handwriting can’t be read").foregroundStyle(colors.onSurfaceMuted)
                            InkButton(SL.tr("Question as text"), systemImage: "keyboard", variant: .secondary) {
                                unreadQuestion = nil
                                questionFocused = true
                            }
                            .accessibilityIdentifier("card.questionAsText")
                        }
                        InkTextField(
                            Text(s: "Question"), text: binding(\.questionText), kind: .multiline, focus: $questionFocused
                        )
                        .accessibilityIdentifier("card.questionText")
                        .task(id: draft.question?.selection) { await recognizeQuestion() }
                    }
                    section(SL.tr("Answer")) {
                        InkSegmentedControl(Text(s: "Answer"), selection: binding(\.answerMode), segments: [
                            InkSegment(CardDraft.AnswerMode.type, Text(s: "Type")), InkSegment(CardDraft.AnswerMode.write, Text(s: "Write")),
                            InkSegment(CardDraft.AnswerMode.select, Text(s: "Select on page")),
                        ])
                            .onChange(of: draft.answerMode) { _, mode in
                                // One read, then one write: reading the draft inside its own
                                // write is an overlapping access and stops the app.
                                let waiting = mode == .select && model.cardDraft?.answer == nil
                                model.cardDraft?.waitingForAnswer = waiting
                            }
                        switch draft.answerMode {
                        case .select:
                            sidePicture(draft.answer, empty: SL.tr("Lasso the answer on any page"))
                            InkToggle(SL.tr("Convert answer to text"), isOn: binding(\.convertAnswer))
                        case .type:
                            InkTextField(Text(verbatim: SL.tr("Answer")), text: binding(\.answerText), kind: .multiline)
                                .accessibilityIdentifier("card.answerText")
                        case .write:
                            ScratchPad(model: written, library: model.library, revision: written.revision, lined: false,
                                       ink: UIColor(colors.onSurface), line: UIColor(colors.outline))
                                .frame(height: 140)
                                .background(colors.page, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).stroke(colors.outlineStrong))
                        }
                    }
                    section(SL.tr("Deck")) {
                        InkMenuButton {
                            ForEach(decks, id: \.self) { file in
                                InkMenuItemButton(file) { model.cardDraft?.deckFile = file }
                            }
                        } label: {
                            HStack {
                                Image(systemName: "rectangle.on.rectangle")
                                Text(draft.deckFile.isEmpty ? SL.tr("This notebook's deck") : draft.deckFile)
                                    .lineLimit(wrappingAtLargeSizes: 1)
                                Spacer()
                                Image(systemName: "chevron.down")
                            }
                            .padding(Tokens.Spacing.s3)
                            .background(colors.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
                        }
                    }
                    HStack {
                        Text(s: "Direction")
                        Spacer()
                        InkSegmentedControl(Text(s: "Direction"), selection: binding(\.bothWays), segments: [
                            InkSegment(false, Text(s: "One way")), InkSegment(true, Text(s: "Both ways")),
                        ])
                            .frame(maxWidth: 220)
                    }
                    InkToggle(isOn: Binding(
                        get: { model.cardDraft?.quick ?? false },
                        set: { on in
                            // Changed as a copy: reading the draft inside its own write
                            // stopped the app when quick mode was turned on.
                            guard var draft = model.cardDraft else { return }
                            draft.quick = on
                            if on {
                                draft.answerMode = .select
                                draft.waitingForAnswer = draft.answer == nil
                            }
                            model.cardDraft = draft
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s: "Quick mode")
                            Text(s: "Next lasso is a question, then its answer").font(.caption).foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                }
                .padding(Tokens.Spacing.s4)
            }
            Divider()
            HStack(spacing: Tokens.Spacing.s3) {
                InkButton(variant: .secondary) { model.endCards() } label: {
                    Text(s: draft.quick ? "Done" : "Cancel").frame(maxWidth: .infinity, minHeight: 40)
                }
                InkButton(variant: .primary) {
                    let strokes = written.strokes
                    Task { await model.saveFlashcard(written: strokes) }
                } label: {
                    Label(draft.bothWays ? SL.tr("Save 2 cards") : SL.tr("Save card"), systemImage: "checkmark")
                        .frame(maxWidth: .infinity, minHeight: 40)
                }
                .disabled(!draft.ready || draft.saving
                          || (draft.convertQuestion && draft.questionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                          || (draft.answerMode == .write && written.isEmpty))
                .accessibilityIdentifier("card.save")
            }
            .padding(Tokens.Spacing.s4)
        }
        .background(colors.surface)
        .task { loadDecks() }
        .onChange(of: model.canvasSelection) { _, selection in
            if !selection.strokes.isEmpty, model.cardDraft?.waitingForAnswer == true || model.cardDraft?.question == nil {
                model.lassoForCard()
            }
        }
    }

    private func quickHint(_ draft: CardDraft) -> some View {
        HStack {
            Image(systemName: "bolt")
            Text(draft.question == nil ? SL.tr("Lasso a question") : SL.tr("Now lasso its answer"))
            Spacer()
            Text(SL.tr("\(model.quickCards) made")).foregroundStyle(colors.onSurfaceMuted)
        }
        .font(.subheadline)
        .padding(Tokens.Spacing.s3)
        .background(colors.accentContainer, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(colors.onSurfaceMuted)
            content()
        }
    }

    @ViewBuilder
    private func sidePicture(_ side: LassoSide?, empty: String) -> some View {
        Group {
            if let image = side?.image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 120)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
            } else {
                Label(empty, systemImage: "lasso")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(maxWidth: .infinity, minHeight: 80)
            }
        }
        .padding(Tokens.Spacing.s2)
        .background(colors.page, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m).stroke(colors.outlineStrong, style: StrokeStyle(lineWidth: 1, dash: side == nil ? [4, 3] : [])))
    }

    private func recognizeQuestion() async {
        unreadQuestion = nil
        guard let question = model.cardDraft?.question, model.cardDraft?.questionText.isEmpty == true else { return }
        let text: String
        if let image = question.image {
            text = await NotebookEditorModel.readText(image)
        } else {
            text = ""
        }
        guard !Task.isCancelled, var draft = model.cardDraft,
              draft.question?.selection == question.selection else { return }
        if draft.acceptQuestionRecognition(text) {
            unreadQuestion = question.selection
        } else {
            model.cardDraft = draft
        }
    }

    /// Deck files in `Flashcards/`, the notebook's own first.
    private func loadDecks() {
        var files: [String] = []
        if let own = model.cardDraft?.deckFile, !own.isEmpty { files.append(own) }
        let entries = (try? model.library.listFolder("Flashcards", sort: SortSpec())) ?? []
        for entry in entries where entry.path.hasSuffix(".md") && !files.contains(entry.path) {
            files.append(entry.path)
        }
        decks = files
    }
}

extension CardDraft {
    /// Returns true when the panel should offer manual entry.
    mutating func acceptQuestionRecognition(_ text: String) -> Bool {
        guard convertQuestion, questionText.isEmpty else { return false }
        let recognized = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !recognized.isEmpty else { return true }
        questionText = recognized
        return false
    }
}

/// The occlusion editor (flow 6 "Tape" A1): drag rectangles over the
/// picture; each becomes a card. Labels make them searchable.
struct OcclusionEditor: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss
    @State private var dragStart: CGPoint?
    @State private var dragRect: CGRect?

    var body: some View {
        NavigationStack {
            if let draft = model.occlusionDraft {
                VStack(spacing: Tokens.Spacing.s4) {
                    Text(s: "Drag over the parts to hide. Each shape is a card.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                    canvas(draft)
                    InkSegmentedControl(Text(verbatim: ""), selection: Binding(get: { draft.hideAll }, set: { model.occlusionDraft?.hideAll = $0 }), segments: [
                        InkSegment(true, Text(s: "Hide all, guess one")), InkSegment(false, Text(s: "Hide one, guess one")),
                    ])
                    List {
                        ForEach(draft.shapes) { shape in
                            HStack {
                                Text("\(shape.id)").font(.headline.monospacedDigit()).frame(width: 28)
                                InkTextField(Text(verbatim: SL.tr("Label (the answer)")), text: Binding(
                                    get: { shape.label ?? "" },
                                    set: { text in
                                        guard let i = model.occlusionDraft?.shapes.firstIndex(where: { $0.id == shape.id }) else { return }
                                        model.occlusionDraft?.shapes[i].label = text.isEmpty ? nil : text
                                    }
                                ))
                            }
                        }
                        .onDelete { model.occlusionDraft?.shapes.remove(atOffsets: $0) }
                    }
                    .listStyle(.plain)
                    .frame(minHeight: 120)
                }
                .padding(Tokens.Spacing.s4)
                .navigationTitle(SL.tr("Occlusion card"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        InkBarButton(SL.tr("Cancel")) { model.occlusionDraft = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        InkBarButton(SL.tr("Save \(draft.shapes.count) cards")) {
                            Task { await model.saveOcclusion() }
                        }
                        .disabled(draft.shapes.isEmpty)
                        .accessibilityIdentifier("occlusion.save")
                    }
                }
            }
        }
    }

    private func canvas(_ draft: OcclusionDraft) -> some View {
        GeometryReader { geo in
            let size = fitted(draft.side.image?.size ?? CGSize(width: 4, height: 3), in: geo.size)
            let origin = CGPoint(x: (geo.size.width - size.width) / 2, y: (geo.size.height - size.height) / 2)
            ZStack(alignment: .topLeading) {
                if let image = draft.side.image {
                    Image(uiImage: image).resizable().frame(width: size.width, height: size.height)
                }
                ForEach(draft.shapes) { shape in
                    OcclusionMaskShape(mask: shape)
                        .fill(Color.gray.opacity(0.75)) // ink-content: the mask over the hidden part of the picture
                        .overlay(OcclusionMaskShape(mask: shape).stroke(colors.accent, lineWidth: 1.5))
                        .frame(width: size.width, height: size.height)
                    Text("\(shape.id)")
                        .font(.caption.bold())
                        .foregroundStyle(.white)
                        .position(x: shape.rect.midX * size.width, y: shape.rect.midY * size.height)
                }
                if let r = dragRect {
                    Rectangle().stroke(colors.accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: r.width, height: r.height)
                        .offset(x: r.minX, y: r.minY)
                }
            }
            .frame(width: size.width, height: size.height)
            .offset(x: origin.x, y: origin.y)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            // The whole area takes the drag, so a thin picture is easy to
            // cover; the shape is clipped to the picture.
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        let a = CGPoint(x: value.startLocation.x - origin.x, y: value.startLocation.y - origin.y)
                        let b = CGPoint(x: value.location.x - origin.x, y: value.location.y - origin.y)
                        dragRect = CGRect(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
                            .intersection(CGRect(origin: .zero, size: size))
                    }
                    .onEnded { _ in
                        defer { dragRect = nil }
                        guard let r = dragRect, !r.isNull, r.width > 2, r.height > 2, size.width > 0, size.height > 0 else { return }
                        let rel = CGRect(x: r.minX / size.width, y: r.minY / size.height, width: r.width / size.width, height: r.height / size.height)
                        let next = (model.occlusionDraft?.shapes.map(\.id).max() ?? 0) + 1
                        model.occlusionDraft?.shapes.append(OcclusionShape(id: next, shape: "rect", rect: rel, d: "", label: nil))
                    }
            )
            .background(colors.page)
        }
        .frame(minHeight: 320)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("occlusion.canvas")
    }

    private func fitted(_ image: CGSize, in box: CGSize) -> CGSize {
        guard image.width > 0, image.height > 0 else { return box }
        let scale = min(box.width / image.width, box.height / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }
}

/// The card beside a page with tape (flow 6 "Tape" A2): how many strips
/// the page has, peeling them to check yourself, and turning them into
/// occlusion cards.
struct TapeCard: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: "bandage")
                .font(.title3)
                .foregroundStyle(colors.warning)
                .frame(width: 40, height: 40)
                .background(colors.warningContainer, in: RoundedRectangle(cornerRadius: 10))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                if let made = model.tapeCardsMade {
                    Text(SL.tr("\(made) cards in \(model.title)"))
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                    Text(s: "Each strip is its own card. The tape stays on the page, and the cards follow it if you move it.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    // Tape A3: a session of just these cards.
                    if model.tapeMade != nil {
                        InkButton(AO.tr("Study them now"), systemImage: "play.fill") { model.studyTapeCards() }
                        .fixedSize()
                        .padding(.top, Tokens.Spacing.s1)
                        .accessibilityIdentifier("tape.studyNow")
                    }
                } else {
                    Text(SL.tr("\(model.tapeStrips) tape strips on this page"))
                        .font(.headline)
                        .foregroundStyle(colors.onSurface)
                    Text(s: "Tap a strip to peel it and check yourself. Or turn the tape into cards, and Inkstead asks you on schedule.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Tokens.Spacing.s2) { buttons }
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) { buttons }
                    }
                    .padding(.top, Tokens.Spacing.s1)
                }
            }
            Spacer(minLength: 0)
            InkTapArea { model.toggleTapeCard() } label: {
                Image(systemName: "xmark").font(.footnote.weight(.semibold)).foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: 28, height: 28)
            }
            .accessibilityLabel(Text(s: "Close"))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(colors.outline))
        .shadow(color: .black.opacity(0.06), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tape.card")
    }

    @ViewBuilder private var buttons: some View {
        InkButton(SL.tr("Make \(model.tapeStrips) occlusion cards"), systemImage: "rectangle.on.rectangle") { model.occlusionFromTape() }
        .fixedSize()
        .accessibilityIdentifier("tape.make")
        InkButton(variant: .secondary) {
            if model.peeledTape >= model.tapeStrips {
                model.coverAllTape()
            } else {
                model.peelAllTape()
            }
        } label: {
            Text(s: model.peeledTape >= model.tapeStrips ? "Cover all" : "Peel all")
        }
        .fixedSize()
        .accessibilityIdentifier("tape.peelAll")
        InkMenuButton {
            InkMenuItemButton(Text(s: "Peel all"), systemImage: "eye") {
                model.canvas?.pageView.setAllTape(open: true)
            }
            .disabled(model.peeledTape >= model.tapeStrips)
            InkMenuItemButton(Text(s: "Cover all"), systemImage: "eye.slash", action: model.coverAllTape)
                .disabled(model.peeledTape == 0)
                .accessibilityIdentifier("tape.coverAll")
            TapeStyleMenu(model: model)
        } label: {
            Image(systemName: "ellipsis.circle")
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
        }
        .accessibilityLabel(Text(s: "Tape options"))
        .accessibilityIdentifier("tape.menu")
    }
}

extension NotebookEditorModel {
    func coverAllTape() {
        canvas?.pageView.setAllTape(open: false)
    }
}
