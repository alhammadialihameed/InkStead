// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import SwiftUI

// The New flashcard sheet (flow 6, screens card-simple, card-simple-next and card-advanced, and
// their -phone variants; #185). Opened from + in the Study title bar. Simple: Front, Back, Deck,
// Add card, and the sheet stays for the next card. Advanced: the card type first, then Save card.
// The footer sits on the bottom safe area, so on the iPhone it stays above the keyboard.

struct NewCardSheet: View {
    @State var model: NewCardModel
    /// After Save card in Advanced, or Done: the Study screen reloads.
    var onClose: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var toast: LibraryToast?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s6) {
                    InkSegmented(SL.tr("Mode"), options: [
                        InkOption(NewCardMode.simple, SL.tr("Simple")),
                        InkOption(NewCardMode.advanced, SL.tr("Advanced")),
                    ], selection: $model.mode)
                    .accessibilityIdentifier("newCard.mode")
                    if model.mode == .advanced {
                        typeTiles
                    }
                    sides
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
            .navigationTitle(SL.tr("New flashcard"))
            .navigationBarTitleDisplayMode(.inline)
        }
        // Swipe down closes the sheet only when nothing typed would be lost (HIG).
        .interactiveDismissDisabled(model.hasDraft)
        .accessibilityIdentifier("newCard.sheet")
    }

    // MARK: Sides

    private var sides: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
            InkTextField(
                SL.tr("Front"), placeholder: SL.tr("Question or word"), text: $model.front,
                isFocused: focus(.front), submit: .next, onSubmit: model.submitFront
            )
            .accessibilityIdentifier("newCard.front")
            InkTextField(
                SL.tr("Back"), placeholder: SL.tr("Answer"), text: $model.back,
                isFocused: focus(.back), submit: .done, onSubmit: {
                    if model.mode == .simple { addSimple() } else { save() }
                }
            )
            .accessibilityIdentifier("newCard.back")
            if model.mode == .simple {
                Text(verbatim: SL.tr("Return moves to the back, then adds the card"))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
    }

    private func focus(_ field: NewCardField) -> Binding<Bool> {
        Binding(
            get: { model.focus == field },
            set: { on in
                if on { model.focus = field } else if model.focus == field { model.focus = nil }
            }
        )
    }

    private var deckRow: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Text(verbatim: SL.tr("Deck"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
            Spacer(minLength: Tokens.Spacing.s2)
            InkPicker(
                SL.tr("Deck"),
                options: model.decks.map { InkOption($0, OnlyMade.deckName($0)) },
                selection: $model.deckFile
            )
            .accessibilityIdentifier("newCard.deck")
        }
    }

    // MARK: Advanced: card types

    private var typeTiles: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: Tokens.Spacing.s3)], spacing: Tokens.Spacing.s3) {
            ForEach(NewCardType.allCases) { type in
                tile(type)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: SL.tr("Card type")))
    }

    private func tile(_ type: NewCardType) -> some View {
        let selected = model.type == type
        return HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
            Image(systemName: Self.symbol(type))
                .font(.title3)
                .foregroundStyle(type.isBuilt ? colors.accent : colors.onSurfaceMuted)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: Self.title(type))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(type.isBuilt ? colors.onSurface : colors.onSurfaceMuted)
                Text(verbatim: Self.detail(type))
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .background(selected ? colors.accentContainer : colors.surfaceRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.m))
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.m)
                .stroke(selected ? colors.accent : colors.outlineStrong, lineWidth: selected ? 2 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m))
        .onTapGesture {
            guard type.isBuilt else { return }
            model.type = type
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(type.isBuilt ? (selected ? [.isButton, .isSelected] : .isButton) : .isStaticText)
        .accessibilityIdentifier("newCard.type.\(type.rawValue)")
    }

    static func symbol(_ type: NewCardType) -> String {
        switch type {
        case .questionAnswer: "rectangle.on.rectangle"
        case .bothWays: "arrow.left.arrow.right"
        case .fillBlank: "underline"
        case .typeAnswer: "keyboard"
        case .pictureCovers: "photo"
        case .handwriting: "scribble.variable"
        }
    }

    static func title(_ type: NewCardType) -> String {
        switch type {
        case .questionAnswer: SL.tr("Question and answer")
        case .bothWays: SL.tr("Both ways")
        case .fillBlank: SL.tr("Fill in the blank")
        case .typeAnswer: SL.tr("Type the answer")
        case .pictureCovers: SL.tr("Picture with covers")
        case .handwriting: SL.tr("From handwriting")
        }
    }

    static func detail(_ type: NewCardType) -> String {
        switch type {
        case .questionAnswer: SL.tr("Front, then back")
        case .bothWays: SL.tr("Also asks the back")
        case .fillBlank, .typeAnswer: SL.tr("Not available yet")
        case .pictureCovers: SL.tr("Tape on a page")
        case .handwriting: SL.tr("Lasso ink on a page")
        }
    }

    // MARK: Footer

    private var footer: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            Divider()
            HStack(spacing: Tokens.Spacing.s3) {
                if model.mode == .simple {
                    Text(verbatim: countLine)
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("newCard.count")
                    InkButton(SL.tr("Done"), variant: .quiet) { close() }
                        .accessibilityIdentifier("newCard.done")
                    InkButton(SL.tr("Add card"), variant: .primary) { addSimple() }
                        .disabled(!model.canAdd)
                        .accessibilityIdentifier("newCard.add")
                } else {
                    Spacer()
                    InkButton(SL.tr("Cancel"), variant: .quiet) { close() }
                        .accessibilityIdentifier("newCard.cancel")
                    InkButton(SL.tr("Save card"), variant: .primary) { save() }
                        .disabled(!model.canAdd)
                        .accessibilityIdentifier("newCard.save")
                }
            }
            .padding(.horizontal, Tokens.Spacing.s6)
            .padding(.bottom, Tokens.Spacing.s3)
        }
        .background(colors.surface)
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
        toast = LibraryToast(message: message, actionTitle: SL.tr("Undo")) { [model] in model.undo() }
        AccessibilityNotification.Announcement(message).post()
    }

    private func save() {
        guard model.add() != nil else { return }
        close()
    }

    private func close() {
        onClose()
        dismiss()
    }

    @ViewBuilder
    private var toastView: some View {
        if let toast {
            ToastBar(toast: toast) {
                self.toast = nil
            }
            .padding(.bottom, 88)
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
