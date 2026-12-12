// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Settings › Audio and AI › AI (AUD-16, AUD-17, AUD-20); Speech sits
/// beside it in the same group. The settings that sync live in the core;
/// the key lives in the Keychain.
struct AISettingsView: View {
    var privacyOnly = false
    @Environment(LibraryStore.self) private var store: LibraryStore?
    @State private var values = AISettingsValues()
    @State private var engine = AIEngineConfig()
    @State private var excludeTags = ""
    @State private var excludeFolders = ""
    @State private var errorMessage: String?
    @State private var loaded = false
    @State private var aiState = AIState()
    @State private var asksRemoveModels = false

    private var service: AIService? { libraryAI(store?.backend) }
    private var externalAllowed: Bool { !AIManaged.externalDisabled }

    var body: some View {
        List {
            if service == nil {
                Text(ai: "Open a library to set up AI.")
                    .foregroundStyle(.inkMuted)
            } else if privacyOnly {
                if aiState.enabled { privacySection }
            } else if let service {
                if LumenFlags.shared.ai, !aiState.enabled {
                    Text(verbatim: LumenAIStrings.tr("AI is off. You can still write, read and search your notes."))
                        .foregroundStyle(.inkMuted)
                        .accessibilityIdentifier("ai.home.off")
                }
                // AUD-22: one switch first; the engine and the rest only while it is on.
                AIFeaturesSection(service: service, state: $aiState, asksRemoveModels: $asksRemoveModels, onError: { errorMessage = $0 })
                if aiState.enabled {
                    engineSection
                    consentSection
                    summarySection
                    askSection
                    privacySection
                    logSection
                }
            }
        }
        .readsAIState(service, into: $aiState)
        .modifier(RemoveModelsAlert(service: service, isPresented: $asksRemoveModels, onError: { errorMessage = $0 }))
        .navigationTitle(privacyOnly ? Text(verbatim: LumenAIStrings.tr("Privacy")) : Text(ai: "AI"))
        .navigationBarTitleDisplayMode(.inline)
        .inkAlert(
            Text(ai: "Something went wrong"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
            message: Text(verbatim: errorMessage ?? ""),
            actions: [InkAlertAction(Text(ai: "OK"), role: .cancel)]
        )
        .onAppear(perform: load)
    }

    private func load() {
        guard let service else { return }
        service.setExternalAllowed(externalAllowed)
        values = service.settings
        engine = service.engineConfig(nil)
        let rules = service.excludeRules
        excludeTags = rules.tags.map { "#" + $0 }.joined(separator: " ")
        excludeFolders = rules.folders.joined(separator: ", ")
        loaded = true
    }

    private func save(_ change: (inout AISettingsValues) -> Void) {
        guard let service else { return }
        var next = values
        change(&next)
        do {
            try service.setSettings(next)
            values = service.settings
        } catch {
            errorMessage = AIWork.message(error)
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AISettingsValues, T>) -> Binding<T> {
        Binding(get: { values[keyPath: keyPath] }, set: { value in save { $0[keyPath: keyPath] = value } })
    }

    // MARK: Engine

    private var engineSection: some View {
        Section {
            NavigationLink {
                AIEngineView(onChange: { engine = $0 })
            } label: {
                HStack {
                    Text(ai: "Language model")
                    Spacer()
                    Text(verbatim: engine.engine == .off ? AIEngineKind.off.title : (engine.name.isEmpty ? engine.engine.title : engine.name))
                        .foregroundStyle(.inkMuted)
                }
            }
            .accessibilityIdentifier("ai.settings.engine")
        } header: {
            Text(ai: "Engine")
        } footer: {
            Text(ai: "Recording, transcription, recognition and search work offline. Text only leaves the device with your own key or server, after you agree.")
        }
    }

    private var consentSection: some View {
        Section {
            InkPicker(selection: binding(\.consent)) {
                ForEach(AIConsentMode.allCases) { Text(verbatim: $0.title).tag($0) }
            } label: {
                Text(ai: "Consent for external engines")
            }
            .accessibilityIdentifier("ai.settings.consent")
        } footer: {
            Text(ai: "“Once per session” lasts until Inkstead goes to the background.")
        }
    }

    private var summarySection: some View {
        Section {
            InkPicker(selection: binding(\.summaryFormat)) {
                ForEach(AISummaryFormat.allCases) { Text(verbatim: $0.title).tag($0) }
            } label: {
                Text(ai: "Default format")
            }
            InkPicker(selection: binding(\.summaryLanguage)) {
                ForEach(AILanguageChoice.all, id: \.self) { Text(verbatim: AILanguageChoice.title($0)).tag($0) }
            } label: {
                Text(ai: "Summary language")
            }
            InkToggle(isOn: binding(\.showSourceRefs)) { Text(ai: "Show source references") }
        } header: {
            Text(ai: "Summaries")
        }
    }

    private var askSection: some View {
        Section {
            InkPicker(selection: binding(\.askScope)) {
                ForEach(AIScope.allCases) { Text(verbatim: $0.title).tag($0) }
            } label: {
                Text(ai: "Default scope")
            }
            InkPicker(selection: binding(\.askChunks)) {
                ForEach([UInt32(4), 8, 16], id: \.self) { Text(verbatim: AIRefs.number($0)).tag($0) }
            } label: {
                Text(ai: "Passages per question")
            }
            InkToggle(isOn: binding(\.saveChats)) { Text(ai: "Save chats automatically") }
        } header: {
            Text(ai: "Questions")
        } footer: {
            Text(ai: "Saved chats go to the folder “AI chats” as notes.")
        }
    }

    private var privacySection: some View {
        Section {
            InkTextField(Text(ai: "Tags, such as #private"), text: $excludeTags)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(saveRules)
                .accessibilityIdentifier("ai.settings.excludeTags")
            InkTextField(Text(ai: "Folders, separated by commas"), text: $excludeFolders)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(saveRules)
            InkToggle(isOn: binding(\.privateLocal)) { Text(ai: "Use these notes with the local model") }
        } header: {
            Text(ai: "Never send to external engines")
        } footer: {
            Text(ai: "Notes with these tags and notes in these folders never leave the device, not even as a source of an answer.")
        }
    }

    private var logSection: some View {
        Section {
            NavigationLink {
                AILogView()
            } label: {
                Text(ai: "Log")
            }
            .accessibilityIdentifier("ai.settings.log")
            InkToggle(isOn: binding(\.logContent)) { Text(ai: "Store content in log") }
            InkPicker(selection: binding(\.logDays)) {
                Text(ai: "30 days").tag(UInt32(30))
                Text(ai: "90 days").tag(UInt32(90))
                Text(ai: "1 year").tag(UInt32(365))
            } label: {
                Text(ai: "Keep log for")
            }
        } header: {
            Text(ai: "Privacy")
        } footer: {
            Text(ai: "The log lists every request to an external engine on this device. It does not sync.")
        }
    }

    private func saveRules() {
        guard let service else { return }
        let tags = excludeTags.split(whereSeparator: { $0 == " " || $0 == "," })
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: "#")) }
            .filter { !$0.isEmpty }
        let folders = excludeFolders.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        do {
            try service.setExcludeRules(AIExcludeRules(tags: tags, folders: folders))
        } catch {
            errorMessage = AIWork.message(error)
        }
    }
}

/// Settings › Speech and AI › Language model: the engine, and the
/// connection for an own key or server.
struct AIEngineView: View {
    let onChange: (AIEngineConfig) -> Void

    @Environment(LibraryStore.self) private var store: LibraryStore?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.inkColors) private var colors
    @State private var config = AIEngineConfig()
    @State private var key = ""
    @State private var hadKey = false
    @State private var testResult: String?
    @State private var testFailed = false
    @State private var testing = false
    @State private var errorMessage: String?
    @State private var adapters: [AIAdapterInfo] = []
    /// Changes when local models load, so "Local model" turns on.
    @State private var localStatus = AILocalStatus()

    private var service: AIService? { libraryAI(store?.backend) }
    private var externalAllowed: Bool { !AIManaged.externalDisabled }
    private var localAvailable: Bool { (service?.localAvailable ?? false) || localStatus.chat != nil && localStatus.runtime }

    private var engines: [AIEngineKind] {
        externalAllowed ? [.local, .openaiCompatible, .ownServer, .off] : [.local, .off]
    }

    var body: some View {
        List {
            Section {
                ForEach(engines) { kind in
                    InkTapArea(inList: true) {
                        select(kind)
                    } label: {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 2) {
                                // The row doesn't fade when disabled (InkTapArea), so its title draws the disabled color.
                                Text(verbatim: kind.title)
                                    .foregroundStyle(kind == .local && !localAvailable ? colors.onSurfaceDisabled : colors.onSurface)
                                Text(verbatim: kind == .local && !localAvailable
                                    ? AIL10n.tr("Not available on this device yet; use your own server or API key.")
                                    : kind.hint)
                                    .font(.footnote)
                                    .foregroundStyle(.inkMuted)
                            }
                            Spacer()
                            if config.engine == kind {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .disabled(kind == .local && !localAvailable)
                    .accessibilityAddTraits(config.engine == kind ? .isSelected : [])
                    .accessibilityIdentifier("ai.engine.\(kind.rawValue)")
                }
            } footer: {
                if let reason = AIManaged.restriction.text {
                    Text(verbatim: reason)
                        .accessibilityIdentifier("ai.externalOff")
                }
            }
            if config.engine.isExternal {
                connectionSection
                testSection
            }
            if let service {
                LocalModelsSection(
                    service: service,
                    chosen: Binding(
                        get: { config.engine == .local ? config.model : "" },
                        set: { id in
                            config.engine = .local
                            config.model = id
                            commit()
                        }
                    ),
                    onChange: { localStatus = $0 }
                )
            }
        }
        .navigationTitle(Text(ai: "Language model"))
        .navigationBarTitleDisplayMode(.inline)
        .inkAlert(
            Text(ai: "Something went wrong"),
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }),
            message: Text(verbatim: errorMessage ?? ""),
            actions: [InkAlertAction(Text(ai: "OK"), role: .cancel)]
        )
        .onAppear {
            guard let service else { return }
            config = service.engineConfig(nil)
            adapters = service.adapters()
            hadKey = AIKeyStore.hasKey(for: service.keyID(config))
        }
        .onDisappear(perform: commit)
        // Leaving the app saves it too: an app that is closed from the background never
        // sees this screen disappear.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { commit() }
        }
    }

    private var connectionSection: some View {
        Section {
            InkTextField(Text(ai: "Connection name"), text: $config.name)
                .accessibilityIdentifier("ai.connection.name")
            InkTextField(Text(ai: "Base URL, such as https://api.example.com/v1"), text: $config.baseURL, leftToRight: true)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("ai.connection.url")
            InkTextField(Text(ai: "Model name"), text: $config.model, leftToRight: true)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("ai.connection.model")
            if config.engine == .openaiCompatible {
                InkPicker(selection: $config.adapter) {
                    ForEach(adapters) { adapter in
                        Text(verbatim: adapter.label).tag(adapter.name == "openai-compatible" ? "" : adapter.name)
                    }
                } label: {
                    Text(ai: "Protocol")
                }
                InkTextField(Text(ai: hadKey ? "Key saved on this device" : "API key"), text: $key, kind: .password, leftToRight: true)
                    .accessibilityIdentifier("ai.connection.key")
            }
        } header: {
            Text(ai: "Connection")
        } footer: {
            Text(ai: config.engine == .openaiCompatible
                ? "The key stays in this device's Keychain and never syncs. Enter it on each device."
                : "Plain http:// works only for servers on your own network.")
        }
    }

    private var testSection: some View {
        Section {
            InkButton(variant: .quiet) {
                test()
            } label: {
                HStack {
                    Text(ai: "Test connection")
                    if testing {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(testing || config.baseURL.isEmpty || config.model.isEmpty)
            .accessibilityIdentifier("ai.connection.test")
            if let testResult {
                Label {
                    Text(verbatim: testResult)
                } icon: {
                    Image(systemName: testFailed ? "xmark.octagon" : "checkmark.circle")
                }
                .foregroundStyle(testFailed ? colors.danger : colors.success)
                .accessibilityIdentifier("ai.connection.result")
            }
        } footer: {
            Text(ai: "Sends “Reply with OK” and shows the answer. The request is in the log.")
        }
    }

    private func select(_ kind: AIEngineKind) {
        config.engine = kind
        if !kind.isExternal { commit() }
    }

    private func storeKey() {
        guard let service else { return }
        let id = service.keyID(config)
        if !key.isEmpty {
            AIKeyStore.setKey(key, for: id)
            hadKey = true
            key = ""
        }
    }

    private func commit() {
        guard let service else { return }
        if config.engine.isExternal, config.baseURL.isEmpty || config.model.isEmpty { return }
        do {
            try service.setEngineConfig(nil, config)
            storeKey()
            config = service.engineConfig(nil)
            onChange(config)
        } catch {
            errorMessage = AIWork.message(error)
        }
    }

    private func test() {
        guard let service else { return }
        commit()
        let config = config
        let key = AIKeyStore.key(for: service.keyID(config))
        testing = true
        testResult = nil
        Task {
            do {
                let answer = try await AIWork.run { try service.testConnection(config, key: key) }
                testResult = AIL10n.format("The engine answered: %@", answer)
                testFailed = false
            } catch {
                testResult = AIWork.message(error)
                testFailed = true
            }
            testing = false
        }
    }
}

/// Settings › Speech and AI › Log (AUD-20 step 4).
struct AILogView: View {
    @Environment(LibraryStore.self) private var store: LibraryStore?

    var body: some View {
        if let store, let service = libraryAI(store.backend), AppLockController.shared.allowsSensitiveUI {
            AILogList(service: service, library: store.backend).id(LumenAccess(store))
        }
    }
}

private struct AILogList: View {
    let service: AIService
    let library: LibraryBackend?
    @State private var entries: [AILogEntry] = []
    @State private var confirmsClear = false
    @State private var loading = true
    @State private var failure: String?
    @State private var revision = 0

    var body: some View {
        List {
            if loading {
                ProgressView()
            } else if let failure {
                Text(verbatim: failure)
                    .accessibilityIdentifier("ai.log.error")
                InkButton(variant: .quiet) { revision += 1 } label: { Text(ai: "Try again") }
            } else if entries.isEmpty {
                Text(ai: "No requests left this device.")
                    .foregroundStyle(.inkMuted)
                    .accessibilityIdentifier("ai.log.empty")
            }
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(verbatim: featureTitle(entry.feature)).font(.body.weight(.semibold))
                        Spacer()
                        Text(entry.date, format: .dateTime.day().month().hour().minute())
                            .font(.footnote)
                            .foregroundStyle(.inkMuted)
                    }
                    Text(verbatim: entry.connection.isEmpty ? entry.url : "\(entry.connection) · \(entry.url)")
                        .font(.footnote)
                        .foregroundStyle(.inkMuted)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(verbatim: amounts(entry)).font(.footnote).monospacedDigit()
                    if !entry.sources.isEmpty {
                        Text(verbatim: entry.sources.joined(separator: ", "))
                            .font(.footnote)
                            .foregroundStyle(.inkMuted)
                            .lineLimit(2)
                    }
                    if let content = entry.content {
                        DisclosureGroup {
                            Text(verbatim: content).font(.system(.footnote, design: .monospaced)).textSelection(.enabled)
                        } label: {
                            Text(ai: "Sent text")
                        }
                    }
                }
                .padding(.vertical, 2)
                .accessibilityElement(children: .combine)
            }
        }
        .navigationTitle(Text(ai: "Log"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                InkBarButton(role: .destructive) { confirmsClear = true } label: { Text(ai: "Clear log") }
                    .disabled(entries.isEmpty)
                    .accessibilityIdentifier("ai.log.clear")
            }
        }
        .inkAlert(
            Text(ai: "Clear the AI log on this device?"),
            isPresented: $confirmsClear,
            actions: [
                InkAlertAction(Text(ai: "Cancel"), role: .cancel),
                InkAlertAction(Text(ai: "Clear log"), role: .destructive) {
                    Task { await load(clear: true) }
                },
            ]
        )
        .task(id: revision) { await load(clear: false) }
    }

    private func load(clear: Bool) async {
        loading = true
        entries = []
        failure = nil
        defer { loading = false }
        do {
            if clear {
                try await AIWork.run { try service.clearLog() }
            }
            let lumen = LumenFlags.shared.ai
            entries = try await AIWork.run {
                let rows = try service.logEntries()
                guard lumen, let library else { return rows }
                let privacy = try AIHomePrivacy.read(library, service: service)
                return rows.map(privacy.redacting)
            }
        } catch {
            failure = AIL10n.tr("Could not access the AI log.")
        }
    }

    private func featureTitle(_ feature: String) -> String {
        switch feature {
        case "summarize": AIL10n.tr("Summary")
        case "ask": AIL10n.tr("Question")
        case "quiz": AIL10n.tr("Quiz questions")
        case "transcribe": AIL10n.tr("Transcription")
        case "test": AIL10n.tr("Test connection")
        case "download": AIL10n.tr("Model download")
        default: feature
        }
    }

    private func amounts(_ e: AILogEntry) -> String {
        var parts: [String] = []
        if let seconds = e.audioSeconds {
            parts.append(AIL10n.format("%lld s of audio", Int(seconds)))
        } else if let tokens = e.tokensIn {
            parts.append(AIL10n.format("%lld tokens sent", Int(tokens)))
        }
        if let out = e.tokensOut { parts.append(AIL10n.format("%lld received", Int(out))) }
        if let bytes = e.bytes { parts.append(ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)) }
        switch e.status {
        case "incomplete": parts.append(AIL10n.tr("Incomplete"))
        case "stopped": parts.append(AIL10n.tr("Stopped"))
        default:
            if !e.isComplete { parts.append(AIL10n.format("Error %@", e.status)) }
        }
        return parts.joined(separator: " · ")
    }
}

/// AUD-22 step 4 on the settings screen: "Also remove the downloaded models?" after turning AI off.
private struct RemoveModelsAlert: ViewModifier {
    let service: AIService?
    @Binding var isPresented: Bool
    let onError: (String) -> Void

    func body(content: Content) -> some View {
        if let service {
            let alert = AIFeaturesSection.removeModelsAlert(service, onError: onError)
            content.inkAlert(alert.title, isPresented: $isPresented, message: alert.message, actions: alert.actions)
        } else {
            content
        }
    }
}
