// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// AUD-25 (design f5-m12 "Recording: Ask", "Ask during the recording"): while a notebook records, Ask in the recording
// card asks about what was said so far. The core reads its live transcript and the note (`prepareAskLive`); the
// answer names the moment it refers to ("at 8:12"). Without a live transcript the core says so, and the panel offers
// to turn it on. All questions are one chat, so a follow-up knows the earlier ones.

/// The words of the panel. Pure, for the tests.
enum AskRecordingText {
    /// "at 8:12".
    static func moment(_ ms: UInt64) -> String {
        AIL10n.format("at %@", AudioTime.clock(ms))
    }

    /// The core's "the live transcript is off" answer: the panel offers to turn it on.
    static func needsLiveTranscript(_ message: String) -> Bool {
        let m = message.lowercased()
        return m.contains("live transcript is off") || m.contains("turn it on to ask")
    }

    /// "From the transcript so far · on this device", or the engine it goes to.
    static func footer(external: Bool, engine: String) -> String {
        external
            ? AIL10n.format("From the transcript so far · sent to %@", engine)
            : AIL10n.tr("From the transcript so far · on this device")
    }
}

@MainActor
@Observable
final class AskRecordingModel: Identifiable {
    struct Entry: Identifiable, Equatable {
        let id = UUID()
        var question: String
        var answer: String
        var atMs: UInt64?
    }

    let service: AIService
    let notePath: String
    /// The recording the answers' moments belong to.
    let recording: String
    /// The recording's id: its questions are kept with it.
    let recordingID: String
    /// An encrypted or locked notebook: its questions are kept in memory only.
    let isPrivate: Bool
    var question = ""
    var entries: [Entry] = []
    var running = false
    var failure: String?
    var offersLiveTranscript = false
    var external = false
    var engineName = ""
    var consentPlan: AIPlanBackend?
    @ObservationIgnored private let chat: AIChatBackend
    @ObservationIgnored private var pendingPlan: AIPlanBackend?
    @ObservationIgnored private var cancel: AICancelToken?

    init(service: AIService, notePath: String, recording: String, recordingID: String, isPrivate: Bool = false) {
        self.service = service
        self.notePath = notePath
        self.recording = recording
        self.recordingID = recordingID
        self.isPrivate = isPrivate
        chat = service.newChat()
    }

    func ask() async {
        let text = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !running else { return }
        question = ""
        failure = nil
        offersLiveTranscript = false
        running = true
        entries.append(Entry(question: text, answer: "", atMs: nil))
        let service = service, chat = chat, path = notePath, recording = recording, key = AIWork.key(service, .ask)
        do {
            let plan = try await AIWork.run {
                try service.prepareAskLive(chat: chat, notePath: path, recording: recording, question: text, key: key)
            }
            external = plan.engine.external
            engineName = plan.engine.name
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
        running = false
        if entries.last?.answer.isEmpty == true { entries.removeLast() }
    }

    private func send(_ plan: AIPlanBackend) async {
        let token = service.newCancel()
        cancel = token
        let service = service
        do {
            let result = try await AIWork.run { () -> (AIOutcome, UInt64?) in
                let outcome = try service.run(plan, decision: .send, cancel: token, onText: { _ in }, onPhase: { _, _ in })
                return (outcome, service.answerTime(plan))
            }
            if let last = entries.indices.last {
                entries[last].answer = result.0.notFound ? AIL10n.tr("Not in what was said so far.") : result.0.text
                entries[last].atMs = result.1
            }
            running = false
            PendingRecordingQuestions.record(recordingID: recordingID, notebookPath: notePath, questions: entries
                .filter { !$0.answer.isEmpty }
                .map { PendingRecordingQuestions.Question(question: $0.question, answer: $0.answer, atMs: $0.atMs) },
                private: isPrivate)
        } catch {
            fail(AIWork.message(error))
        }
    }

    private func fail(_ message: String) {
        running = false
        if entries.last?.answer.isEmpty == true { entries.removeLast() }
        offersLiveTranscript = AskRecordingText.needsLiveTranscript(message)
        failure = message
    }

    /// The live transcript on (Settings › Speech), then the question can be asked again.
    func turnOnLiveTranscript() {
        SpeechSettings.shared.liveTranscript = true
        offersLiveTranscript = false
        failure = AIL10n.tr("The live transcript is on. Ask again in a few seconds.")
    }

    func stop() {
        cancel?.cancel()
    }
}

/// "Ask during the recording": the questions and answers so far, and the field.
struct AskRecordingPanel: View {
    @Bindable var model: AskRecordingModel
    let onClose: () -> Void
    /// After Stop: play the recording from a moment.
    var onPlay: ((UInt64) -> Void)? = nil

    @Environment(\.inkColors) private var colors
    @FocusState private var focused: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                        ForEach(model.entries) { entry in
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                                Text(verbatim: entry.question)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(colors.onSurface)
                                if entry.answer.isEmpty {
                                    ProgressView()
                                } else {
                                    Text(verbatim: entry.answer)
                                        .foregroundStyle(colors.onSurface)
                                        .fixedSize(horizontal: false, vertical: true)
                                        .textSelection(.enabled)
                                }
                                if let ms = entry.atMs {
                                    // While recording, a label; after Stop, a link that plays from there.
                                    if let onPlay, !RecordingController.shared.isRecording {
                                        InkTapArea { onPlay(ms) } label: { moment(ms) }
                                            .accessibilityAddTraits(.isLink)
                                            .accessibilityIdentifier("askRec.moment")
                                    } else {
                                        moment(ms)
                                    }
                                }
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("askRec.entry")
                        }
                        if let failure = model.failure {
                            Text(verbatim: failure).font(.footnote).foregroundStyle(colors.danger)
                                .accessibilityIdentifier("askRec.failure")
                            if model.offersLiveTranscript {
                                InkButton(Text(ai: "Turn on live transcript"), variant: .secondary) { model.turnOnLiveTranscript() }
                                    .accessibilityIdentifier("askRec.turnOnLive")
                            }
                        }
                    }
                    .padding(Tokens.Spacing.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Divider().overlay(colors.outline)
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    Text(verbatim: AskRecordingText.footer(external: model.external, engine: model.engineName))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("askRec.footer")
                    // At the accessibility sizes the one-line field cut its words off: the label shows above it, where
                    // it wraps, and the field stays empty until typed in (M12h).
                    InkTextField(Text(ai: "Ask about what was said"), text: $model.question,
                                 prompt: typeSize.isAccessibilitySize ? Text(verbatim: "") : nil,
                                 labelHidden: !typeSize.isAccessibilitySize)
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit { Task { await model.ask() } }
                        .disabled(model.running)
                        .accessibilityIdentifier("askRec.field")
                }
                .padding(Tokens.Spacing.s4)
            }
            .background(colors.surface)
            .navigationTitle(Text(ai: "Ask during the recording"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(action: { model.stop(); onClose() }) { Text(ai: "Close") }
                        .accessibilityIdentifier("askRec.close")
                        .largeToolbarLabel(Text(ai: "Close"))
                }
            }
            .onAppear { focused = true }
        }
        .accessibilityIdentifier("askRec.panel")
        .sheet(isPresented: Binding(get: { model.consentPlan != nil }, set: { if !$0, model.consentPlan != nil { model.decline() } })) {
            if let plan = model.consentPlan {
                AIConsentSheet(plan: plan, localAvailable: model.service.localAvailable,
                               onSend: { Task { await model.approve() } }, onLocal: { model.decline() },
                               onCancel: { model.decline() })
                    .inkThemed()
            }
        }
        .inkSheetDetents()
        .inkThemed()
    }

    private func moment(_ ms: UInt64) -> some View {
        Text(verbatim: AskRecordingText.moment(ms))
            .font(.caption.monospacedDigit())
            .foregroundStyle(colors.accent)
            .padding(.horizontal, Tokens.Spacing.s2)
            .padding(.vertical, 2)
            .background(Capsule().fill(colors.accentContainer))
            .frame(minHeight: Tokens.Size.hitTarget)
    }
}

/// AUD-25: the questions asked during a recording, kept until its transcript is made and then written into the
/// transcript (`saveRecordingQuestions`, a `NOTE Questions` block in the `.vtt`).
///
/// Privacy: the questions can tell what a notebook holds. For a notebook that is not encrypted they wait in a small
/// file of this device (the app's own Application Support, Data Protection `.complete`, excluded from backups), so a
/// quit or a crash loses nothing, and the file is deleted as soon as they are written. For an encrypted or locked
/// notebook they stay in memory only: if the app quits before the transcript is made they are lost, which is the
/// price of leaving nothing readable behind.
enum PendingRecordingQuestions {
    struct Question: Codable, Equatable {
        var question: String
        var answer: String
        var atMs: UInt64?
    }

    struct Pending: Codable, Equatable {
        var notebookPath: String
        var recordingID: String
        /// The recording's audio file, once it is saved (Stop).
        var audioPath: String?
        var questions: [Question]
        /// An encrypted or locked notebook's: in memory only, never on disk.
        var inMemoryOnly = false
    }

    /// Where the files go; tests point it elsewhere.
    nonisolated(unsafe) static var folder =
        URL.applicationSupportDirectory.appendingPathComponent("PendingRecordingQuestions", isDirectory: true)
    /// The encrypted notebooks' questions.
    nonisolated(unsafe) private static var memory: [String: Pending] = [:]

    /// `Lab.ink/audio/r_X.m4a` → `Lab.ink/audio/r_X.vtt` (the core's sidecar next to the audio).
    static func transcriptPath(ofAudio path: String) -> String {
        let ns = path as NSString
        return (ns.deletingPathExtension as NSString).appendingPathExtension("vtt") ?? path + ".vtt"
    }

    /// Whether `pending` is the recording a finished transcript job was for.
    static func matches(_ pending: Pending, audioPath: String) -> Bool {
        guard let own = pending.audioPath else { return false }
        return own == audioPath || own.hasSuffix("/" + audioPath) || audioPath.hasSuffix("/" + own)
    }

    static func file(_ recordingID: String) -> URL {
        let safe = recordingID.replacingOccurrences(of: "/", with: "_")
        return folder.appendingPathComponent(safe + ".json")
    }

    static func load(_ recordingID: String) -> Pending? {
        if let kept = memory[recordingID] { return kept }
        guard let data = try? Data(contentsOf: file(recordingID)) else { return nil }
        return try? JSONDecoder().decode(Pending.self, from: data)
    }

    static func all() -> [Pending] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        let onDisk = files.filter { $0.pathExtension == "json" }.compactMap {
            (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(Pending.self, from: $0) }
        }
        return Array(memory.values) + onDisk
    }

    private static func store(_ pending: Pending) {
        if pending.inMemoryOnly {
            memory[pending.recordingID] = pending
            return
        }
        var dir = folder
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                                 attributes: [.protectionKey: FileProtectionType.complete])
        var keepOut = URLResourceValues()
        keepOut.isExcludedFromBackup = true
        try? dir.setResourceValues(keepOut)
        guard let data = try? JSONEncoder().encode(pending) else { return }
        var url = file(pending.recordingID)
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
        try? url.setResourceValues(keepOut)
    }

    static func remove(_ recordingID: String) {
        memory[recordingID] = nil
        try? FileManager.default.removeItem(at: file(recordingID))
    }

    /// The session's questions so far, after each answer. `private` for an encrypted or locked notebook.
    static func record(recordingID: String, notebookPath: String, questions: [Question], private isPrivate: Bool = false) {
        guard !questions.isEmpty else { return }
        var pending = load(recordingID)
            ?? Pending(notebookPath: notebookPath, recordingID: recordingID, audioPath: nil, questions: [], inMemoryOnly: isPrivate)
        pending.questions = questions
        pending.inMemoryOnly = pending.inMemoryOnly || isPrivate
        store(pending)
    }

    /// Stop: the recording's audio file is known.
    static func recordingSaved(recordingID: String, audioPath: String) {
        guard var pending = load(recordingID) else { return }
        pending.audioPath = audioPath
        store(pending)
    }

    /// A transcript was made: its recording's questions go into it, after the ones it already keeps.
    static func transcriptMade(audioPath: String, service: AIService?) {
        guard let service else { return }
        transcriptMade(audioPath: audioPath, kept: service.recordingQuestions(transcriptPath:)) {
            try service.saveRecordingQuestions(transcriptPath: $0, $1)
        }
    }

    /// The same with the reading and writing given: for the tests.
    static func transcriptMade(audioPath: String, kept: (String) -> [AIRecordingQuestion],
                               save: (String, [AIRecordingQuestion]) throws -> Void) {
        for pending in all() where matches(pending, audioPath: audioPath) {
            write(pending, kept: kept, save: save)
        }
    }

    /// At launch: questions whose transcript exists by now (a job that ended while the app was away).
    static func flush(service: AIService?, library: LibraryBackend) {
        guard let service else { return }
        for pending in all() {
            guard let audio = pending.audioPath, (try? library.item(transcriptPath(ofAudio: audio))) != nil else { continue }
            write(pending, kept: service.recordingQuestions(transcriptPath:)) {
                try service.saveRecordingQuestions(transcriptPath: $0, $1)
            }
        }
    }

    private static func write(_ pending: Pending, kept: (String) -> [AIRecordingQuestion],
                              save: (String, [AIRecordingQuestion]) throws -> Void) {
        guard let audio = pending.audioPath else { return }
        let vtt = transcriptPath(ofAudio: audio)
        let before = kept(vtt)
        let new = pending.questions.map { AIRecordingQuestion(question: $0.question, answer: $0.answer, atMs: $0.atMs) }
            .filter { q in !before.contains { $0.question == q.question && $0.answer == q.answer } }
        do {
            try save(vtt, before + new)
            // Written: nothing readable stays behind.
            remove(pending.recordingID)
        } catch {
            // Kept for the next try.
        }
    }
}
