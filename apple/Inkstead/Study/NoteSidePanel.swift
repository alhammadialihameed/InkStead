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

    /// "Make cards from this view" (LRN-16 step 1, a note view, AUD-23): the view's file, `<Note>.views/<name>.md`, is
    /// a Markdown note to the core, so its text is the source and the cards are drafts first, as from the note. The
    /// deck is still the one named like the note's folder, not the views folder (HarmonyOS #930, Android #939).
    @MainActor
    static func forView(_ view: AISavedView, of note: LibraryEntry, service: AIService, library: LibraryBackend) async -> CardsFromNoteModel {
        let model = await forNote(note, service: service, library: library)
        model.note = viewEntry(view, of: note)
        return model
    }

    /// The view's file as a note of the library: a Markdown note in the views folder, as private as its note.
    static func viewEntry(_ view: AISavedView, of note: LibraryEntry) -> LibraryEntry {
        var entry = note
        entry.path = view.path
        entry.name = view.name
        entry.kind = .note
        entry.parent = LibraryPath.parent(view.path)
        entry.notebookID = nil
        entry.cover = nil
        entry.pinned = false
        return entry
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
        noteSidePanel(item, isCompact: isCompact, other: false, onCloseOther: {}) { EmptyView() }
    }

    /// The same, sharing its inspector with another panel (the notebook's views) that shows while `other` is true:
    /// one inspector beside the page. Two inspectors at two levels of the editor raced in Arabic, the views' column
    /// laid out off screen at x −360 when it opened as the side panel's closed (M12h iPad).
    func noteSidePanel<Other: View>(_ item: Binding<NoteSidePanelItem?>, isCompact: Bool, other: Bool,
                                    onCloseOther: @escaping () -> Void,
                                    @ViewBuilder otherPanel: @escaping () -> Other) -> some View {
        inspector(isPresented: Binding(get: { (item.wrappedValue != nil || other) && !isCompact },
                                       set: { if !$0 { item.wrappedValue = nil; onCloseOther() } })) {
            if other {
                otherPanel()
                    .inspectorColumnWidth(min: 320, ideal: 380, max: 460)
            } else if let current = item.wrappedValue {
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
