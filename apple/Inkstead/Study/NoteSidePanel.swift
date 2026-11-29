// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The note's side panel for "Cards from this note" (LRN-16, f6-m12) and "Listen" (AUD-26, f5-m12): beside the page
// on iPad, as the boards show, and a sheet on iPhone. Opened from the More menu of a notebook, a Markdown note or a
// PDF. The same models as Study's sheet and More › Listen.

/// What the side panel shows.
enum NoteSidePanelItem: Identifiable {
    case cards(CardsFromNoteModel)
    case listen(ListenModel)

    var id: ObjectIdentifier {
        switch self {
        case .cards(let model): ObjectIdentifier(model)
        case .listen(let model): ObjectIdentifier(model)
        }
    }
}

extension CardsFromNoteModel {
    /// "Make cards from this note": the decks as New flashcard lists them, the note already chosen, and the drafts
    /// made at once (the picker is Study's way in).
    @MainActor
    static func forNote(_ entry: LibraryEntry, service: AIService, library: LibraryBackend) async -> CardsFromNoteModel {
        let study = StudyModel(library: library)
        await study.load()
        let cards = study.newCardModel()
        let decks = (cards?.decks ?? []).map { (file: $0, name: cards?.name(of: $0) ?? $0) }
        let model = CardsFromNoteModel(service: service, library: library, decks: decks)
        model.note = entry
        if let match = deck(for: entry, in: decks) { model.deckFile = match }
        return model
    }

    /// The deck named like the note's folder ("Physics" for Physics/Pendulum lab); nil keeps the first.
    static func deck(for entry: LibraryEntry, in decks: [(file: String, name: String)]) -> String? {
        let folder = entry.parent.components(separatedBy: "/").last ?? ""
        guard !folder.isEmpty else { return nil }
        return decks.first { $0.name.caseInsensitiveCompare(folder) == .orderedSame }?.file
    }
}

/// The panel's content.
struct NoteSidePanelContent: View {
    let item: NoteSidePanelItem
    let onClose: () -> Void

    @Environment(LibraryStore.self) private var store: LibraryStore?

    var body: some View {
        switch item {
        case .cards(let model):
            CardsFromNoteSheet(model: model, onStudy: { _ in
                onClose()
                // Study, where the new cards wait for their first review.
                store?.sectionRequest = .study
            }, onClose: onClose)
            .task { if model.step == .pick, model.note != nil, !model.decks.isEmpty { await model.make() } }
        case .listen(let model):
            ListenPanel(model: model, onClose: onClose)
        }
    }
}

extension View {
    /// The note's side panel: an inspector beside the page on iPad, a sheet on iPhone.
    func noteSidePanel(_ item: Binding<NoteSidePanelItem?>, isCompact: Bool) -> some View {
        inspector(isPresented: Binding(get: { item.wrappedValue != nil && !isCompact },
                                       set: { if !$0 { item.wrappedValue = nil } })) {
            if let current = item.wrappedValue {
                NoteSidePanelContent(item: current) { item.wrappedValue = nil }
                    .inspectorColumnWidth(min: 320, ideal: 380, max: 460)
            }
        }
        .sheet(isPresented: Binding(get: { item.wrappedValue != nil && isCompact },
                                    set: { if !$0 { item.wrappedValue = nil } })) {
            if let current = item.wrappedValue {
                NoteSidePanelContent(item: current) { item.wrappedValue = nil }
            }
        }
    }
}
