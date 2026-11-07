// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Flow 6, Make A2 and Tape A3: quick mode as a pill over the page with the
// cards it made here ("Made here"), and the session of just the cards the
// tape made ("Study them now").

/// A card quick mode saved, drawn in the "Made here" strip: its question
/// over its answer, as the lassos cut them from the page.
struct MadeHereCard: Identifiable, Equatable {
    let id = UUID()
    let question: UIImage?
    let answer: UIImage?

    static func == (a: MadeHereCard, b: MadeHereCard) -> Bool { a.id == b.id }
}

/// What the quick mode pill says and keeps.
enum QuickSteps {
    enum Step { case question, answer }

    static func step(_ draft: CardDraft?) -> Step {
        draft?.question == nil ? .question : .answer
    }

    /// The newest card first, as the strip shows them, keeping at most `keep`.
    static func add<T>(_ list: [T], _ card: T, keep: Int = 30) -> [T] {
        Array(([card] + list).prefix(keep))
    }

    /// "Lasso a question, then its answer" or "Now lasso its answer".
    static func line(_ draft: CardDraft?) -> String {
        step(draft) == .question ? AO.tr("Lasso a question, then its answer") : SL.tr("Now lasso its answer")
    }
}

/// A session of only the cards one call made, rated as usual (flow 6,
/// Tape A3 "Study them now"). The study queue is the core's; the session
/// takes the cards of the made block from it, with the day's limit of new
/// cards lifted so new cards are in it.
enum OnlyMade {
    /// As many new cards as the session may need past the day's limit.
    static let extraNew = 500

    /// The cards of `cards` that belong to `made`'s block (and its file,
    /// when both say one).
    static func filter(_ cards: [FlashcardEntry], _ made: MadeCardInfo) -> [FlashcardEntry] {
        cards.filter { $0.block == made.block && (made.deckFile.isEmpty || $0.path.isEmpty || $0.path == made.deckFile) }
    }

    /// The deck's name from its file: `Flashcards/The heart.md` is "The heart".
    static func deckName(_ file: String) -> String {
        let last = LibraryPath.lastComponent(file)
        return last.hasSuffix(".md") ? String(last.dropLast(3)) : last
    }
}

/// Quick mode over the page (flow 6, Make A2): the cards made here in a
/// strip, then the pill with what to lasso next, the count and Done. The
/// side panel stays closed in quick mode; each question and answer lasso
/// make a card at once.
struct QuickModeBar: View {
    @Bindable var model: NotebookEditorModel
    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: Tokens.Spacing.s3) {
            if !model.madeHere.isEmpty {
                strip
            }
            pill
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .onChange(of: model.canvasSelection) { _, selection in
            // Once the answer is in, the card is being saved; later changes of
            // the same selection make no second card.
            guard !selection.strokes.isEmpty, let draft = model.cardDraft, draft.quick, !draft.saving, draft.answer == nil else { return }
            // With the answer in, lassoForCard saves the card.
            model.lassoForCard()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quick.bar")
    }

    private var pill: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        return layout {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "lasso")
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
                Text(s: "Quick mode")
                    .font(.headline)
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(1)
            }
            Text(verbatim: QuickSteps.line(model.cardDraft))
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("quick.line")
            Text(verbatim: AO.tr("\(model.quickCards) cards"))
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(colors.onAccentContainer)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(colors.accentContainer, in: Capsule())
                .accessibilityIdentifier("quick.count")
            Button { model.endCards() } label: {
                Text(s: "Done")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onAccent)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 40)
                    .background(colors.accent, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .frame(minHeight: Tokens.Size.hitTarget)
            .accessibilityIdentifier("quick.done")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 6)
        .background(colors.surfaceRaised, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(colors.outline))
        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quick.pill")
    }

    private var strip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: Tokens.Spacing.s3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: AO.tr("Made here"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: AO.tr("\(model.title), handwritten"))
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(width: 150, alignment: .leading)
                ForEach(model.madeHere) { card in
                    VStack(spacing: 0) {
                        side(card.question, height: 44)
                        Rectangle()
                            .stroke(colors.outline, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .frame(height: 1)
                            .padding(.vertical, 8)
                        side(card.answer, height: 30)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(width: 196)
                    .background(colors.page, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(colors.outline))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: AO.tr("Question and answer, handwritten")))
                }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s2)
        }
        .background(colors.surfaceRaised.opacity(0.94), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(colors.outline))
        .frame(maxWidth: 900)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("quick.madeHere")
    }

    @ViewBuilder
    private func side(_ image: UIImage?, height: CGFloat) -> some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .frame(height: height)
        } else {
            Color.clear.frame(height: height)
        }
    }
}
