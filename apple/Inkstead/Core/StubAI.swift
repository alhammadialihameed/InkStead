// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The AI part of the stub core (M5): settings in memory, passages from the
// note's paragraphs, and an engine that answers with the first sentence of
// each passage, citing it. It makes no network connection; the real core
// talks to the engines, checks the source numbers and keeps the log.

final class StubAIPlan: AIPlanBackend {
    let engine: AIEngineInfo
    let needsConsent: Bool
    private(set) var passages: [AIPassage]
    let notices: [AINotice]
    let question: String?
    var outcome: AIOutcome?
    weak var chat: StubAIChat?

    init(engine: AIEngineInfo, needsConsent: Bool, passages: [AIPassage], notices: [AINotice], question: String?) {
        self.engine = engine
        self.needsConsent = needsConsent
        self.passages = passages
        self.notices = notices
        self.question = question
    }

    var excluded: [AIExcludedItem] { [] }

    var preview: String {
        passages.filter(\.included).map { "[\($0.n)] (\($0.label))\n\($0.text)" }.joined(separator: "\n\n")
            + (question.map { "\n\n\($0)" } ?? "")
    }

    var tokensToSend: UInt32 {
        UInt32(preview.count / 4 + 400)
    }

    func setIncluded(_ id: String, _ included: Bool) {
        for i in passages.indices where passages[i].id == id {
            passages[i].included = included
        }
    }
}

final class StubAIChat: AIChatBackend {
    var turns: [AITurn] = []

    func clear() {
        turns.removeAll()
    }
}

final class StubAICancel: AICancelToken {
    private(set) var cancelled = false

    func cancel() {
        cancelled = true
    }
}

final class StubAIService: AIService {
    private let library: LibraryBackend
    private let lock = NSLock()
    private var values = AISettingsValues()
    private var engines: [String: AIEngineConfig] = [:]
    private var rules = AIExcludeRules()
    private var log: [AILogEntry] = []
    private var externalAllowed = true
    private var sessionConsent = false

    static let shared = StubAIService(library: StubLibraryBackend.shared)

    init(library: LibraryBackend) {
        self.library = library
    }

    private func locked<T>(_ body: () throws -> T) rethrows -> T {
        lock.lock()
        defer { lock.unlock() }
        return try body()
    }

    // MARK: AUD-22 switches, as the core keeps them

    private var enabledSetting: Bool?
    private var switches: [AISwitch: Bool] = [:]
    private var managedOff = false
    private var cardClosed = false

    var aiState: AIState {
        let state: AIState = locked {
            // A library that chose an engine before AUD-22 keeps AI on.
            let legacy = (engines[""].map { $0.engine != .off }) ?? false
            let enabled = !managedOff && (enabledSetting ?? legacy)
            var features: [AISwitch: Bool] = [:]
            for f in AISwitch.allCases { features[f] = switches[f] ?? true }
            let engine = engines[""]?.engine ?? .off
            let ready = engine.isExternal ? externalAllowed : false
            return AIState(
                enabled: enabled, managedOff: managedOff, features: features,
                waitingForModel: enabled && !ready, showCard: !enabled && !managedOff && !cardClosed)
        }
        AIWritingTools.update(state)
        return state
    }

    func setAIEnabled(_ on: Bool) throws {
        try locked {
            if on && managedOff { throw AIFailure.blocked("AI features are turned off on this device") }
            enabledSetting = on
        }
        _ = aiState
    }

    func setFeatureSwitch(_ feature: AISwitch, _ on: Bool) throws {
        locked { switches[feature] = on }
        _ = aiState
    }

    func setManagedOff(_ off: Bool) {
        locked { managedOff = off }
        _ = aiState
    }

    func closeAICard() throws {
        locked { cardClosed = true }
    }

    var downloadedModelsBytes: UInt64 { 0 }

    func removeDownloadedModels() throws -> UInt32 { 0 }

    var settings: AISettingsValues { locked { values } }

    func setSettings(_ settings: AISettingsValues) throws {
        locked { values = settings }
    }

    func engineConfig(_ feature: AIFeature?) -> AIEngineConfig {
        locked { feature.flatMap { engines[$0.rawValue] } ?? engines[""] ?? AIEngineConfig() }
    }

    func setEngineConfig(_ feature: AIFeature?, _ config: AIEngineConfig?) throws {
        if let config, config.engine.isExternal, config.baseURL.isEmpty {
            throw AIFailure.other("enter the base URL")
        }
        locked { engines[feature?.rawValue ?? ""] = config }
    }

    func adapters() -> [AIAdapterInfo] {
        [
            AIAdapterInfo(name: "openai-compatible", label: "OpenAI-compatible", custom: false, embeddings: true),
            AIAdapterInfo(name: "anthropic", label: "Anthropic Messages API", custom: false, embeddings: false),
        ]
    }

    var excludeRules: AIExcludeRules { locked { rules } }

    func setExcludeRules(_ rules: AIExcludeRules) throws {
        locked { self.rules = rules }
    }

    func setExternalAllowed(_ allowed: Bool) {
        locked { externalAllowed = allowed }
    }

    var localAvailable: Bool { false }

    func appBackgrounded() {
        locked { sessionConsent = false }
    }

    func keyID(_ config: AIEngineConfig) -> String {
        "ai-key-" + String((config.baseURL + "\n" + config.name).hashValue.magnitude, radix: 16)
    }

    private func engine(for feature: AIFeature, key: String?) throws -> AIEngineInfo {
        if let gate = feature.aiSwitch, !aiState.shows(gate) {
            throw AIFailure.notAvailable("AI features are off")
        }
        let config = engineConfig(feature)
        switch config.engine {
        case .off: throw AIFailure.notAvailable("AI features are off")
        case .local, .system: throw AIFailure.notAvailable("Not available on this device; use your own server or API key")
        case .openaiCompatible, .ownServer:
            guard locked({ externalAllowed }) else { throw AIFailure.blocked("external engines are turned off on this device") }
            if config.engine == .openaiCompatible, (key ?? "").isEmpty {
                throw AIFailure.notAvailable("enter the API key on this device first")
            }
            return AIEngineInfo(
                engine: config.engine.rawValue, name: config.name.isEmpty ? config.model : config.name,
                baseURL: config.baseURL, model: config.model, external: true, contextTokens: 16_384
            )
        }
    }

    func testConnection(_ config: AIEngineConfig, key: String?) throws -> String {
        guard !config.baseURL.isEmpty else { throw AIFailure.other("enter the base URL") }
        return "OK"
    }

    private func passages(path: String, text: String) -> [AIPassage] {
        let paragraphs = text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("---") }
        return paragraphs.enumerated().map { i, p in
            AIPassage(
                id: "stub-\(i)", n: UInt32(i + 1), path: path, kind: .note,
                anchor: AIAnchor(kind: .line, line: 0, link: LibraryPath.stem(path)),
                label: LibraryPath.stem(path), text: p, tokens: UInt32(p.count / 4 + 1), included: true
            )
        }
    }

    private func noteText(_ path: String) -> String {
        (try? library.openNote(path).text()) ?? ""
    }

    private func needsConsent(_ engine: AIEngineInfo) -> Bool {
        engine.external && !(settings.consent == .session && locked { sessionConsent })
    }

    func prepareSummary(path: String, pages: ClosedRange<UInt32>?, format: AISummaryFormat?, key: String?) throws
        -> AIPlanBackend
    {
        let engine = try engine(for: .summarize, key: key)
        let list = passages(path: path, text: noteText(path))
        guard !list.isEmpty else { throw AIFailure.noText("No text found to summarize.") }
        let words = list.map(\.text).joined(separator: " ").split(whereSeparator: \.isWhitespace).count
        return StubAIPlan(
            engine: engine, needsConsent: needsConsent(engine), passages: list,
            notices: words < 100 ? [.shortText] : [], question: nil
        )
    }

    func prepareSummary(path: String, selection: String, format: AISummaryFormat?, key: String?) throws -> AIPlanBackend {
        let engine = try engine(for: .summarize, key: key)
        let list = passages(path: path, text: selection)
        guard !list.isEmpty else { throw AIFailure.noText("No text found to summarize.") }
        return StubAIPlan(engine: engine, needsConsent: needsConsent(engine), passages: list, notices: [], question: nil)
    }

    func newChat() -> AIChatBackend {
        StubAIChat()
    }

    func prepareAsk(chat: AIChatBackend, question: String, scope: AIScope, path: String, key: String?) throws
        -> AIPlanBackend
    {
        let engine = try engine(for: .ask, key: key)
        let words = Set(question.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init).filter { $0.count > 2 })
        let list = passages(path: path, text: scope == .note ? noteText(path) : "")
            .filter { p in words.contains { p.text.lowercased().contains($0) } }
        let plan = StubAIPlan(
            engine: engine, needsConsent: !list.isEmpty && needsConsent(engine), passages: Array(list.prefix(8)),
            notices: [.keywordsOnly], question: question
        )
        plan.chat = chat as? StubAIChat
        return plan
    }

    func newCancel() -> AICancelToken {
        StubAICancel()
    }

    func run(
        _ plan: AIPlanBackend, decision: AIDecision, cancel: AICancelToken,
        onText: @escaping (String) -> Void, onPhase: @escaping (UInt32, UInt32) -> Void
    ) throws -> AIOutcome {
        guard decision == .send, let plan = plan as? StubAIPlan else { throw AIFailure.noConsent }
        if plan.engine.external, settings.consent == .session { locked { sessionConsent = true } }
        let used = plan.passages.filter(\.included)
        var parts: [AIPart] = []
        for p in used.prefix(5) {
            let sentence = p.text.split(separator: ".").first.map(String.init) ?? p.text
            parts.append(AIPart(text: sentence.trimmingCharacters(in: .whitespaces), style: .bullet, refs: [p.n]))
        }
        let notFound = plan.question != nil && used.isEmpty
        let text = parts.map { "- \($0.text) [\($0.refs[0])]" }.joined(separator: "\n")
        for line in text.split(separator: "\n") {
            if (cancel as? StubAICancel)?.cancelled == true { break }
            onText(String(line) + "\n")
        }
        let outcome = AIOutcome(
            text: text, parts: parts, sources: used.filter { p in parts.contains { $0.refs.contains(p.n) } },
            notFound: notFound, finish: (cancel as? StubAICancel)?.cancelled == true ? .stopped : .done,
            tokensIn: plan.tokensToSend, tokensOut: UInt32(text.count / 4), engine: plan.engine
        )
        plan.outcome = outcome
        if let question = plan.question {
            plan.chat?.turns.append(AITurn(question: question, outcome: outcome))
        }
        if plan.engine.external {
            locked {
                log.insert(
                    AILogEntry(
                        time: ISO8601DateFormatter().string(from: Date()), timeMs: Int64(Date().timeIntervalSince1970 * 1000),
                        connection: plan.engine.name, url: plan.engine.baseURL,
                        feature: plan.question == nil ? "summarize" : "ask", tokensIn: outcome.tokensIn,
                        tokensOut: outcome.tokensOut, audioSeconds: nil, bytes: nil,
                        sources: Array(Set(used.map(\.path))).sorted(), status: "200", model: plan.engine.model, content: nil
                    ),
                    at: 0
                )
            }
        }
        return outcome
    }

    func summaryMarkdown(_ plan: AIPlanBackend, title: String, links: Bool) -> String? {
        guard let outcome = (plan as? StubAIPlan)?.outcome else { return nil }
        let lines = outcome.parts.map { part in
            "> - \(part.text)" + (links ? part.refs.map { n in " [[\(outcome.source(n)?.anchor.link ?? "")|\(n)]]" }.joined() : "")
        }
        return "<!-- inkstead:ai engine=\(outcome.engine.engine) model=\(outcome.engine.model) -->\n> [!summary] \(title)\n"
            + lines.joined(separator: "\n")
    }

    func insertSummary(_ plan: AIPlanBackend, notePath: String, title: String) throws {
        guard let md = summaryMarkdown(plan, title: title, links: settings.showSourceRefs) else {
            throw AIFailure.other("nothing to insert yet")
        }
        let note = try library.openNote(notePath)
        try note.setText(md + "\n\n" + note.text())
        try note.save()
    }

    func summaryNote(_ plan: AIPlanBackend, sourcePath: String, title: String) throws -> String {
        guard let md = summaryMarkdown(plan, title: title, links: settings.showSourceRefs) else {
            throw AIFailure.other("nothing to insert yet")
        }
        let entry = try library.createNote(in: LibraryPath.parent(sourcePath), title: title)
        let note = try library.openNote(entry.path)
        try note.setText("# \(title)\n\n[[\(LibraryPath.stem(sourcePath))]]\n\n\(md)\n")
        try note.save()
        return entry.path
    }

    func saveChat(_ chat: AIChatBackend, title: String, notFound: String) throws -> String {
        let entry = try library.createNote(in: "", title: title)
        let body = chat.turns.map { t in
            "## \(t.question)\n\n" + (t.outcome.notFound ? notFound : t.outcome.text)
        }.joined(separator: "\n\n")
        let note = try library.openNote(entry.path)
        try note.setText("# \(title)\n\n\(body)\n")
        try note.save()
        return entry.path
    }

    func logEntries() -> [AILogEntry] {
        locked { log }
    }

    func clearLog() throws {
        locked { log.removeAll() }
    }

    func localModels(ramBytes: UInt64) -> [AILocalModel] { [] }

    func refreshModelList() throws {
        throw AIFailure.notAvailable("the model list is not available")
    }

    func downloadLocalModel(_ id: String, ramBytes: UInt64) throws {
        throw AIFailure.notAvailable("the model list is not available")
    }

    func localModelDownload(_ id: String) -> InkModelDownload? { nil }

    func stopLocalModelDownload(_ id: String) {}

    func deleteLocalModel(_ id: String) throws {
        throw AIFailure.other("local model \(id) not found")
    }

    func loadLocalModels(ramBytes: UInt64) -> AILocalStatus { AILocalStatus() }

    func updateIndex() throws {}
}

extension StubLibraryBackend: AILibraryBackend {
    var ai: AIService { StubAIService.shared }
}

// MARK: - AUD-23 note views: the stub lists the built-in views and makes
// none; the core's tests cover making and saving them.

extension StubAIService {
    static let builtInViews: [(String, String)] = [
        ("overview", "Overview"), ("key-points", "Key points"), ("action-items", "Action items"),
        ("cornell", "Cornell sheet"), ("outline", "Outline"), ("timeline", "Timeline"), ("glossary", "Glossary"),
        ("questions", "Questions to review"), ("mind-map", "Mind map"), ("compare", "Compare"),
        ("pros-cons", "Pros and cons"), ("study-guide", "Study guide"),
    ]

    func viewSpecs() -> [AIViewSpec] {
        Self.builtInViews.map { AIViewSpec(view: $0.0, name: $0.1) }
    }

    func saveCustomView(name: String, instruction: String) throws -> AIViewSpec {
        throw AIFailure.notAvailable("This build of the core has no note views.")
    }

    func removeCustomView(_ name: String) throws {}

    func prepareView(path: String, spec: AIViewSpec) throws -> AIPlanBackend {
        throw AIFailure.notAvailable("This build of the core has no note views.")
    }

    func saveView(_ plan: AIPlanBackend) throws -> String {
        throw AIFailure.notAvailable("This build of the core has no note views.")
    }

    func viewsOf(_ path: String) throws -> [AISavedView] { [] }

    func updateStaleViews(path: String, quietMs: UInt64, charging: Bool) throws -> UInt32 { 0 }

    var viewsSettings: AIViewsSettings { AIViewsSettings() }

    func setViewsSettings(_ settings: AIViewsSettings) throws {}

    func noteSources(_ path: String) throws -> [AINoteSource] { [] }

    func addWebSource(path: String, url: String) throws -> AINoteSource {
        throw AIFailure.notAvailable("This build of the core has no note views.")
    }

    func removeSource(path: String, id: String) throws {
        throw AIFailure.notAvailable("This build of the core has no note views.")
    }

    func viewSources(_ viewPath: String) throws -> AIViewSourcesInfo { AIViewSourcesInfo() }

    func copyViewToNote(viewPath: String, targetPath: String, pageId: String?, part: String?) throws -> AIViewCopy? {
        throw AIFailure.notAvailable("This build of the core has no note views.")
    }

    func viewChanges(_ viewPath: String) throws -> [AIViewChange] { [] }
}

// MARK: - LRN-16: the stub makes no cards; the core's tests cover them.

extension StubAIService {
    func prepareCards(path: String, key: String?) throws -> AIPlanBackend {
        throw AIFailure.notAvailable("This build of the core makes no cards.")
    }

    func cardDrafts(_ plan: AIPlanBackend, deckFile: String?) throws -> AICardDrafts { AICardDrafts() }

    func keepCards(deckFile: String, deckName: String, cards: [AICardDraft]) throws -> UInt32 { 0 }
    func cardsLeaveEncryption(deckFile: String, cards: [AICardDraft]) -> Bool { false }
    func keepCardsFromPrivate(deckFile: String, deckName: String, cards: [AICardDraft]) throws -> UInt32 { 0 }

    var cardsSettings: AICardsSettings { AICardsSettings() }

    func setCardsSettings(_ settings: AICardsSettings) throws {}
}

// MARK: - AUD-24 and AUD-25: the stub answers a selection like a note.

extension StubAIService {
    func prepareAskSelection(
        chat: AIChatBackend, path: String, text: String, picture: Data?, question: String, key: String?
    ) throws -> AIPlanBackend {
        try prepareSummary(path: path, selection: text, format: nil, key: key)
    }

    func prepareAskRecording(
        chat: AIChatBackend, notePath: String, recording: String, lines: [AITranscriptLine], question: String,
        key: String?
    ) throws -> AIPlanBackend {
        try prepareSummary(path: notePath, selection: lines.map(\.text).joined(separator: " "), format: nil, key: key)
    }

    func prepareAskLive(chat: AIChatBackend, notePath: String, recording: String, question: String, key: String?) throws
        -> AIPlanBackend
    {
        throw AIFailure.notAvailable("The live transcript is off. Turn it on to ask.")
    }

    func answerTime(_ plan: AIPlanBackend) -> UInt64? { nil }

    func saveRecordingQuestions(transcriptPath: String, _ questions: [AIRecordingQuestion]) throws {}

    func recordingQuestions(transcriptPath: String) -> [AIRecordingQuestion] { [] }
}

// MARK: - AUD-26: the stub reads the note's paragraphs as they are.

extension StubAIService {
    func listenScript(_ path: String) throws -> [ListenUtterance] {
        let text = (try? library.openNote(path).text()) ?? ""
        return text.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && !$0.hasPrefix("---") }
            .map { ListenUtterance(text: $0.trimmingCharacters(in: CharacterSet(charactersIn: "# ")), lang: "") }
    }

    func listenScript(markdown: String, noteLang: String) -> [ListenUtterance] {
        markdown.components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { ListenUtterance(text: $0, lang: "") }
    }

    func prepareListenConversation(path: String, key: String?) throws -> AIPlanBackend {
        throw AIFailure.notAvailable("This build of the core writes no conversations.")
    }

    func conversationScript(_ plan: AIPlanBackend, noteLang: String) -> [ListenUtterance] { [] }

    func pickVoice(lang: String, voices: [ListenVoice], chosen: String?, region: String) -> String? {
        Self.fallbackVoice(lang: lang, voices: voices, chosen: chosen)
    }

    func conversationVoices(lang: String, voices: [ListenVoice], region: String) -> [String] {
        Self.fallbackVoice(lang: lang, voices: voices, chosen: nil).map { [$0, $0] } ?? []
    }
}
