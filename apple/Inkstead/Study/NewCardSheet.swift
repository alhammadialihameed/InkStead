// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The New flashcard sheet (flow 6, screens card-simple, card-simple-next and card-advanced, and their -phone
// variants; #185). Opened from + in the Study title bar and from New deck › Create. Simple: Front, Back, Deck,
// Add card, and the sheet stays for the next card with a toast to undo it. Each side is typed words or handwriting
// (F9). Advanced: the card type first, then Save card. The footer sits on the bottom safe area, so on the iPhone it
// stays above the keyboard. Swiping the sheet away keeps the card for next time (F11); Done, Cancel and Close don't.

struct NewCardSheet: View {
    @Bindable var model: NewCardModel
    let library: LibraryBackend
    /// From handwriting or Picture with covers in Advanced: the sheet closes and the card maker opens on a page.
    var onMakeOnPage: (NewCardType) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @FocusState private var frontFocused: Bool
    @FocusState private var backFocused: Bool
    @State private var toast: LibraryToast?

    private var compact: Bool { sizeClass == .compact }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    InkSegmentedControl(Text(s: "Mode"), selection: $model.mode, segments: [
                        InkSegment(NewCardMode.simple, Text(s: "Simple")),
                        InkSegment(NewCardMode.advanced, Text(s: "Advanced")),
                    ])
                    .accessibilityIdentifier("newCard.mode")
                    if model.mode == .advanced {
                        typeTiles
                    }
                    side(.front)
                    side(.back)
                    if model.mode == .simple, model.frontFace == .text {
                        Text(s: "Return moves to the back, then adds the card")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    deckRow
                    if let message = model.errorMessage {
                        Text(verbatim: message)
                            .font(.footnote)
                            .foregroundStyle(colors.danger)
                    }
                }
                .padding(Tokens.Spacing.s6)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(colors.surface)
            .safeAreaInset(edge: .bottom, spacing: 0) { footer }
            .overlay(alignment: .bottom) { toastView }
            .navigationTitle(Text(s: "New flashcard"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(Text(s: "Close"), systemImage: "xmark") { close() }
                        .labelStyle(.iconOnly)
                        .accessibilityIdentifier("newCard.close")
                }
            }
        }
        .onAppear { applyFocus(model.focus) }
        .onChange(of: model.focus) { _, field in applyFocus(field) }
        .onChange(of: frontFocused) { _, on in if on { model.focus = .front } }
        .onChange(of: backFocused) { _, on in if on { model.focus = .back } }
        .accessibilityIdentifier("newCard.sheet")
    }

    private func applyFocus(_ field: NewCardField?) {
        frontFocused = field == .front && model.frontFace == .text
        backFocused = field == .back && model.backFace == .text
    }

    // MARK: Sides

    private func side(_ field: NewCardField) -> some View {
        let front = field == .front
        return VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s3) {
                Text(s: front ? "Front" : "Back")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Tokens.Spacing.s2)
                // Text or handwriting for this side (a picture comes later).
                InkSegmentedControl(Text(s: front ? "Front side" : "Back side"), selection: Binding(
                    get: { model.face(field) },
                    set: { model.setFace($0, of: field) }
                ), segments: [
                    InkSegment(NewCardFace.text, Text(s: "Text"), systemImage: "character.cursor.ibeam"),
                    InkSegment(NewCardFace.handwriting, Text(s: "Handwriting"), systemImage: "pencil.and.scribble"),
                ])
                .fixedSize()
                .accessibilityIdentifier(front ? "newCard.frontFace" : "newCard.backFace")
            }
            switch model.face(field) {
            case .text:
                if front {
                    InkTextField(Text(s: "Front"), text: $model.front, prompt: Text(s: "Question or word"),
                                 focus: $frontFocused, labelHidden: true)
                        .submitLabel(.next)
                        .onSubmit { model.submitFront() }
                        .accessibilityIdentifier("newCard.front")
                } else {
                    InkTextField(Text(s: "Back"), text: $model.back, prompt: Text(s: "Answer"),
                                 focus: $backFocused, labelHidden: true)
                        .submitLabel(model.mode == .simple ? .done : .return)
                        .onSubmit { model.mode == .simple ? addSimple() : save() }
                        .accessibilityIdentifier("newCard.back")
                }
            case .handwriting:
                writingArea(field)
            }
        }
    }

    /// A side written with the pen or a finger: lined paper, Clear, and the strokes as the card's picture.
    private func writingArea(_ field: NewCardField) -> some View {
        let ink = model.ink(field)
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        return ScratchPad(model: ink, library: library, revision: ink.revision,
                          ink: UIColor(colors.onSurface), line: UIColor(colors.outline),
                          spokenName: field == .front ? SL.tr("Front, handwriting") : SL.tr("Back, handwriting"))
            .frame(height: compact ? 150 : 180)
            .overlay {
                if ink.isEmpty {
                    Text(s: "Write with the pen or a finger")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Tokens.Spacing.s4)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topTrailing) {
                InkButton(variant: .quiet) { ink.clear() } label: { SLabel("Clear", systemImage: "eraser") }
                    .font(.caption.weight(.medium))
                    .disabled(ink.isEmpty)
                    .padding(Tokens.Spacing.s1)
                    .accessibilityIdentifier(field == .front ? "newCard.frontClear" : "newCard.backClear")
            }
            .background(colors.surfaceRaised, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(colors.outlineStrong, lineWidth: 1))
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier(field == .front ? "newCard.frontInk" : "newCard.backInk")
    }

    private var deckRow: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(s: "Deck")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
            Spacer(minLength: Tokens.Spacing.s2)
            InkPicker(selection: Binding(get: { model.deckFile }, set: { model.selectDeck($0) })) {
                ForEach(model.decks, id: \.self) { file in
                    Text(verbatim: model.name(of: file)).tag(file)
                }
            } label: {
                Text(s: "Deck")
            }
            .accessibilityIdentifier("newCard.deck")
        }
    }

    // MARK: Advanced: card types

    private var typeTiles: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(s: "Card type")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Tokens.Spacing.s2)], spacing: Tokens.Spacing.s2) {
                ForEach(NewCardType.allCases) { type in
                    InkCardTypeTile(Text(verbatim: Self.title(type)), line: Text(verbatim: Self.detail(type)),
                                    isChosen: model.type == type) {
                        if type.isMadeOnPage {
                            model.keep()
                            dismiss()
                            onMakeOnPage(type)
                        } else {
                            model.selectType(type)
                        }
                    }
                    .accessibilityIdentifier("newCard.type.\(type.rawValue)")
                }
            }
        }
    }

    static func title(_ type: NewCardType) -> String {
        switch type {
        case .questionAnswer: SL.tr("Question and answer")
        case .bothWays: SL.tr("Both ways")
        case .typeAnswer: SL.tr("Type the answer")
        case .fillBlank: SL.tr("Fill in the blank")
        case .pictureCovers: SL.tr("Picture with covers")
        case .handwriting: SL.tr("From handwriting")
        }
    }

    /// The tile's line; the types not made anywhere yet say so in words.
    static func detail(_ type: NewCardType) -> String {
        switch type {
        case .questionAnswer: SL.tr("Front and back")
        case .bothWays: SL.tr("Also asks the back")
        case .typeAnswer: SL.tr("Checked letter by letter. Not available yet")
        case .fillBlank: SL.tr("Hide words in a sentence. Not available yet")
        case .pictureCovers: SL.tr("Cover labels on a diagram")
        case .handwriting: SL.tr("Lasso ink on a page")
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            Divider()
            if compact {
                // On the iPhone the count has its own line over two equal buttons (card-simple-phone).
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    if model.mode == .simple { count }
                    HStack(spacing: Tokens.Spacing.s2) { buttons(equal: true) }
                }
            } else {
                HStack(spacing: Tokens.Spacing.s3) {
                    if model.mode == .simple {
                        count.frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        Spacer()
                    }
                    buttons(equal: false)
                }
            }
        }
        .padding(.horizontal, compact ? Tokens.Spacing.s4 : Tokens.Spacing.s6)
        .padding(.bottom, Tokens.Spacing.s3)
        .background(colors.surface)
    }

    private var count: some View {
        Text(verbatim: countLine)
            .font(.footnote)
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityIdentifier("newCard.count")
    }

    @ViewBuilder
    private func buttons(equal: Bool) -> some View {
        let width: CGFloat? = equal ? .infinity : nil
        if model.mode == .simple {
            InkButton(variant: equal ? .secondary : .quiet) { close() } label: {
                Text(s: "Done").frame(maxWidth: width)
            }
            .accessibilityIdentifier("newCard.done")
            InkButton(variant: .primary) { addSimple() } label: {
                SLabel("Add card", systemImage: "plus").frame(maxWidth: width)
            }
            .disabled(!model.canAdd)
            .accessibilityIdentifier("newCard.add")
        } else {
            InkButton(variant: equal ? .secondary : .quiet) { close() } label: {
                Text(s: "Cancel").frame(maxWidth: width)
            }
            .accessibilityIdentifier("newCard.cancel")
            InkButton(variant: .primary) { save() } label: {
                Text(s: "Save card").frame(maxWidth: width)
            }
            .disabled(!model.canAdd)
            .accessibilityIdentifier("newCard.save")
        }
    }

    /// "3 cards added to Cell biology", "No cards in Genetics yet" or "12 cards in Genetics".
    private var countLine: String {
        let deck = model.deckName
        if model.added > 0 {
            return SL.tr("\(SL.tr("\(model.added) cards")) added to \(deck)")
        }
        if model.deckCards == 0 {
            return SL.tr("No cards in \(deck) yet")
        }
        return SL.tr("\(SL.tr("\(model.deckCards) cards")) in \(deck)")
    }

    // MARK: Actions

    private func addSimple() {
        guard model.add() != nil else { return }
        let message = SL.tr("Added to \(model.deckName)")
        withInkAnimation(Tokens.Motion.toast) {
            toast = LibraryToast(message: message, actionTitle: SL.tr("Undo")) { [model] in model.undo() }
        }
        AccessibilityNotification.Announcement(message).post()
    }

    private func save() {
        guard model.add() != nil else { return }
        close()
    }

    private func close() {
        model.letGo()
        dismiss()
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast {
            ToastBar(toast: toast) {
                self.toast = nil
            }
            .padding(.bottom, compact ? 132 : 88)
            .transition(.inkSlide(.bottom, Tokens.Motion.toast))
            .task(id: toast.id) {
                // Undo stays a few seconds, then the toast goes.
                guard (try? await Task.sleep(for: .seconds(6))) != nil else { return }
                if self.toast?.id == toast.id {
                    withInkExit(Tokens.Motion.toast) { self.toast = nil }
                    model.forgetLast()
                }
            }
        }
    }
}
