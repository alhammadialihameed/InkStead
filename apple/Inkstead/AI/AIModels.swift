// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import UIKit

/// Runs a blocking core call off the main thread.
enum AIWork {
    static func run<T>(_ body: @escaping () throws -> T) async throws -> T {
        try await Task.detached(priority: .userInitiated) { try body() }.value
    }

    static func message(_ error: Error) -> String {
        if let reason = externalOffReason(error, AIManaged.restriction) { return reason }
        return (error as? AIFailure)?.message ?? error.userMessage
    }

    /// Why an external engine was refused, when that is this start's argument: it would look like a fault otherwise.
    /// The text is the core's own for that refusal; other refusals keep theirs.
    static func externalOffReason(_ error: Error, _ restriction: AIManaged.Restriction) -> String? {
        guard restriction == .argument, case .blocked(let detail)? = error as? AIFailure,
              detail == "external engines are turned off on this device" else { return nil }
        return restriction.text
    }

    /// This device's memory, for the local model list.
    static var ramBytes: UInt64 { ProcessInfo.processInfo.physicalMemory }

    /// Loads the installed local models and brings the question index and
    /// its vectors up to date, in the background. Without llama.cpp in the
    /// core this only reads what is installed.
    static func prepareLocal(_ service: AIService) {
        let ram = ramBytes
        Task.detached(priority: .utility) {
            let status = service.loadLocalModels(ramBytes: ram)
            if status.embed != nil { try? service.updateIndex() }
        }
    }

    /// The key of the engine `feature` uses, from the Keychain.
    static func key(_ service: AIService, _ feature: AIFeature) -> String? {
        AIKeyStore.key(for: service.keyID(service.engineConfig(feature)))
    }
}

/// Where "Insert" puts a summary in a Markdown note: after the front matter
/// and a first `# Title` line, as the core does (UTF-16 offset).
enum AIInsert {
    static func offset(in text: String) -> Int {
        let ns = text as NSString
        var offset = 0
        var lines: [String] = []
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines, .substringNotRequired]) {
            _, _, enclosing, _ in
            lines.append(ns.substring(with: enclosing))
        }
        var i = 0
        if let first = lines.first, first.trimmingCharacters(in: .newlines) == "---" {
            offset += (first as NSString).length
            i = 1
            while i < lines.count {
                let line = lines[i]
                offset += (line as NSString).length
                i += 1
                let t = line.trimmingCharacters(in: .newlines)
                if t == "---" || t == "..." { break }
            }
        }
        if i < lines.count, lines[i].hasPrefix("# ") {
            offset += (lines[i] as NSString).length
        }
        return offset
    }

    /// The block to insert at `offset` of `text`.
    static func block(_ markdown: String, in text: String, at offset: Int) -> String {
        let ns = text as NSString
        var block = ""
        if offset > 0 {
            let before = ns.substring(to: offset)
            if !before.hasSuffix("\n") { block += "\n" }
            block += "\n"
        }
        return block + markdown.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n"
    }

    /// The UTF-16 range of line `line` (from 0) of `text`.
    static func range(ofLine line: Int, in text: String) -> NSRange? {
        let ns = text as NSString
        var current = 0
        var found: NSRange?
        ns.enumerateSubstrings(in: NSRange(location: 0, length: ns.length), options: [.byLines, .substringNotRequired]) {
            _, range, _, stop in
            if current == line {
                found = range
                stop.pointee = true
            }
            current += 1
        }
        return found
    }
}

/// "Summarize" (AUD-16): prepares the plan, asks for consent when the
/// engine is external, streams the answer and inserts it.
@Observable
final class AISummaryModel {
    enum Stage: Equatable {
        case idle, preparing, consent, running, done
        case failed(String)
    }

    let service: AIService
    let path: String
    let selection: String?
    let pages: ClosedRange<UInt32>?
    var format: AISummaryFormat
    var stage: Stage = .idle
    var streamed = ""
    var outcome: AIOutcome?
    var notices: [AINotice] = []
    var engine: AIEngineInfo?
    var partsDone: UInt32 = 0
    var partsTotal: UInt32 = 0
    /// The last failure came from an external engine: offer "Try locally?".
    var failedExternally = false
    @ObservationIgnored private(set) var plan: AIPlanBackend?
    @ObservationIgnored private var cancel: AICancelToken?

    init(service: AIService, path: String, selection: String? = nil, pages: ClosedRange<UInt32>? = nil) {
        self.service = service
        self.path = path
        self.selection = selection
        self.pages = pages
        format = service.settings.summaryFormat
    }

    var engineConfig: AIEngineConfig { service.engineConfig(.summarize) }
    var isMarkdownNote: Bool { path.lowercased().hasSuffix(".md") }
    var isConsentShown: Bool { stage == .consent }

    @MainActor
    func start() async {
        stage = .preparing
        streamed = ""
        outcome = nil
        partsDone = 0
        partsTotal = 0
        failedExternally = false
        let service = service, path = path, selection = selection, pages = pages, format = format
        let key = AIWork.key(service, .summarize)
        do {
            let plan = try await AIWork.run { () throws -> AIPlanBackend in
                if let selection {
                    return try service.prepareSummary(path: path, selection: selection, format: format, key: key)
                }
                return try service.prepareSummary(path: path, pages: pages, format: format, key: key)
            }
            self.plan = plan
            notices = plan.notices
            engine = plan.engine
            if plan.needsConsent {
                stage = .consent
            } else {
                await send()
            }
        } catch {
            stage = .failed(AIWork.message(error))
        }
    }

    /// "Send" on the consent sheet, or the run of a local engine.
    @MainActor
    func send() async {
        guard let plan else { return }
        stage = .running
        streamed = ""
        let token = service.newCancel()
        cancel = token
        let service = service
        do {
            let result = try await AIWork.run {
                try service.run(
                    plan, decision: .send, cancel: token,
                    onText: { text in DispatchQueue.main.async { self.streamed += text } },
                    onPhase: { done, total in
                        DispatchQueue.main.async {
                            self.partsDone = done
                            self.partsTotal = total
                        }
                    }
                )
            }
            outcome = result
            stage = .done
        } catch {
            failedExternally = plan.engine.external
            stage = .failed(AIWork.message(error))
        }
    }

    /// "Cancel" on the consent sheet: nothing is sent.
    @MainActor
    func decline() {
        if let plan {
            let token = service.newCancel()
            _ = try? service.run(plan, decision: .cancel, cancel: token, onText: { _ in }, onPhase: { _, _ in })
        }
        stage = .idle
    }

    func stop() {
        cancel?.cancel()
    }

    func markdown(title: String) -> String? {
        guard let plan else { return nil }
        return service.summaryMarkdown(plan, title: title, links: service.settings.showSourceRefs)
    }

    /// "Insert as new note"; returns the new note's path.
    func insertAsNote(title: String) throws -> String {
        guard let plan else { throw AIFailure.other(AIL10n.tr("Nothing to insert yet")) }
        return try service.summaryNote(plan, sourcePath: path, title: title)
    }

    /// "Insert" into a note that is not open in an editor.
    func insert(title: String) throws {
        guard let plan else { throw AIFailure.other(AIL10n.tr("Nothing to insert yet")) }
        try service.insertSummary(plan, notePath: path, title: title)
    }
}

/// "Ask" (AUD-17): a chat about one note, a folder or the library.
@Observable
final class AIAskModel {
    struct Entry: Identifiable {
        let id = UUID()
        var question: String
        var streamed = ""
        var outcome: AIOutcome?
        var failure: String?
        var running = false
        var external = false
    }

    let service: AIService
    /// The note the chat was opened from, if any.
    let notePath: String?
    let folderPath: String
    var scope: AIScope
    var entries: [Entry] = []
    var question = ""
    var notices: [AINotice] = []
    var consentPlan: AIPlanBackend?
    var busy = false
    var savedPath: String?
    var errorMessage: String?
    @ObservationIgnored private(set) var chat: AIChatBackend
    @ObservationIgnored private var cancel: AICancelToken?
    @ObservationIgnored private var pendingPlan: AIPlanBackend?

    /// `chat` and `entries` carry on a chat started elsewhere: "Continue in Ask" from the card beside a
    /// selection (AUD-24 step 3) opens with its question and answer, and a follow-up keeps them as context.
    init(service: AIService, notePath: String?, folderPath: String, scope: AIScope? = nil,
         chat: AIChatBackend? = nil, entries: [Entry] = []) {
        self.service = service
        self.notePath = notePath
        self.folderPath = folderPath
        let wanted = scope ?? service.settings.askScope
        self.scope = (wanted == .note && notePath == nil) ? .folder : wanted
        self.chat = chat ?? service.newChat()
        self.entries = entries
    }

    var engineConfig: AIEngineConfig { service.engineConfig(.ask) }
    @ObservationIgnored var homeLibrary: LibraryBackend?
    var scopes: [AIScope] {
        if homeLibrary != nil { return [.library] }
        return notePath == nil ? [.folder, .library] : AIScope.allCases
    }

    // Local models can include private material by preference. The library home promises
    // a narrower scope, so check the actual plan before displaying consent or streaming text.
    private func permits(_ plan: AIPlanBackend) async -> Bool {
        guard let library = homeLibrary else { return true }
        let service = service
        let paths = Set(plan.passages.map(\.path))
        return await Task.detached(priority: .userInitiated) {
            guard service.aiState.shows(.ask), let privacy = try? AIHomePrivacy.read(library, service: service) else { return false }
            return paths.allSatisfy { path in
                guard privacy.allows(path), let entry = try? library.item(path) else { return false }
                return privacy.allows(entry)
            }
        }.value
    }

    private var scopePath: String {
        switch scope {
        case .note: notePath ?? ""
        case .folder: folderPath
        case .library: ""
        }
    }

    @MainActor
    func ask() async {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !busy else { return }
        question = ""
        busy = true
        entries.append(Entry(question: text, running: true))
        let service = service, chat = chat, scope = scope, path = scopePath
        let key = AIWork.key(service, .ask)
        do {
            let plan = try await AIWork.run {
                try service.prepareAsk(chat: chat, question: text, scope: scope, path: path, key: key)
            }
            guard await permits(plan) else {
                finishLast(failure: LumenAIStrings.tr("No notes are available for this action."))
                return
            }
            notices = plan.notices
            if plan.needsConsent {
                pendingPlan = plan
                consentPlan = plan
            } else {
                await send(plan)
            }
        } catch {
            finishLast(failure: AIWork.message(error))
        }
    }

    /// "Send" on the consent sheet.
    @MainActor
    func approve() async {
        consentPlan = nil
        guard let plan = pendingPlan else { return }
        pendingPlan = nil
        guard await permits(plan) else {
            finishLast(failure: LumenAIStrings.tr("No notes are available for this action."))
            return
        }
        await send(plan)
    }

    /// "Cancel" on the consent sheet: nothing is sent.
    @MainActor
    func decline() {
        consentPlan = nil
        pendingPlan = nil
        if !entries.isEmpty { entries.removeLast() }
        busy = false
    }

    @MainActor
    private func send(_ plan: AIPlanBackend) async {
        let token = service.newCancel()
        cancel = token
        let index = entries.count - 1
        if index >= 0 { entries[index].external = plan.engine.external }
        let service = service
        do {
            let outcome = try await AIWork.run {
                try service.run(
                    plan, decision: .send, cancel: token,
                    onText: { text in
                        DispatchQueue.main.async {
                            if index >= 0, index < self.entries.count { self.entries[index].streamed += text }
                        }
                    },
                    onPhase: { _, _ in }
                )
            }
            if index >= 0, index < entries.count {
                entries[index].outcome = outcome
                entries[index].running = false
            }
            busy = false
            if service.settings.saveChats { savedPath = try? service.saveChat(chat, title: chatTitle, notFound: AIL10n.tr("Not in your notes.")) }
        } catch {
            finishLast(failure: AIWork.message(error))
        }
    }

    @MainActor
    private func finishLast(failure: String) {
        if let last = entries.indices.last {
            entries[last].failure = failure
            entries[last].running = false
        }
        busy = false
    }

    func stop() {
        cancel?.cancel()
    }

    /// "New chat".
    @MainActor
    func newChat() {
        chat.clear()
        entries.removeAll()
        notices = []
        savedPath = nil
    }

    var chatTitle: String {
        let first = entries.first?.question ?? AIL10n.tr("Chat")
        return String(first.prefix(60))
    }

    /// "Save as note".
    @MainActor
    func save() {
        do {
            savedPath = try service.saveChat(chat, title: chatTitle, notFound: AIL10n.tr("Not in your notes."))
        } catch {
            errorMessage = AIWork.message(error)
        }
    }
}

/// Ends consent "per session" when the app goes to the background
/// (AUD-20), for every library's assistant that was used.
enum AIBackgroundWatcher {
    private static var services: [ObjectIdentifier: AIService] = [:]
    private static var token: NSObjectProtocol?

    static func watch(_ service: AIService) {
        services[ObjectIdentifier(service)] = service
        guard token == nil else { return }
        token = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { _ in
            for service in services.values { service.appBackgrounded() }
        }
    }
}
