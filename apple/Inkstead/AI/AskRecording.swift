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

    init(service: AIService, notePath: String, recording: String) {
        self.service = service
        self.notePath = notePath
        self.recording = recording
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

    @Environment(\.inkColors) private var colors
    @FocusState private var focused: Bool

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
                                    Text(verbatim: AskRecordingText.moment(ms))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(colors.accent)
                                        .padding(.horizontal, Tokens.Spacing.s2)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(colors.accentContainer))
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
                    InkTextField(Text(ai: "Ask about what was said"), text: $model.question, labelHidden: true)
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
        .presentationDetents([.medium, .large])
        .inkThemed()
    }
}
