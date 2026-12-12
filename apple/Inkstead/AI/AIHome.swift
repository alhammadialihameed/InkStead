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
        case .views: "sparkles"
        case .cards: "rectangle.on.rectangle.angled"
        case .listen: "waveform"
        case .recording: "mic"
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

/// The core tag lookup includes child tags. Companion Markdown files also protect their owners.
struct AIHomePrivacy: Equatable {
    private let folders: [String]
    private let blocked: Set<String>

    init(rules: AIExcludeRules, encryption: EncryptionInfo, tagged: [String]) {
        folders = (rules.folders + encryption.encryptedFolders).map { $0.lowercased() }
        blocked = Set((tagged + encryption.encryptedNotes + encryption.encryptedNotebooks
                       + encryption.lockedNotebooks).map { $0.lowercased() })
    }

    static func read(_ library: LibraryBackend, service: AIService) throws -> Self {
        let rules = service.excludeRules
        let paths = try rules.tags.flatMap { try library.items(withTag: $0).map(\.path) }
        return Self(rules: rules, encryption: library.encryptionInfo(), tagged: paths)
    }

    var hasProtectedSources: Bool { !blocked.isEmpty || !folders.isEmpty }

    func allows(_ path: String) -> Bool {
        let key = path.lowercased()
        return !key.isEmpty && !blocked.contains(key) && !blocked.contains(key + ".md")
            && !folders.contains { key == $0 || key.hasPrefix($0 + "/") }
    }

    func redacting(_ entry: AILogEntry) -> AILogEntry {
        guard !entry.sources.isEmpty, entry.sources.allSatisfy(allows) else {
            var protected = entry
            protected.sources = []
            protected.content = nil
            return protected
        }
        return entry
    }

    func allows(_ item: LibraryEntry) -> Bool {
        !item.locked && !item.encrypted && !item.titleHidden && allows(item.path)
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
    @Environment(\.inkColors) private var colors
    @State private var configuring = false
    @State private var noteAction: AIHomeAction?
    @State private var refresh = 0
    @State private var ready = Set<AIFeature>()
    @State private var hasSources = false
    @State private var privacy: AIHomePrivacy?
    @State private var loading = true
    @State private var asking: AISheet?
    @State private var live: AskRecordingModel?
    @State private var cards: CardsFromNoteModel?
    @State private var decks: [(file: String, name: String)] = []

    private var recordingNote: LibraryEntry? {
        guard RecordingController.shared.status != nil, let id = RecordingController.shared.notebookID else { return nil }
        return notes.first { $0.notebookID == id }
    }

    private var actions: [AIHomeAction] {
        AIHomeAction.available(state: state, notes: !notes.isEmpty, recording: recordingNote != nil,
                               ask: hasSources && ready.contains(.ask), summary: ready.contains(.summarize),
                               cards: !decks.isEmpty && ready.contains(.quiz), views: !service.viewSpecs().isEmpty)
    }

    private var featured: AIEngineConfig {
        if actions.contains(.ask) { return service.engineConfig(.ask) }
        if actions.contains(.summary) { return service.engineConfig(.summarize) }
        return engine
    }

    var body: some View {
        NavigationStack {
            LumenAIHome(actions: actions, engine: featured, loading: loading,
                        enabled: state.shows(.ask) || state.shows(.summaries),
                        needsModel: (state.shows(.ask) && !ready.contains(.ask))
                            || (state.shows(.summaries) && !ready.contains(.summarize)),
                        configure: { configuring = true }, open: open) {
                settings
            }
            .navigationTitle(LumenAIStrings.tr("AI"))
            .navigationDestination(isPresented: $configuring) {
                AIEngineView { engine = $0 }
            }
            .navigationDestination(item: $noteAction) { action in
                AIHomeNotes(action: action, notes: notes, service: service, library: library, close: { dismiss() })
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { InkBarButton("Done") { dismiss() } }
            }
            .onAppear { refresh += 1 }
        }
        .readsAIState(service, into: $state)
        .onChange(of: LumenAccess(store)) { dismiss() }
        .onChange(of: state) {
            if !state.enabled || state.managedOff { dismiss() } else { refresh += 1 }
        }
        .onChange(of: store.revision) { refresh += 1 }
        .task(id: refresh) { await reload() }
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

    private var settings: some View {
        VStack(spacing: 0) {
            NavigationLink {
                AIEngineView { engine = $0 }
            } label: {
                row("cpu", AIL10n.tr("Language model"), detail: engine.name.isEmpty ? engine.engine.title : engine.name)
            }
            .accessibilityIdentifier("ai.home.engine")
            Divider().padding(.leading, 54)
            NavigationLink { AISettingsView(privacyOnly: true) } label: {
                row("eye.slash", AIL10n.tr("Never send to external engines"))
            }
            .accessibilityIdentifier("ai.home.privacy")
            Divider().padding(.leading, 54)
            NavigationLink { AILogView() } label: { row("clock.arrow.circlepath", LumenAIStrings.tr("AI log")) }
                .accessibilityIdentifier("ai.home.log")
            Divider().padding(.leading, 54)
            NavigationLink { AISettingsView() } label: { row("gearshape", LumenAIStrings.tr("AI settings")) }
                .accessibilityIdentifier("ai.home.settings")
        }
        .buttonStyle(.plain)
    }

    private func row(_ symbol: String, _ title: String, detail: String? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).frame(width: 30, height: 30)
                .foregroundStyle(colors.surface).background(colors.onSurfaceMuted, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title).foregroundStyle(colors.onSurface)
                if let detail { Text(verbatim: detail).font(.footnote).foregroundStyle(colors.onSurfaceMuted) }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.footnote).foregroundStyle(colors.onSurfaceMuted).accessibilityHidden(true)
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
        .frame(minHeight: 44).contentShape(Rectangle())
    }

    private struct Available {
        var privacy: AIHomePrivacy?
        var notes: [LibraryEntry] = []
        var hasSources = false
        var safePicker = false
        var ready: Set<AIFeature> = []
    }

    private func reload() async {
        let access = LumenAccess(store)
        guard !access.locked, service.aiState.enabled, !service.aiState.managedOff else { return }
        engine = service.engineConfig(nil)
        let backend = library, ai = service
        let limit = CardsFromNoteModel.limit
        let result = await Task.detached(priority: .userInitiated) { () -> Available in
            guard let privacy = try? AIHomePrivacy.read(backend, service: ai) else { return Available() }
            let entries = AllNotes.newestFirst(backend)
            let permitted = entries.filter(privacy.allows)
            // Study owns the unfiltered card picker. Offer it only when its whole source list is safe.
            let safePicker = !privacy.hasProtectedSources && entries.count == permitted.count
                && entries.count < AllNotes.entryLimit
                && (try? backend.quickSwitch("", limit: limit).allSatisfy(privacy.allows)) == true
            let features = [AIFeature.ask, .summarize, .quiz].filter { feature in
                let config = ai.engineConfig(feature)
                switch config.engine {
                case .off: return false
                case .local: return ai.localAvailable
                case .system: return SystemModel.isAvailable
                case .openaiCompatible, .ownServer:
                    return !AIManaged.externalDisabled && !config.baseURL.isEmpty && !config.model.isEmpty
                        && (config.engine == .ownServer || AIKeyStore.hasKey(for: ai.keyID(config)))
                }
            }
            return Available(privacy: privacy, notes: permitted.filter { $0.kind == .note || $0.kind == .notebook },
                             hasSources: !permitted.isEmpty, safePicker: safePicker, ready: Set(features))
        }.value
        guard !Task.isCancelled, access == LumenAccess(store) else { return }
        // An ordinary note save must not close the answer. A change to which sources are
        // protected invalidates any editor sheet or card picker already presented.
        if privacy != result.privacy, asking != nil || noteAction != nil || live != nil || cards != nil {
            dismiss()
            return
        }
        privacy = result.privacy
        loading = false
        notes = result.notes
        hasSources = result.hasSources
        ready = result.ready
        decks = []
        guard result.safePicker, state.shows(.generateCards), ready.contains(.quiz), library.study != nil else { return }
        let study = StudyModel(library: library)
        await study.load()
        guard !Task.isCancelled, access == LumenAccess(store), let model = study.newCardModel() else { return }
        let paths = Set(notes.map(\.path))
        decks = model.decks.filter(paths.contains).map { (file: $0, name: model.name(of: $0)) }
    }

    private func open(_ action: AIHomeAction) {
        guard actions.contains(action), service.aiState.shows(action.feature), !LumenAccess(store).locked else { return }
        switch action {
        case .ask:
            let model = AIAskModel(service: service, notePath: nil, folderPath: "", scope: .library)
            model.homeLibrary = library
            asking = .ask(model)
        case .cards:
            cards = CardsFromNoteModel(service: service, library: library, decks: decks)
        case .recording:
            guard let status = RecordingController.shared.status, let note = recordingNote,
                  library.notebookAccess(note.path) == .open else { return }
            live = AskRecordingModel(service: service, notePath: note.path,
                                     recording: status.chunkPath.isEmpty ? status.id : status.chunkPath,
                                     recordingID: status.id)
        default: noteAction = action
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
        Task {
            let backend = library, ai = service
            let permitted = await Task.detached(priority: .userInitiated) {
                (try? AIHomePrivacy.read(backend, service: ai).allows(note)) == true
            }.value
            guard permitted, !LumenAccess(store).locked, store.backend === backend else { close(); return }
            present(note)
        }
    }

    private func present(_ note: LibraryEntry) {
        guard service.aiState.shows(action.feature) else { close(); return }
        guard let entry = try? library.item(note.path) else {
            close()
            store.show(L10n.tr("This item is no longer in the library"))
            return
        }
        guard !entry.encrypted, !entry.locked, !entry.titleHidden, library.notebookAccess(entry.path) == .open else {
            close()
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
