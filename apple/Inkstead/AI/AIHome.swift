// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

enum AIHomeAction: String, CaseIterable, Identifiable {
    case ask, summary, views, cards, listen, recording
    var id: String { rawValue }

    var feature: AISwitch {
        switch self {
        case .ask: .ask
        case .summary: .summaries
        case .views: .noteViews
        case .cards: .generateCards
        case .listen: .listen
        case .recording: .askRecording
        }
    }

    var title: String {
        switch self {
        case .ask: LumenAIStrings.tr("Ask")
        case .summary: LumenAIStrings.tr("Summarize")
        case .views: LumenAIStrings.tr("Note views")
        case .cards: LumenAIStrings.tr("Make cards")
        case .listen: LumenAIStrings.tr("Listen")
        case .recording: LumenAIStrings.tr("Ask during a recording")
        }
    }

    var symbol: String {
        switch self {
        case .ask: "questionmark.bubble"
        case .summary: "text.alignleft"
        case .views: "rectangle.stack"
        case .cards: "rectangle.on.rectangle.angled"
        case .listen: "headphones"
        case .recording: "waveform"
        }
    }

    static func available(state: AIState, notes: Bool, recording: Bool, ask: Bool,
                          summary: Bool, cards: Bool, views: Bool) -> [Self] {
        allCases.filter { action in
            guard !state.managedOff, state.shows(action.feature) else { return false }
            switch action {
            case .ask: return ask
            case .recording: return recording && ask
            case .summary: return notes && summary
            case .views: return notes && views
            case .cards: return notes && cards
            case .listen: return notes
            }
        }
    }
}

/// A library entry point. The editors' panels still own consent, generation and saving.
struct AIHome: View {
    let service: AIService
    let library: LibraryBackend
    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var state = AIState()
    @State private var notes: [LibraryEntry] = []
    @State private var engine = AIEngineConfig()
    @State private var asking: AISheet?
    @State private var live: AskRecordingModel?
    @State private var cards: CardsFromNoteModel?
    @State private var decks: [(file: String, name: String)] = []

    private var recordingNote: LibraryEntry? {
        guard let id = RecordingController.shared.notebookID else { return nil }
        return notes.first { $0.notebookID == id }
    }

    private var actions: [AIHomeAction] {
        AIHomeAction.available(state: state, notes: !notes.isEmpty, recording: recordingNote != nil,
                               ask: service.engineConfig(.ask).engine != .off,
                               summary: service.engineConfig(.summarize).engine != .off,
                               cards: !decks.isEmpty && service.engineConfig(.quiz).engine != .off,
                               views: !service.viewSpecs().isEmpty)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        AIEngineView { engine = $0 }
                    } label: {
                        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                            Text(ai: "Language model")
                            AIEngineBadge(engine: nil, config: engine)
                        }
                    }
                    .accessibilityIdentifier("ai.home.engine")
                }
                Section {
                    ForEach(actions) { action in
                        entry(action).accessibilityIdentifier("ai.home.\(action.id)")
                    }
                }
                Section {
                    NavigationLink {
                        AISettingsView(privacyOnly: true)
                    } label: {
                        Label { Text(ai: "Never send to external engines") } icon: { Image(systemName: "lock") }
                    }
                    .accessibilityIdentifier("ai.home.privacy")
                    NavigationLink {
                        AILogView()
                    } label: {
                        Label(LumenAIStrings.tr("AI log"), systemImage: "list.bullet.rectangle")
                    }
                    .accessibilityIdentifier("ai.home.log")
                    NavigationLink {
                        AISettingsView()
                    } label: {
                        Label(LumenAIStrings.tr("AI settings"), systemImage: "gearshape")
                    }
                    .accessibilityIdentifier("ai.home.settings")
                } header: {
                    Text(verbatim: LumenAIStrings.tr("Privacy"))
                } footer: {
                    Text(verbatim: LumenAIStrings.tr("AI answers can be wrong. Each answer shows the notes it used, so you can check."))
                }
            }
            .navigationTitle(LumenAIStrings.tr("AI in Inkstead"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { InkBarButton("Done") { dismiss() } }
            }
            .onAppear { engine = service.engineConfig(nil) }
        }
        .readsAIState(service, into: $state)
        .onChange(of: store.backend.map(ObjectIdentifier.init)) { dismiss() }
        .onChange(of: state) {
            if !state.enabled || state.managedOff { dismiss() }
        }
        .task(id: store.revision) {
            let backend = library
            let entries = await Task.detached {
                AllNotes.newestFirst(backend).filter {
                    ($0.kind == .note || $0.kind == .notebook) && !$0.locked && !$0.encrypted && !$0.titleHidden
                }
            }.value
            if !Task.isCancelled { notes = entries }
        }
        .task(id: state.shows(.generateCards)) {
            guard state.shows(.generateCards), library.study != nil else {
                decks = []
                return
            }
            let study = StudyModel(library: library)
            await study.load()
            guard !Task.isCancelled, let model = study.newCardModel() else { return }
            decks = model.decks.map { (file: $0, name: model.name(of: $0)) }
        }
        .sheet(item: $cards) { model in
            CardsFromNoteSheet(model: model, onStudy: { _ in
                cards = nil
                dismiss()
                store.sectionRequest = .study
            }, onClose: { cards = nil }).inkThemed()
        }
        .sheet(item: $asking) { sheet in
            AISheetHost(sheet: sheet) { passage in
                asking = nil
                dismiss()
                AISourceOpener.open(passage, store: store)
            }.inkThemed()
        }
        .sheet(item: $live) { model in
            AskRecordingPanel(model: model, onClose: { live = nil }).inkThemed()
        }
    }

    @ViewBuilder private func entry(_ action: AIHomeAction) -> some View {
        let label = Label(action.title, systemImage: action.symbol)
        switch action {
        case .ask:
            InkTapArea(inList: true) {
                asking = .ask(AIAskModel(service: service, notePath: nil, folderPath: "", scope: .library))
            } label: { label }
        case .cards:
            InkTapArea(inList: true) {
                cards = CardsFromNoteModel(service: service, library: library, decks: decks)
            } label: { label }
        case .recording:
            InkTapArea(inList: true) {
                guard let status = RecordingController.shared.status, let note = recordingNote,
                      library.notebookAccess(note.path) == .open else { return }
                live = AskRecordingModel(service: service, notePath: note.path,
                                         recording: status.chunkPath.isEmpty ? status.id : status.chunkPath,
                                         recordingID: status.id)
            } label: { label }
        default:
            NavigationLink {
                AIHomeNotes(action: action, notes: notes, service: service, library: library, close: { dismiss() })
            } label: { label }
        }
    }
}

private struct AIHomeNotes: View {
    let action: AIHomeAction
    let notes: [LibraryEntry]
    let service: AIService
    let library: LibraryBackend
    let close: () -> Void
    @Environment(LibraryStore.self) private var store
    @State private var query = ""
    @State private var summary: AISheet?
    @State private var listen: ListenModel?
    @State private var views: NoteViewsModel?

    var body: some View {
        List(notes.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { note in
            InkTapArea(inList: true) { open(note) } label: {
                VStack(alignment: .leading) {
                    Text(verbatim: note.name)
                    if !note.parent.isEmpty { Text(verbatim: note.parent).font(.caption).foregroundStyle(.inkMuted) }
                }
            }
        }
        .navigationTitle(action.title)
        .searchable(text: $query, prompt: Text("Find a note"))
        .sheet(item: $summary) { sheet in
            AISheetHost(sheet: sheet) { passage in
                summary = nil
                close()
                AISourceOpener.open(passage, store: store)
            }.inkThemed()
        }
        .sheet(item: $listen) { model in
            ListenPanel(model: model, onClose: { listen = nil }).inkThemed()
        }
        .sheet(isPresented: Binding(get: { views != nil }, set: { if !$0 { views = nil } })) {
            if let views { NoteViewsPanel(model: views, hasEditor: false, onClose: { self.views = nil }).inkThemed() }
        }
    }

    private func open(_ note: LibraryEntry) {
        guard service.aiState.shows(action.feature) else { close(); return }
        guard let entry = try? library.item(note.path) else {
            close()
            store.show(L10n.tr("This item is no longer in the library"))
            return
        }
        guard !entry.encrypted, !entry.locked, !entry.titleHidden, library.notebookAccess(entry.path) == .open else {
            close()
            store.open(entry)
            return
        }
        switch action {
        case .summary:
            summary = .summary(AISummaryModel(service: service, path: entry.path))
        case .views:
            let model = NoteViewsModel(service: service, library: library, path: entry.path)
            model.notebookID = entry.notebookID
            model.noteTitle = entry.name
            model.onOpenSource = { path, page in
                views = nil
                close()
                store.open(path: path, pageID: page)
            }
            views = model
        case .listen:
            listen = ListenModel(service: service, library: library, path: entry.path,
                                 title: entry.name, notebookID: entry.notebookID)
        case .ask, .recording, .cards: break
        }
    }
}
