// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M5 AI API of the UniFFI module `InksteadCore` to the protocols
// in AITypes.swift. Compiled only when the core is linked.

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

// MARK: - Conversions

extension AIEngineKind {
    init(_ k: AiEngineKind) {
        switch k {
        case .local: self = .local
        case .system: self = .system
        case .openaiCompatible: self = .openaiCompatible
        case .ownServer: self = .ownServer
        case .off: self = .off
        }
    }

    var core: AiEngineKind {
        switch self {
        case .local: .local
        case .system: .system
        case .openaiCompatible: .openaiCompatible
        case .ownServer: .ownServer
        case .off: .off
        }
    }
}

extension AIFeature {
    var core: AiFeature {
        switch self {
        case .summarize: .summarize
        case .ask: .ask
        case .quiz: .quiz
        case .transcribe: .transcribe
        }
    }
}

extension AISummaryFormat {
    init(_ f: AiSummaryFormat) {
        switch f {
        case .short: self = .short
        case .keyPoints: self = .keyPoints
        case .detailed: self = .detailed
        case .actionItems: self = .actionItems
        }
    }

    var core: AiSummaryFormat {
        switch self {
        case .short: .short
        case .keyPoints: .keyPoints
        case .detailed: .detailed
        case .actionItems: .actionItems
        }
    }
}

extension AIScope {
    init(_ s: AiScope) {
        switch s {
        case .note: self = .note
        case .folder: self = .folder
        case .library: self = .library
        }
    }

    var core: AiScope {
        switch self {
        case .note: .note
        case .folder: .folder
        case .library: .library
        }
    }
}

extension AIConsentMode {
    init(_ m: AiConsentMode) {
        switch m {
        case .request: self = .request
        case .session: self = .session
        case .note: self = .note
        }
    }

    var core: AiConsentMode {
        switch self {
        case .request: .request
        case .session: .session
        case .note: .note
        }
    }
}

extension AIEngineConfig {
    init(_ c: AiEngineConfig) {
        self.init(
            engine: AIEngineKind(c.engine), name: c.name, baseURL: c.baseUrl, model: c.model, adapter: c.adapter,
            pictures: c.pictures)
    }

    var core: AiEngineConfig {
        AiEngineConfig(
            engine: engine.core, name: name, baseUrl: baseURL, model: model, adapter: adapter, pictures: pictures)
    }
}

extension AISettingsValues {
    init(_ s: InksteadCore.AiSettings) {
        self.init(
            consent: AIConsentMode(s.consent), temperature: s.temperature, contextTokens: s.contextTokens,
            summaryFormat: AISummaryFormat(s.summaryFormat), summaryLanguage: s.summaryLanguage,
            showSourceRefs: s.showSourceRefs, askScope: AIScope(s.askScope), askChunks: s.askChunks,
            saveChats: s.saveChats, logContent: s.logContent, logDays: s.logDays, privateLocal: s.privateLocal
        )
    }

    var core: InksteadCore.AiSettings {
        InksteadCore.AiSettings(
            consent: consent.core, temperature: temperature, contextTokens: contextTokens,
            summaryFormat: summaryFormat.core, summaryLanguage: summaryLanguage, showSourceRefs: showSourceRefs,
            askScope: askScope.core, askChunks: askChunks, saveChats: saveChats, logContent: logContent,
            logDays: logDays, privateLocal: privateLocal
        )
    }
}

extension AIEngineInfo {
    init(_ i: AiEngineInfo) {
        self.init(
            engine: i.engine, name: i.name, baseURL: i.baseUrl, model: i.model, external: i.external,
            contextTokens: i.contextTokens
        )
    }
}

extension AIAnchor {
    init(_ a: AiAnchor) {
        let kind: AIAnchorKind
        switch a.kind {
        case .line: kind = .line
        case .page: kind = .page
        case .docPage: kind = .docPage
        case .time: kind = .time
        case .selection: kind = .selection
        }
        self.init(
            kind: kind, line: a.line, heading: a.heading, pageID: a.pageId, page: a.page,
            rect: a.rect.map { CGRect(x: CGFloat($0.x), y: CGFloat($0.y), width: CGFloat($0.width), height: CGFloat($0.height)) },
            recording: a.recording, atMs: a.atMs, link: a.link
        )
    }
}

extension AIPassage {
    init(_ p: AiPassage) {
        let kind: AISourceKind
        switch p.kind {
        case .note: kind = .note
        case .handwriting: kind = .handwriting
        case .pdf: kind = .pdf
        case .ocr: kind = .ocr
        case .transcript: kind = .transcript
        case .selection: kind = .selection
        }
        self.init(
            id: p.id, n: p.n, path: p.path, kind: kind, anchor: AIAnchor(p.anchor), label: p.label, text: p.text,
            tokens: p.tokens, included: p.included
        )
    }
}

extension AIOutcome {
    init(_ o: AiOutcome) {
        let finish: AIFinish
        switch o.finish {
        case .done: finish = .done
        case .stopped: finish = .stopped
        case .interrupted: finish = .interrupted
        }
        self.init(
            text: o.text,
            parts: o.parts.map { part in
                let style: AIPartStyle
                switch part.style {
                case .paragraph: style = .paragraph
                case .heading: style = .heading
                case .bullet: style = .bullet
                case .task: style = .task
                }
                return AIPart(text: part.text, style: style, refs: part.refs)
            },
            sources: o.sources.map(AIPassage.init), droppedRefs: o.droppedRefs, notFound: o.notFound,
            noSource: o.noSource, finish: finish, tokensIn: o.tokensIn, tokensOut: o.tokensOut,
            engine: AIEngineInfo(o.engine)
        )
    }
}

extension AIFailure {
    init(_ error: Error) {
        guard let e = error as? AiError else {
            self = .other(error.userMessage)
            return
        }
        switch e {
        case .NotAvailable(let detail): self = .notAvailable(detail)
        case .Http(let status, let detail): self = .http(status: status, detail: detail)
        case .Network(let detail): self = .network(detail)
        case .Blocked(let detail): self = .blocked(detail)
        case .NoConsent: self = .noConsent
        case .NoText(let detail): self = .noText(detail)
        case .BadResponse(let detail), .Invalid(let detail), .Library(let detail): self = .other(detail)
        }
    }
}

/// Runs a core call and turns its error into an `AIFailure`.
private func ai<T>(_ body: () throws -> T) throws -> T {
    do {
        return try body()
    } catch {
        throw AIFailure(error)
    }
}

// MARK: - Objects

final class CoreAIPlan: AIPlanBackend {
    let plan: AiPlan

    init(_ plan: AiPlan) {
        self.plan = plan
    }

    var engine: AIEngineInfo { AIEngineInfo(plan.engine()) }
    var needsConsent: Bool { plan.needsConsent() }
    var passages: [AIPassage] { plan.passages().map(AIPassage.init) }
    var excluded: [AIExcludedItem] {
        plan.excluded().map { AIExcludedItem(path: $0.path, tag: $0.tag, folder: $0.folder) }
    }

    var notices: [AINotice] {
        plan.notices().map { notice in
            switch notice {
            case .shortText: .shortText
            case .keywordsOnly: .keywordsOnly
            case .excluded(let count): .excluded(count)
            case .inParts(let parts): .inParts(parts)
            case .textOnly: .textOnly
            }
        }
    }

    var preview: String { plan.preview() }
    var tokensToSend: UInt32 { plan.tokensToSend() }

    func setIncluded(_ id: String, _ included: Bool) {
        plan.setIncluded(id: id, included: included)
    }
}

final class CoreAIChat: AIChatBackend {
    let chat = AiChat()

    var turns: [AITurn] {
        chat.turns().map { AITurn(question: $0.question, outcome: AIOutcome($0.outcome)) }
    }

    func clear() {
        chat.clear()
    }
}

final class CoreAICancel: AICancelToken {
    let token = AiCancel()

    func cancel() {
        token.cancel()
    }
}

/// Hands streamed text to the app; called on the thread that called `run`.
private final class StreamObserver: AiStreamObserver, @unchecked Sendable {
    let onTextBlock: (String) -> Void
    let onPhaseBlock: (UInt32, UInt32) -> Void

    init(onText: @escaping (String) -> Void, onPhase: @escaping (UInt32, UInt32) -> Void) {
        onTextBlock = onText
        onPhaseBlock = onPhase
    }

    func onText(text: String) {
        onTextBlock(text)
    }

    func onPhase(done: UInt32, total: UInt32) {
        onPhaseBlock(done, total)
    }
}

final class CoreAIService: AIService {
    let assistant: AiAssistant

    init(_ assistant: AiAssistant) {
        self.assistant = assistant
        AIWritingTools.update(AIState(assistant.aiState()))
    }

    // MARK: AUD-22 switches

    var aiState: AIState {
        AIState(assistant.aiState())
    }

    func setAIEnabled(_ on: Bool) throws {
        try ai { try assistant.setAiEnabled(on: on) }
        AIWritingTools.update(aiState)
    }

    func setFeatureSwitch(_ feature: AISwitch, _ on: Bool) throws {
        try ai { try assistant.setFeatureSwitch(feature: feature.core, on: on) }
        AIWritingTools.update(aiState)
    }

    func setManagedOff(_ off: Bool) {
        assistant.setManagedOff(off: off)
        AIWritingTools.update(aiState)
    }

    func closeAICard() throws {
        try ai { try assistant.closeAiCard() }
    }

    var downloadedModelsBytes: UInt64 { assistant.downloadedModelsBytes() }

    func removeDownloadedModels() throws -> UInt32 {
        try ai { try assistant.removeDownloadedModels() }
    }

    var settings: AISettingsValues { AISettingsValues(assistant.settings()) }

    func setSettings(_ settings: AISettingsValues) throws {
        try ai { try assistant.setSettings(settings: settings.core) }
    }

    func engineConfig(_ feature: AIFeature?) -> AIEngineConfig {
        AIEngineConfig(assistant.engineConfig(feature: feature?.core))
    }

    func setEngineConfig(_ feature: AIFeature?, _ config: AIEngineConfig?) throws {
        try ai { try assistant.setEngineConfig(feature: feature?.core, config: config?.core) }
    }

    func adapters() -> [AIAdapterInfo] {
        assistant.adapters().map { AIAdapterInfo(name: $0.name, label: $0.label, custom: $0.custom, embeddings: $0.embeddings) }
    }

    var excludeRules: AIExcludeRules {
        let r = assistant.excludeRules()
        return AIExcludeRules(tags: r.tags, folders: r.folders)
    }

    func setExcludeRules(_ rules: AIExcludeRules) throws {
        try ai { try assistant.setExcludeRules(rules: AiExcludeRules(tags: rules.tags, folders: rules.folders)) }
    }

    func setExternalAllowed(_ allowed: Bool) {
        assistant.setExternalAllowed(allowed: allowed)
    }

    var localAvailable: Bool { assistant.localAvailable() }

    func appBackgrounded() {
        assistant.appBackgrounded()
    }

    func keyID(_ config: AIEngineConfig) -> String {
        aiKeyId(config: config.core)
    }

    func testConnection(_ config: AIEngineConfig, key: String?) throws -> String {
        try ai { try assistant.testConnection(config: config.core, key: key) }
    }

    func prepareSummary(path: String, pages: ClosedRange<UInt32>?, format: AISummaryFormat?, key: String?) throws
        -> AIPlanBackend
    {
        let plan = try ai {
            try assistant.prepareSummary(
                path: path, pageFrom: pages?.lowerBound, pageTo: pages?.upperBound, format: format?.core, key: key
            )
        }
        return CoreAIPlan(plan)
    }

    func prepareSummary(path: String, selection: String, format: AISummaryFormat?, key: String?) throws -> AIPlanBackend {
        let plan = try ai {
            try assistant.prepareSummaryOfSelection(path: path, text: selection, format: format?.core, key: key)
        }
        return CoreAIPlan(plan)
    }

    func newChat() -> AIChatBackend {
        CoreAIChat()
    }

    func prepareAsk(chat: AIChatBackend, question: String, scope: AIScope, path: String, key: String?) throws
        -> AIPlanBackend
    {
        guard let chat = chat as? CoreAIChat else { throw AIFailure.other("not a core chat") }
        let plan = try ai {
            try assistant.prepareAsk(chat: chat.chat, question: question, scope: scope.core, path: path, key: key)
        }
        return CoreAIPlan(plan)
    }

    func newCancel() -> AICancelToken {
        CoreAICancel()
    }

    func run(
        _ plan: AIPlanBackend, decision: AIDecision, cancel: AICancelToken,
        onText: @escaping (String) -> Void, onPhase: @escaping (UInt32, UInt32) -> Void
    ) throws -> AIOutcome {
        guard let plan = plan as? CoreAIPlan, let cancel = cancel as? CoreAICancel else {
            throw AIFailure.other("not a core plan")
        }
        let observer = StreamObserver(onText: onText, onPhase: onPhase)
        let outcome = try ai {
            try assistant.run(
                plan: plan.plan, decision: decision == .send ? .send : .cancel, observer: observer, cancel: cancel.token
            )
        }
        return AIOutcome(outcome)
    }

    func summaryMarkdown(_ plan: AIPlanBackend, title: String, links: Bool) -> String? {
        (plan as? CoreAIPlan)?.plan.summaryMarkdown(title: title, links: links)
    }

    func insertSummary(_ plan: AIPlanBackend, notePath: String, title: String) throws {
        guard let plan = plan as? CoreAIPlan else { throw AIFailure.other("not a core plan") }
        try ai { try assistant.insertSummary(plan: plan.plan, notePath: notePath, title: title) }
    }

    func summaryNote(_ plan: AIPlanBackend, sourcePath: String, title: String) throws -> String {
        guard let plan = plan as? CoreAIPlan else { throw AIFailure.other("not a core plan") }
        return try ai { try assistant.summaryNote(plan: plan.plan, sourcePath: sourcePath, title: title) }
    }

    func saveChat(_ chat: AIChatBackend, title: String, notFound: String) throws -> String {
        guard let chat = chat as? CoreAIChat else { throw AIFailure.other("not a core chat") }
        return try ai { try assistant.saveChat(chat: chat.chat, title: title, notFound: notFound) }
    }

    func logEntries() throws -> [AILogEntry] {
        try ai { try assistant.tryLogEntries() }.map {
            AILogEntry(
                time: $0.time, timeMs: $0.timeMs, connection: $0.connection, url: $0.url, feature: $0.feature,
                tokensIn: $0.tokensIn, tokensOut: $0.tokensOut, audioSeconds: $0.audioSeconds, bytes: $0.bytes,
                sources: $0.sources, status: $0.status, model: $0.model, content: $0.content
            )
        }
    }

    func clearLog() throws {
        try ai { try assistant.clearLog() }
    }

    func localModels(ramBytes: UInt64) -> [AILocalModel] {
        assistant.localModels(ramBytes: ramBytes).map {
            AILocalModel(
                id: $0.id, kind: $0.kind, modelClass: $0.class, version: $0.version, size: $0.size,
                license: $0.license, installed: $0.installed, downloadable: $0.downloadable, fits: $0.fits,
                recommended: $0.recommended, newerVersion: $0.newerVersion
            )
        }
    }

    func refreshModelList() throws {
        _ = try ai { try assistant.refreshModelList(baseUrl: nil) }
    }

    func downloadLocalModel(_ id: String, ramBytes: UInt64) throws {
        _ = try ai { try assistant.downloadLocalModel(id: id, ramBytes: ramBytes, baseUrl: nil) }
    }

    func localModelDownload(_ id: String) -> InkModelDownload? {
        assistant.localModelDownload(id: id).map(InkModelDownload.init)
    }

    func stopLocalModelDownload(_ id: String) {
        assistant.stopLocalModelDownload(id: id)
    }

    func deleteLocalModel(_ id: String) throws {
        try ai { try assistant.deleteLocalModel(id: id) }
    }

    func loadLocalModels(ramBytes: UInt64) -> AILocalStatus {
        let s = assistant.loadLocalModels(ramBytes: ramBytes)
        return AILocalStatus(runtime: s.runtime, chat: s.chat, embed: s.embed, error: s.error)
    }

    func updateIndex() throws {
        _ = try ai { try assistant.updateIndex(cancel: AiCancel()) }
    }
}

/// One assistant per library, kept as long as the app runs.
private enum CoreAIRegistry {
    static var services: [String: CoreAIService] = [:]
    static let lock = NSLock()
}

extension CoreLibraryBackend: AILibraryBackend {
    var ai: AIService {
        CoreAIRegistry.lock.lock()
        defer { CoreAIRegistry.lock.unlock() }
        let key = library.id()
        if let service = CoreAIRegistry.services[key] { return service }
        let service = CoreAIService(library.aiAssistant())
        service.setExternalAllowed(!AIManaged.externalDisabled)
        CoreAIRegistry.services[key] = service
        // #258: the system model and the local models load once the library is on screen.
        Task { @MainActor in
            StartupGate.shared.later("launch: ai models") {
                Task.detached(priority: .utility) { service.attachSystemModel() }
                AIWork.prepareLocal(service)
            }
        }
        return service
    }
}

// MARK: - AUD-22

extension AISwitch {
    var core: InksteadCore.AiSwitch {
        switch self {
        case .summaries: .summaries
        case .ask: .ask
        case .noteViews: .noteViews
        case .askSelection: .askSelection
        case .askRecording: .askRecording
        case .listen: .listen
        case .generateCards: .generateCards
        case .writingTools: .writingTools
        }
    }

    init(_ s: InksteadCore.AiSwitch) {
        switch s {
        case .summaries: self = .summaries
        case .ask: self = .ask
        case .noteViews: self = .noteViews
        case .askSelection: self = .askSelection
        case .askRecording: self = .askRecording
        case .listen: self = .listen
        case .generateCards: self = .generateCards
        case .writingTools: self = .writingTools
        }
    }
}

extension AIState {
    init(_ s: InksteadCore.AiState) {
        self.init(
            enabled: s.enabled,
            managedOff: s.managedOff,
            features: Dictionary(uniqueKeysWithValues: s.features.map { (AISwitch($0.feature), $0.on) }),
            waitingForModel: s.waitingForModel,
            showCard: s.showCard
        )
    }
}


// MARK: - AUD-23 note views

extension AINoteSource {
    init(_ s: AiNoteSource) {
        self.init(id: s.id, kind: Kind(rawValue: s.kind), title: s.title, path: s.path, pageId: s.pageId, url: s.url,
                  addedMs: s.addedMs)
    }
}

extension AIViewSpec {
    init(_ s: AiViewSpec) {
        self.init(view: s.view, name: s.name, instruction: s.instruction)
    }

    var core: AiViewSpec { AiViewSpec(view: view, name: name, instruction: instruction) }
}

extension CoreAIService {
    func viewSpecs() -> [AIViewSpec] {
        assistant.viewSpecs().map(AIViewSpec.init)
    }

    func saveCustomView(name: String, instruction: String) throws -> AIViewSpec {
        AIViewSpec(try ai { try assistant.saveCustomView(name: name, instruction: instruction) })
    }

    func removeCustomView(_ name: String) throws {
        try ai { try assistant.removeCustomView(name: name) }
    }

    func prepareView(path: String, spec: AIViewSpec) throws -> AIPlanBackend {
        CoreAIPlan(try ai { try assistant.prepareView(path: path, spec: spec.core) })
    }

    func saveView(_ plan: AIPlanBackend) throws -> String {
        guard let plan = plan as? CoreAIPlan else { throw AIFailure.other("not a plan of the core") }
        return try ai { try assistant.saveView(plan: plan.plan) }
    }

    func viewsOf(_ path: String) throws -> [AISavedView] {
        try ai { try assistant.viewsOf(path: path) }.map {
            AISavedView(
                name: $0.name, path: $0.path, view: $0.view, made: $0.made, from: $0.from, engine: $0.engine,
                outOfDate: $0.outOfDate,
                pageVersions: $0.pageVersions.map { AIPageVersion(pageId: $0.pageId, version: $0.version) })
        }
    }

    func noteSources(_ path: String) throws -> [AINoteSource] {
        try ai { try assistant.noteSources(path: path) }.map(AINoteSource.init)
    }

    func addWebSource(path: String, url: String) throws -> AINoteSource {
        AINoteSource(try ai { try assistant.addWebSource(path: path, url: url) })
    }

    func removeSource(path: String, id: String) throws {
        try ai { try assistant.removeSource(path: path, id: id) }
    }

    func viewSources(_ viewPath: String) throws -> AIViewSourcesInfo {
        let s = try ai { try assistant.viewSources(viewPath: viewPath) }
        return AIViewSourcesInfo(
            legend: s.legend.map { AIViewLegendEntry(n: $0.n, title: $0.title, path: $0.path, pageId: $0.pageId) },
            lines: s.lines.map { AIViewLineRefs(line: $0.line, refs: $0.refs) })
    }

    func copyViewToNote(viewPath: String, targetPath: String, pageId: String?, part: String?) throws -> AIViewCopy? {
        try ai { try assistant.copyViewToNote(viewPath: viewPath, targetPath: targetPath, pageId: pageId, part: part) }
            .map { AIViewCopy(pageId: $0.pageId, newPage: $0.newPage, change: InkPageChange($0.change)) }
    }

    func viewChanges(_ viewPath: String) throws -> [AIViewChange] {
        try ai { try assistant.viewChanges(viewPath: viewPath) }.compactMap { c in
            AIViewChange.Kind(rawValue: c.kind).map { AIViewChange(pageId: c.pageId, pageNumber: c.pageNumber, kind: $0) }
        }
    }

    func updateStaleViews(path: String, quietMs: UInt64, charging: Bool) throws -> UInt32 {
        try ai { try assistant.updateStaleViews(path: path, quietMs: quietMs, charging: charging, cancel: AiCancel()) }
    }

    var viewsSettings: AIViewsSettings {
        let s = assistant.viewsSettings()
        return AIViewsSettings(keepUpToDate: s.keepUpToDate, defaults: s.defaults)
    }

    func setViewsSettings(_ settings: AIViewsSettings) throws {
        try ai {
            try assistant.setViewsSettings(
                settings: AiViewsSettings(keepUpToDate: settings.keepUpToDate, defaults: settings.defaults))
        }
    }
}

// MARK: - LRN-16 cards from a note

extension AICardDraft {
    init(_ c: AiCardDraft) {
        self.init(
            cloze: c.cloze, question: c.question, answer: c.answer, source: c.source, sourceLabel: c.sourceLabel,
            alreadyInDeck: c.alreadyInDeck, keep: c.keep)
    }

    var core: AiCardDraft {
        AiCardDraft(
            cloze: cloze, question: question, answer: answer, source: source, sourceLabel: sourceLabel,
            alreadyInDeck: alreadyInDeck, keep: keep)
    }
}

extension CoreAIService {
    func prepareCards(path: String, key: String?) throws -> AIPlanBackend {
        CoreAIPlan(try ai { try assistant.prepareCards(path: path, key: key) })
    }

    func cardDrafts(_ plan: AIPlanBackend, deckFile: String?) throws -> AICardDrafts {
        guard let plan = plan as? CoreAIPlan else { throw AIFailure.other("not a plan of the core") }
        let d = try ai { try assistant.cardDrafts(plan: plan.plan, deckFile: deckFile) }
        return AICardDrafts(cards: d.cards.map(AICardDraft.init), dropped: d.dropped)
    }

    func keepCards(deckFile: String, deckName: String, cards: [AICardDraft]) throws -> UInt32 {
        try ai { try assistant.keepCards(deckFile: deckFile, deckName: deckName, cards: cards.map(\.core)) }
    }

    func cardsLeaveEncryption(deckFile: String, cards: [AICardDraft]) -> Bool {
        assistant.cardsLeaveEncryption(deckFile: deckFile, cards: cards.map(\.core))
    }

    func keepCardsFromPrivate(deckFile: String, deckName: String, cards: [AICardDraft]) throws -> UInt32 {
        try ai { try assistant.keepCardsFromPrivate(deckFile: deckFile, deckName: deckName, cards: cards.map(\.core)) }
    }

    var cardsSettings: AICardsSettings {
        let s = assistant.cardsSettings()
        return AICardsSettings(perThousandWords: s.perThousandWords, types: s.types)
    }

    func setCardsSettings(_ settings: AICardsSettings) throws {
        try ai {
            try assistant.setCardsSettings(
                settings: AiCardsSettings(perThousandWords: settings.perThousandWords, types: settings.types))
        }
    }
}

// MARK: - AUD-24 and AUD-25

extension CoreAIService {
    func prepareAskSelection(
        chat: AIChatBackend, path: String, text: String, picture: Data?, question: String, key: String?
    ) throws -> AIPlanBackend {
        guard let chat = chat as? CoreAIChat else { throw AIFailure.other("not a chat of the core") }
        return CoreAIPlan(
            try ai {
                try assistant.prepareAskSelection(
                    chat: chat.chat, path: path, text: text, picture: picture, question: question, key: key)
            })
    }

    func prepareAskRecording(
        chat: AIChatBackend, notePath: String, recording: String, lines: [AITranscriptLine], question: String,
        key: String?
    ) throws -> AIPlanBackend {
        guard let chat = chat as? CoreAIChat else { throw AIFailure.other("not a chat of the core") }
        let core = lines.map { AiTranscriptLine(startMs: $0.startMs, endMs: $0.endMs, text: $0.text) }
        return CoreAIPlan(
            try ai {
                try assistant.prepareAskRecording(
                    chat: chat.chat, notePath: notePath, recording: recording, lines: core, question: question,
                    key: key)
            })
    }

    func prepareAskLive(chat: AIChatBackend, notePath: String, recording: String, question: String, key: String?) throws
        -> AIPlanBackend
    {
        guard let chat = chat as? CoreAIChat else { throw AIFailure.other("not a chat of the core") }
        return CoreAIPlan(
            try ai {
                try assistant.prepareAskLive(
                    chat: chat.chat, notePath: notePath, recording: recording, question: question, key: key)
            })
    }

    func answerTime(_ plan: AIPlanBackend) -> UInt64? {
        (plan as? CoreAIPlan).flatMap { assistant.answerTime(plan: $0.plan) }
    }

    func saveRecordingQuestions(transcriptPath: String, _ questions: [AIRecordingQuestion]) throws {
        let core = questions.map { AiRecordingQuestion(question: $0.question, answer: $0.answer, atMs: $0.atMs) }
        try ai { try assistant.saveRecordingQuestions(transcriptPath: transcriptPath, questions: core) }
    }

    func recordingQuestions(transcriptPath: String) -> [AIRecordingQuestion] {
        assistant.recordingQuestions(transcriptPath: transcriptPath).map {
            AIRecordingQuestion(question: $0.question, answer: $0.answer, atMs: $0.atMs)
        }
    }
}

// MARK: - AUD-26

extension ListenUtterance {
    init(_ u: AiUtterance) {
        self.init(text: u.text, lang: u.lang, speaker: u.speaker, heading: u.heading)
    }
}

extension CoreAIService {
    func listenScript(_ path: String) throws -> [ListenUtterance] {
        try ai { try assistant.listenScript(path: path) }.map(ListenUtterance.init)
    }

    func listenScript(markdown: String, noteLang: String) -> [ListenUtterance] {
        aiListenScriptOf(markdown: markdown, noteLang: noteLang).map(ListenUtterance.init)
    }

    func prepareListenConversation(path: String, key: String?) throws -> AIPlanBackend {
        CoreAIPlan(try ai { try assistant.prepareListenConversation(path: path, key: key) })
    }

    func conversationScript(_ plan: AIPlanBackend, noteLang: String) -> [ListenUtterance] {
        guard let plan = plan as? CoreAIPlan else { return [] }
        return assistant.conversationScript(plan: plan.plan, noteLang: noteLang).map(ListenUtterance.init)
    }

    func pickVoice(lang: String, voices: [ListenVoice], chosen: String?, region: String) -> String? {
        aiPickVoice(lang: lang, voices: voices.map { AiVoice(id: $0.id, lang: $0.lang, quality: $0.quality) },
                    chosen: chosen, region: region)
    }

    func conversationVoices(lang: String, voices: [ListenVoice], region: String) -> [String] {
        aiConversationVoices(lang: lang, voices: voices.map { AiVoice(id: $0.id, lang: $0.lang, quality: $0.quality) },
                             region: region)
    }
}
#endif
