// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// LRN-16 (design f6-m12 "Make cards: pick a note", "Cards from this note", "Cards kept"): cards from a whole note,
// always as a draft first. The core writes the prompt, checks each answer against the note and marks cards already in
// the deck; nothing joins a deck before the person keeps it, and drafts are not stored. A notebook's handwriting that
// isn't read yet is read first (RecognizeFirst). Made by the engine chosen for cards; an external engine only after
// the consent sheet.

/// The words of the draft list. Pure, for the tests.
enum CardDraftText {
    /// "6 cards · 5 kept".
    static func count(_ drafts: [AICardDraft]) -> String {
        SL.tr("\(drafts.count) cards · \(drafts.filter(\.keep).count) kept")
    }

    /// "Keep 5 in Physics".
    static func keepButton(_ drafts: [AICardDraft], deck: String) -> String {
        SL.tr("Keep \(drafts.filter(\.keep).count) in \(deck)")
    }

    /// "5 cards added to Physics. First review today."
    static func kept(_ added: Int, deck: String) -> String {
        SL.tr("\(added) cards added to \(deck). First review today.")
    }

    /// A cloze card's question as the list shows it: the gap as "…" ("T = 2π √(L / …)").
    static func question(_ draft: AICardDraft) -> String {
        guard draft.cloze else { return draft.question }
        var text = draft.question
        while let open = text.range(of: "{{"), let close = text[open.upperBound...].range(of: "}}") {
            text.replaceSubrange(open.lowerBound..<close.upperBound, with: "…")
        }
        return text
    }

    /// The line under a card: its answer, "Cloze", "Already in Physics" and where it came from.
    static func detail(_ draft: AICardDraft, deck: String) -> String {
        var parts = [draft.answer]
        if draft.cloze { parts.append(SL.tr("Cloze")) }
        if draft.alreadyInDeck { parts.append(SL.tr("Already in \(deck)")) }
        if !draft.sourceLabel.isEmpty { parts.append(draft.sourceLabel) }
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// "About 8 per 1,000 words · questions and cloze".
    static func amount(_ settings: AICardsSettings) -> String {
        let kinds: String
        switch settings.types {
        case "questions": kinds = SL.tr("questions")
        case "cloze": kinds = SL.tr("cloze")
        default: kinds = SL.tr("questions and cloze")
        }
        return SL.tr("About \(Int(settings.perThousandWords)) per 1,000 words · \(kinds)")
    }

    /// The notes cards can be made from: notebooks, Markdown notes and PDFs.
    static func canMakeCards(_ entry: LibraryEntry) -> Bool {
        switch entry.kind {
        case .notebook, .note: true
        case .file: entry.path.lowercased().hasSuffix(".pdf")
        case .folder: false
        }
    }
}

/// Making the drafts, and keeping the ticked ones.
@MainActor
@Observable
final class CardsFromNoteModel: Identifiable {
    enum Step: Equatable {
        case pick
        case reading(done: Int, total: Int)
        case making
        case drafts
        case kept(Int)
    }

    let service: AIService
    let library: LibraryBackend
    /// The decks to keep cards in: their files and names.
    let decks: [(file: String, name: String)]
    var step: Step = .pick
    var query = ""
    var note: LibraryEntry?
    var deckFile: String
    var drafts: [AICardDraft] = []
    var dropped: UInt32 = 0
    var failure: String?
    var consentPlan: AIPlanBackend?
    /// Ticked cards from an encrypted note or locked notebook into a deck that isn't: "Keep in this deck anyway".
    var asksPrivate = false
    @ObservationIgnored private var pendingPlan: AIPlanBackend?
    @ObservationIgnored private var cancel: AICancelToken?
    /// Every note, newest first, read once: what the empty search shows after the recents.
    @ObservationIgnored private var everyNote: [LibraryEntry]?

    init(service: AIService, library: LibraryBackend, decks: [(file: String, name: String)]) {
        self.service = service
        self.library = library
        self.decks = decks
        deckFile = decks.first?.file ?? ""
    }

    var deckName: String { decks.first { $0.file == deckFile }?.name ?? OnlyMade.deckName(deckFile) }
    var keptCount: Int { drafts.filter(\.keep).count }

    /// The notes for the search: what was opened lately first, then everything that matches. With no search, the
    /// recents are followed by the other notes, newest first: in a library where nothing was opened yet the recents
    /// are empty (M12d: "no notes to pick").
    var notes: [LibraryEntry] {
        let found = ((try? library.quickSwitch(query, limit: Self.limit)) ?? []).filter(CardDraftText.canMakeCards)
        guard query.trimmingCharacters(in: .whitespaces).isEmpty, found.count < Self.limit else { return found }
        if everyNote == nil { everyNote = AllNotes.newestFirst(library).filter(CardDraftText.canMakeCards) }
        return AllNotes.recentsFirst(found, then: everyNote ?? [], limit: Self.limit)
    }

    static let limit = 60

    /// "Make cards": reads unread handwriting first, then asks the engine.
    func make() async {
        guard let note else { return }
        failure = nil
        if note.kind == .notebook, let id = note.notebookID {
            step = .reading(done: 0, total: 0)
            _ = await RecognizeFirst.run(notebookID: id, in: library) { done, total in
                self.step = .reading(done: done, total: total)
            }
        }
        step = .making
        let service = service, path = note.path, key = AIWork.key(service, .quiz)
        do {
            let plan = try await AIWork.run { try service.prepareCards(path: path, key: key) }
            if plan.needsConsent {
                pendingPlan = plan
                consentPlan = plan
            } else {
                await send(plan)
            }
        } catch {
            fail(AIWork.message(error))
        }
    }

    func approve() async {
        consentPlan = nil
        guard let plan = pendingPlan else { return }
        pendingPlan = nil
        await send(plan)
    }

    func decline() {
        consentPlan = nil
        pendingPlan = nil
        step = .pick
    }

    private func send(_ plan: AIPlanBackend) async {
        let token = service.newCancel()
        cancel = token
        let service = service, deck = deckFile.isEmpty ? nil : deckFile
        do {
            let made = try await AIWork.run { () -> AICardDrafts in
                _ = try service.run(plan, decision: .send, cancel: token, onText: { _ in }, onPhase: { _, _ in })
                return try service.cardDrafts(plan, deckFile: deck)
            }
            drafts = made.cards
            dropped = made.dropped
            step = .drafts
        } catch {
            fail(AIWork.message(error))
        }
    }

    private func fail(_ message: String) {
        failure = message
        step = .pick
    }

    func stop() {
        cancel?.cancel()
        step = .pick
    }

    func keepAll() {
        for i in drafts.indices { drafts[i].keep = true }
    }

    func delete(at offsets: IndexSet) {
        drafts.remove(atOffsets: offsets)
    }

    /// "Keep N in Physics": writes the ticked cards into the deck file.
    func keep(anyway: Bool = false) {
        let ticked = drafts.filter(\.keep)
        guard !ticked.isEmpty, !deckFile.isEmpty else { return }
        if !anyway, service.cardsLeaveEncryption(deckFile: deckFile, cards: ticked) {
            asksPrivate = true
            return
        }
        do {
            let added = anyway
                ? try service.keepCardsFromPrivate(deckFile: deckFile, deckName: deckName, cards: ticked)
                : try service.keepCards(deckFile: deckFile, deckName: deckName, cards: ticked)
            step = .kept(Int(added))
        } catch {
            failure = AIWork.message(error)
        }
    }
}

/// The whole flow in one sheet: pick a note, the drafts, then what was kept.
struct CardsFromNoteSheet: View {
    @Bindable var model: CardsFromNoteModel
    /// "Study now", with the deck file the cards went into.
    let onStudy: (String) -> Void
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var editing: Int?

    /// Side by side, or stacked at the accessibility sizes so no label is cut.
    private var row: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
    }

    var body: some View {
        NavigationStack {
            content
                .background(colors.surface)
                .navigationTitle(Text(s: model.step == .pick ? "Make cards from a note" : "Cards from this note"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .accessibilityIdentifier("cards.fromNote")
        .sheet(isPresented: Binding(get: { model.consentPlan != nil }, set: { if !$0, model.consentPlan != nil { model.decline() } })) {
            if let plan = model.consentPlan {
                AIConsentSheet(plan: plan, localAvailable: model.service.localAvailable,
                               onSend: { Task { await model.approve() } }, onLocal: { model.decline() },
                               onCancel: { model.decline() })
                    .inkThemed()
            }
        }
        .sheet(item: Binding(get: { editing.map(EditedCard.init) }, set: { editing = $0?.index })) { edited in
            CardDraftEditor(draft: $model.drafts[edited.index]) { editing = nil }
                .inkThemed()
        }
        .inkAlert(Text(s: "Keep in this deck anyway?"), isPresented: $model.asksPrivate,
                  message: Text(s: "Some of these cards come from an encrypted note. The deck is not encrypted."),
                  actions: [
                      InkAlertAction(Text(verbatim: SL.tr("Cancel")), role: .cancel),
                      InkAlertAction(Text(s: "Keep in this deck anyway")) { model.keep(anyway: true) },
                  ])
        .presentationDetents([.large])
        .inkThemed()
    }

    @ViewBuilder
    private var content: some View {
        switch model.step {
        case .pick: picker
        case .reading(let done, let total):
            progress(total > 0 ? SL.tr("Reading handwriting, page \(min(done + 1, total)) of \(total)…") : SL.tr("Reading handwriting…"))
        case .making: progress(SL.tr("Making cards on this device…"))
        case .drafts: draftList
        case .kept(let added): keptView(added)
        }
    }

    // MARK: Pick a note

    private var picker: some View {
        List {
            // The deck and the amount first: with every note listed (M12d) they would sit below 60 rows.
            Section {
                InkPicker(SL.tr("Deck"), selection: $model.deckFile) {
                    ForEach(model.decks, id: \.file) { deck in Text(verbatim: deck.name).tag(deck.file) }
                }
                .disabled(model.decks.isEmpty)
                .accessibilityIdentifier("cards.deck")
                .listRowBackground(colors.surface)
                LabeledContent {
                    Text(verbatim: CardDraftText.amount(model.service.cardsSettings))
                        .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                } label: {
                    Text(s: "Cards")
                }
                .listRowBackground(colors.surface)
            } footer: {
                if model.decks.isEmpty {
                    Text(s: "Make a deck first: a note tagged #flashcards.")
                } else if let failure = model.failure {
                    Text(verbatim: failure).foregroundStyle(colors.danger)
                }
            }
            Section {
                InkSearchField(Text(s: "Search notes"), text: $model.query, cancelLabel: Text(verbatim: SL.tr("Cancel")),
                               fieldIdentifier: "cards.search")
                    .listRowBackground(colors.surface)
                ForEach(model.notes) { entry in
                    InkChoiceRow(isSelected: model.note?.path == entry.path) { model.note = entry } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: entry.name).foregroundStyle(colors.onSurface)
                            Text(verbatim: noteLine(entry)).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .listRowBackground(colors.surface)
                    .accessibilityIdentifier("cards.note")
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func noteLine(_ entry: LibraryEntry) -> String {
        let folder = entry.parent.components(separatedBy: "/").last.flatMap { $0.isEmpty ? nil : $0 }
        let kind: String
        switch entry.kind {
        case .notebook: kind = SL.tr("notebook")
        case .note: kind = SL.tr("Markdown")
        default: kind = SL.tr("PDF")
        }
        return [folder, kind].compactMap { $0 }.joined(separator: " · ")
    }

    private func progress(_ text: String) -> some View {
        VStack(spacing: Tokens.Spacing.s3) {
            ProgressView()
            Text(verbatim: text).font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
            InkButton(Text(verbatim: SL.tr("Stop")), variant: .secondary) { model.stop() }
                .accessibilityIdentifier("cards.stop")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("cards.making")
    }

    // MARK: Drafts

    private var draftList: some View {
        VStack(spacing: 0) {
            row {
                Text(verbatim: CardDraftText.count(model.drafts))
                    .font(.subheadline).foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("cards.count")
                if !typeSize.isAccessibilitySize { Spacer() }
                InkButton(Text(s: "Keep all"), variant: .quiet) { model.keepAll() }
                    .accessibilityIdentifier("cards.keepAll")
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, Tokens.Spacing.s2)
            List {
                ForEach(Array(model.drafts.enumerated()), id: \.offset) { index, draft in
                    HStack(alignment: .top, spacing: Tokens.Spacing.s3) {
                        InkCheckbox(isOn: $model.drafts[index].keep, label: Text(verbatim: CardDraftText.question(draft)))
                            .accessibilityIdentifier("cards.keep")
                        InkTapArea(inList: true) { editing = index } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(verbatim: CardDraftText.question(draft)).foregroundStyle(colors.onSurface)
                                Text(verbatim: CardDraftText.detail(draft, deck: model.deckName))
                                    .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .accessibilityHint(Text(s: "Edit the card"))
                    }
                    .listRowBackground(colors.surface)
                    .accessibilityIdentifier("cards.draft")
                }
                .onDelete { model.delete(at: $0) }
            }
            .scrollContentBackground(.hidden)
            if model.dropped > 0 {
                Text(verbatim: SL.tr("\(Int(model.dropped)) cards left out: their answer is not in the note."))
                    .font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s4)
            }
            if let failure = model.failure {
                Text(verbatim: failure).font(.footnote).foregroundStyle(colors.danger)
                    .padding(.horizontal, Tokens.Spacing.s4)
            }
            row {
                InkButton(Text(s: "Drop the rest"), variant: .secondary, action: onClose)
                    .accessibilityIdentifier("cards.drop")
                InkButton(Text(verbatim: CardDraftText.keepButton(model.drafts, deck: model.deckName))) { model.keep() }
                    .disabled(model.keptCount == 0)
                    .accessibilityIdentifier("cards.keepTicked")
            }
            .padding(Tokens.Spacing.s4)
        }
    }

    private func keptView(_ added: Int) -> some View {
        VStack(spacing: Tokens.Spacing.s4) {
            Text(verbatim: CardDraftText.kept(added, deck: model.deckName))
                .font(.body).foregroundStyle(colors.onSurface)
                .multilineTextAlignment(.center)
                .accessibilityIdentifier("cards.kept")
            InkButton(Text(s: "Study now")) { onStudy(model.deckFile) }
                .accessibilityIdentifier("cards.studyNow")
        }
        .padding(Tokens.Spacing.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            InkBarButton(action: { model.stop(); onClose() }) { Text(verbatim: SL.tr(model.step == .pick ? "Cancel" : "Close")) }
                .accessibilityIdentifier("cards.close")
                .largeToolbarLabel(Text(verbatim: SL.tr(model.step == .pick ? "Cancel" : "Close")))
        }
        if model.step == .pick {
            ToolbarItem(placement: .confirmationAction) {
                InkBarButton(action: { Task { await model.make() } }) { Text(s: "Make cards") }
                    .disabled(model.note == nil || model.decks.isEmpty)
                    .accessibilityIdentifier("cards.make")
                    .largeToolbarLabel(Text(s: "Make cards"))
            }
        }
    }
}

private struct EditedCard: Identifiable {
    let index: Int
    var id: Int { index }
}

/// Editing one draft before it is kept: the question (or cloze sentence) and the answer.
struct CardDraftEditor: View {
    @Binding var draft: AICardDraft
    let onDone: () -> Void

    var body: some View {
        NavigationStack {
            Form {
                InkTextField(Text(verbatim: SL.tr(draft.cloze ? "Sentence" : "Question")), text: $draft.question, kind: .multiline)
                    .accessibilityIdentifier("cards.edit.question")
                InkTextField(Text(verbatim: SL.tr("Answer")), text: $draft.answer, kind: .multiline)
                    .accessibilityIdentifier("cards.edit.answer")
            }
            .navigationTitle(Text(s: "Edit card"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(action: onDone) { Text(verbatim: SL.tr("Done")) }
                        .accessibilityIdentifier("cards.edit.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
