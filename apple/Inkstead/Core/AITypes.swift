// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// App-side types for the M5 AI API of the core (AUD-15 to AUD-17, AUD-20):
// the engine choice, summaries, questions, the consent sheet's plan and the
// AI log. Like AudioTypes.swift they mirror the UniFFI records under their
// own names, so the app builds the same way with the real core and with the
// stub. CoreAdapter+AI.swift converts; StubAI.swift fakes.

enum AIEngineKind: String, CaseIterable, Identifiable, Hashable {
    case local
    case system
    case openaiCompatible = "openai-compatible"
    case ownServer = "own-server"
    case off

    var id: String { rawValue }
    /// Text leaves the device.
    var isExternal: Bool { self == .openaiCompatible || self == .ownServer }
}

enum AIFeature: String, CaseIterable, Identifiable, Hashable {
    case summarize, ask, quiz, transcribe
    var id: String { rawValue }
}

enum AIConsentMode: String, CaseIterable, Identifiable, Hashable {
    case request, session, note
    var id: String { rawValue }
}

enum AISummaryFormat: String, CaseIterable, Identifiable, Hashable {
    case short
    case keyPoints = "key-points"
    case detailed
    case actionItems = "action-items"
    var id: String { rawValue }
}

enum AIScope: String, CaseIterable, Identifiable, Hashable {
    case note, folder, library
    var id: String { rawValue }
}

/// The engine settings as they sync, without the key.
struct AIEngineConfig: Equatable, Hashable {
    var engine: AIEngineKind = .off
    /// The connection name.
    var name = ""
    var baseURL = ""
    var model = ""
    /// Empty for OpenAI-compatible, `anthropic`, or a custom adapter.
    var adapter = ""
    /// The model reads pictures (AUD-24).
    var pictures = false
}

/// `ai.settings`, synced.
struct AISettingsValues: Equatable {
    var consent: AIConsentMode = .request
    var temperature: Float = 0.3
    var contextTokens: UInt32 = 8192
    var summaryFormat: AISummaryFormat = .keyPoints
    /// `source`, `nl`, `en` or `ar`.
    var summaryLanguage = "source"
    var showSourceRefs = true
    var askScope: AIScope = .note
    var askChunks: UInt32 = 8
    var saveChats = false
    var logContent = false
    var logDays: UInt32 = 90
    var privateLocal = true
}

struct AIExcludeRules: Equatable {
    var tags: [String] = ["private"]
    var folders: [String] = []
}

struct AIAdapterInfo: Equatable, Identifiable, Hashable {
    var name: String
    var label: String
    var custom: Bool
    var embeddings: Bool
    var id: String { name }
}

/// What an engine is, for the consent sheet.
struct AIEngineInfo: Equatable {
    var engine: String
    var name: String
    var baseURL: String
    var model: String
    /// Show the cloud icon.
    var external: Bool
    var contextTokens: UInt32
}

enum AISourceKind: String, Equatable {
    case note, handwriting, pdf, ocr, transcript, selection
}

enum AIAnchorKind: Equatable {
    case line, page, docPage, time, selection
}

/// Where a passage is; only the fields of its kind are set.
struct AIAnchor: Equatable {
    var kind: AIAnchorKind
    var line: UInt32 = 0
    var heading: String?
    var pageID: String?
    /// From 0.
    var page: UInt32 = 0
    var rect: CGRect?
    var recording: String?
    var atMs: Int64 = 0
    /// `Biology#Cells`, `Chapter3.pdf#page=4`.
    var link: String
}

/// A passage of a plan, or a source of an answer.
struct AIPassage: Equatable, Identifiable {
    var id: String
    /// The number the answer cites, from 1.
    var n: UInt32
    var path: String
    var kind: AISourceKind
    var anchor: AIAnchor
    var label: String
    var text: String
    var tokens: UInt32
    var included: Bool
}

enum AINotice: Equatable, Hashable {
    case shortText
    case keywordsOnly
    case excluded(UInt32)
    case inParts(UInt32)
    /// The engine reads text only, not the picture of the selection (AUD-24).
    case textOnly
}

struct AIExcludedItem: Equatable {
    var path: String
    var tag: String?
    var folder: String?
}

enum AIPartStyle: Equatable {
    case paragraph, heading, bullet, task
}

/// One line of an answer; `refs` are shown as small numbers after it.
struct AIPart: Equatable, Identifiable {
    var id = UUID()
    var text: String
    var style: AIPartStyle
    var refs: [UInt32]

    static func == (a: AIPart, b: AIPart) -> Bool {
        a.text == b.text && a.style == b.style && a.refs == b.refs
    }
}

enum AIFinish: Equatable {
    case done, stopped, interrupted
}

struct AIOutcome: Equatable {
    /// With valid source numbers, for copying.
    var text: String
    var parts: [AIPart]
    var sources: [AIPassage]
    var droppedRefs: UInt32 = 0
    /// "Not in your notes" (questions) or "No action items" (summaries).
    var notFound = false
    /// The answer cites no source.
    var noSource = false
    var finish: AIFinish = .done
    var tokensIn: UInt32 = 0
    var tokensOut: UInt32 = 0
    var engine: AIEngineInfo

    func source(_ n: UInt32) -> AIPassage? { sources.first { $0.n == n } }
}

struct AITurn: Equatable, Identifiable {
    var id = UUID()
    var question: String
    var outcome: AIOutcome

    static func == (a: AITurn, b: AITurn) -> Bool { a.question == b.question && a.outcome == b.outcome }
}

/// One line of the AI log.
struct AILogEntry: Equatable, Identifiable {
    var id = UUID()
    /// UTC, `2026-10-25T10:12:03Z`.
    var time: String
    var timeMs: Int64
    var connection: String
    var url: String
    /// `summarize`, `ask`, `quiz`, `transcribe`, `test`, `download`.
    var feature: String
    var tokensIn: UInt32?
    var tokensOut: UInt32?
    var audioSeconds: UInt32?
    var bytes: UInt64?
    var sources: [String]
    /// `200`, `401`, `incomplete`, `stopped`.
    var status: String
    var model: String?
    var content: String?

    var date: Date { Date(timeIntervalSince1970: Double(timeMs) / 1000) }
    var isComplete: Bool { status.hasPrefix("2") }

    static func == (a: AILogEntry, b: AILogEntry) -> Bool {
        a.time == b.time && a.connection == b.connection && a.feature == b.feature && a.status == b.status
            && a.sources == b.sources && a.tokensIn == b.tokensIn && a.tokensOut == b.tokensOut
    }
}

/// A local model from the signed model list (AUD-15): `llm` answers,
/// `embed` gives the vectors for search by meaning.
struct AILocalModel: Identifiable, Equatable, Hashable {
    var id: String
    var kind: String
    /// `small`, `standard` or `large` for answer models.
    var modelClass: String
    var version: String
    /// Download size in bytes.
    var size: UInt64
    var license: String
    var installed: Bool
    /// In the model list, so it can be downloaded.
    var downloadable: Bool
    var fits: Bool
    /// The catalog default for this device.
    var recommended: Bool
    var newerVersion: String?

    var isEmbedding: Bool { kind == "embed" }
}

/// What loading the local models did. `runtime` is false when the core
/// has no llama.cpp built in.
struct AILocalStatus: Equatable {
    var runtime = false
    var chat: String?
    var embed: String?
    var error: String?
}

/// Why an AI call failed, with the core's readable detail.
enum AIFailure: Error, Equatable {
    case notAvailable(String)
    case http(status: UInt16, detail: String)
    case network(String)
    case blocked(String)
    case noConsent
    case noText(String)
    case other(String)

    var detail: String {
        switch self {
        case .notAvailable(let d), .network(let d), .blocked(let d), .noText(let d), .other(let d): d
        case .http(let status, let d): "HTTP \(status): \(d)"
        case .noConsent: ""
        }
    }
}

/// The answer on the consent sheet.
enum AIDecision {
    case send, cancel
}

/// A prepared request: what the consent sheet shows. `run` on the service
/// sends it.
protocol AIPlanBackend: AnyObject {
    var engine: AIEngineInfo { get }
    var needsConsent: Bool { get }
    var passages: [AIPassage] { get }
    var notices: [AINotice] { get }
    var excluded: [AIExcludedItem] { get }
    /// The text that will be sent.
    var preview: String { get }
    var tokensToSend: UInt32 { get }
    func setIncluded(_ id: String, _ included: Bool)
}

/// A chat; earlier questions are the context of a follow-up.
protocol AIChatBackend: AnyObject {
    var turns: [AITurn] { get }
    func clear()
}

/// "Stop".
protocol AICancelToken: AnyObject {
    func cancel()
}

/// The AI features of one library on this device. Blocking calls are
/// marked; call them off the main thread.
protocol AIService: AISwitchService, AIViewsService, AICardsService, AIAskService, AIListenService {
    var settings: AISettingsValues { get }
    func setSettings(_ settings: AISettingsValues) throws
    /// A feature's engine, or the shared one for `nil`.
    func engineConfig(_ feature: AIFeature?) -> AIEngineConfig
    func setEngineConfig(_ feature: AIFeature?, _ config: AIEngineConfig?) throws
    func adapters() -> [AIAdapterInfo]
    var excludeRules: AIExcludeRules { get }
    func setExcludeRules(_ rules: AIExcludeRules) throws
    func setExternalAllowed(_ allowed: Bool)
    var localAvailable: Bool { get }
    func appBackgrounded()
    /// Where the key of `config` lives in the Keychain.
    func keyID(_ config: AIEngineConfig) -> String

    /// Blocking.
    func testConnection(_ config: AIEngineConfig, key: String?) throws -> String
    func prepareSummary(path: String, pages: ClosedRange<UInt32>?, format: AISummaryFormat?, key: String?) throws
        -> AIPlanBackend
    func prepareSummary(path: String, selection: String, format: AISummaryFormat?, key: String?) throws -> AIPlanBackend
    func newChat() -> AIChatBackend
    /// Blocking: updates the question index of the scope.
    func prepareAsk(chat: AIChatBackend, question: String, scope: AIScope, path: String, key: String?) throws
        -> AIPlanBackend
    func newCancel() -> AICancelToken
    /// Blocking. `onText` is called on the calling thread as text arrives.
    func run(
        _ plan: AIPlanBackend, decision: AIDecision, cancel: AICancelToken,
        onText: @escaping (String) -> Void, onPhase: @escaping (UInt32, UInt32) -> Void
    ) throws -> AIOutcome
    func summaryMarkdown(_ plan: AIPlanBackend, title: String, links: Bool) -> String?
    func insertSummary(_ plan: AIPlanBackend, notePath: String, title: String) throws
    func summaryNote(_ plan: AIPlanBackend, sourcePath: String, title: String) throws -> String
    func saveChat(_ chat: AIChatBackend, title: String, notFound: String) throws -> String

    func logEntries() throws -> [AILogEntry]
    func clearLog() throws

    /// Local models, downloaded from the signed model list into app data
    /// (never bundled). `ramBytes` is the device's memory.
    func localModels(ramBytes: UInt64) -> [AILocalModel]
    /// Blocking: fetches the model list.
    func refreshModelList() throws
    /// Blocking: downloads, checks and installs a model.
    func downloadLocalModel(_ id: String, ramBytes: UInt64) throws
    func localModelDownload(_ id: String) -> InkModelDownload?
    func stopLocalModelDownload(_ id: String)
    func deleteLocalModel(_ id: String) throws
    /// Blocking: loads the installed models into llama.cpp; a model that
    /// is loaded already stays.
    func loadLocalModels(ramBytes: UInt64) -> AILocalStatus
    /// Blocking: the question index and, with an embedding model, its
    /// vectors.
    func updateIndex() throws
}

/// A library backend that has the AI features.
protocol AILibraryBackend: AnyObject {
    var ai: AIService { get }
}

/// The AI of a library; none in safe mode (PLT-14), where the AI isn't
/// loaded after crashes at launch.
func libraryAI(_ backend: Any?) -> AIService? {
    guard !SafeMode.active else { return nil }
    return (backend as? AILibraryBackend)?.ai
}
