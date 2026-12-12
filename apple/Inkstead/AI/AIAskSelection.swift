// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// AUD-24 on iPad and iPhone (flow 14, `f14_ask_about_the_selection`, `f14_ask_the_answer`): Ask in the
// lasso bar opens the Ask card. On iPad it is a popover pointing at the selection (A14-1; at the selection
// bar when the selection is off screen), on iPhone (and in compact windows) a sheet. The core makes the plan from the selection's recognized text and its
// picture; the answer streams into the card; Put on page leaves it on the page as a blue sticky note;
// Continue in Ask opens the full chat with the same question and answer.

extension AIAskSuggestion {
    /// The chip's name (S3: the screen's copy).
    var label: String {
        switch self {
        case .explain: AIL10n.tr("Explain")
        case .check: AIL10n.tr("Check my working")
        case .summarize: AIL10n.tr("Summarize")
        }
    }

    /// The question sent, in the app's language, so the answer comes in it too.
    var localizedQuestion: String { AIL10n.tr(question) }

    static func from(label: String) -> AIAskSuggestion? {
        allCases.first { $0.label == label }
    }
}

/// The card's words that depend on its state. Pure, for the tests.
enum AIAskCardText {
    /// The longest piece of the selection the reads line quotes.
    static let readsLimit = 80

    /// "Reads: T = 2π √(L / g), L = 0.80 m · on this device": the recognized text on one line.
    static func reads(_ text: String, external: Bool, reading: Bool) -> String {
        if reading { return AIL10n.tr("Reading the selection…") }
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")
        if line.isEmpty {
            // AUD-24 edge case: a drawing, with an engine that reads text only.
            return AIL10n.tr("There is no text to read in this selection. An engine that reads pictures can answer about drawings.")
        }
        let quoted = line.count > readsLimit ? String(line.prefix(readsLimit - 1)) + "…" : line
        return external
            ? AIL10n.format("Reads: %@ · sent to your engine after you agree", quoted)
            : AIL10n.format("Reads: %@ · on this device", quoted)
    }

    /// The line under an answer.
    static func answered(external: Bool) -> String {
        external ? AIL10n.tr("Answered by your external engine") : AIL10n.tr("Answered on this device")
    }

    /// The answer as the sticky note gets it: without the source numbers, which point nowhere on paper.
    static func plain(_ answer: String) -> String {
        answer.replacingOccurrences(of: #"\s?\[\d+(?:,\s?\d+)*\]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// Where the iPad popover points (A14-1): at the selection on the page, or at the selection bar when the
/// selection is off screen or has no frame. Pure, for the tests.
enum AIAskAnchor {
    /// The least of the selection that must be on screen to point at it.
    static let minimumVisible: CGFloat = 8

    /// The part of `selection` (window points) inside `window`, in the coordinates of the bar the popover hangs
    /// from (`bar`, window points); nil to fall back to the bar.
    static func rect(selection: CGRect?, window: CGRect, bar: CGRect) -> CGRect? {
        guard let selection, !selection.isNull, !selection.isEmpty, !window.isEmpty else { return nil }
        let visible = selection.intersection(window)
        guard !visible.isNull, visible.width >= minimumVisible, visible.height >= minimumVisible else { return nil }
        return visible.offsetBy(dx: -bar.minX, dy: -bar.minY)
    }
}

/// One question about a selection: reading it, the plan (with the consent sheet for an external
/// engine), the streaming answer and Stop.
@Observable
final class AIAskSelectionModel: Identifiable {
    let service: AIService
    let notePath: String
    var selectionText = ""
    var reading = true
    var question = ""
    /// The question asked, the card's title once there is an answer.
    var asked: String?
    var streamed = ""
    var outcome: AIOutcome?
    var failure: String?
    var running = false
    var external = false
    var notices: [AINotice] = []
    var consentPlan: AIPlanBackend?
    @ObservationIgnored private(set) var picture: Data?
    @ObservationIgnored let chat: AIChatBackend
    @ObservationIgnored private var cancel: AICancelToken?
    @ObservationIgnored private var pendingPlan: AIPlanBackend?

    init(service: AIService, notePath: String) {
        self.service = service
        self.notePath = notePath
        chat = service.newChat()
        external = service.engineConfig(.ask).engine.isExternal
    }

    /// The selection, once it is read.
    func load(text: String, picture: Data?) {
        selectionText = text
        self.picture = picture
        reading = false
    }

    var answer: String {
        if let outcome { return outcome.notFound ? AIL10n.tr("Not in your notes.") : outcome.text }
        return streamed
    }

    var hasAnswer: Bool { outcome != nil && failure == nil }

    var readsLine: String {
        if hasAnswer || running { return AIAskCardText.answered(external: external) }
        return AIAskCardText.reads(selectionText, external: external, reading: reading)
    }

    /// The first source of the answer: "1 · Pendulum lab, p. 2".
    var sourceLine: String? {
        guard let first = outcome?.sources.first else { return nil }
        return "\(first.n) · \(first.label)"
    }

    @MainActor
    func ask(_ text: String, shownAs title: String? = nil) async {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !running, !reading else { return }
        self.question = ""
        asked = title ?? question
        streamed = ""
        outcome = nil
        failure = nil
        running = true
        let service = service, chat = chat, path = notePath, selection = selectionText, picture = picture
        let key = AIWork.key(service, .ask)
        do {
            let plan = try await AIWork.run {
                try service.prepareAskSelection(chat: chat, path: path, text: selection, picture: picture, question: question, key: key)
            }
            notices = plan.notices
            external = plan.engine.external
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

    /// "Send" on the consent sheet.
    @MainActor
    func approve() async {
        consentPlan = nil
        guard let plan = pendingPlan else { return }
        pendingPlan = nil
        await send(plan)
    }

    /// "Cancel" on the consent sheet: nothing is sent, the card is back at its question.
    @MainActor
    func decline() {
        consentPlan = nil
        pendingPlan = nil
        running = false
        asked = nil
    }

    @MainActor
    private func send(_ plan: AIPlanBackend) async {
        let token = service.newCancel()
        cancel = token
        let service = service
        do {
            let result = try await AIWork.run {
                try service.run(
                    plan, decision: .send, cancel: token,
                    onText: { text in DispatchQueue.main.async { self.streamed += text } },
                    onPhase: { _, _ in }
                )
            }
            outcome = result
            running = false
        } catch {
            fail(AIWork.message(error))
        }
    }

    @MainActor
    private func fail(_ message: String) {
        failure = message
        running = false
    }

    /// Stop ends the answer and nothing is kept.
    func stop() {
        cancel?.cancel()
    }

    /// The chat's first entry for "Continue in Ask".
    var continueEntries: [AIAskModel.Entry] {
        guard let asked, let outcome else { return [] }
        return [AIAskModel.Entry(question: asked, streamed: outcome.text, outcome: outcome, external: external)]
    }
}

/// The Ask card (ask-card.json, S3 copy, S4 Put on page filled): Close, the card, then Stop while the
/// answer streams or Continue in Ask after it.
struct AIAskSelectionCard: View {
    @Bindable var model: AIAskSelectionModel
    let onClose: () -> Void
    let onPutOnPage: (String) -> Void
    let onContinue: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                HStack {
                    Spacer()
                    InkIconButton(Text(ai: "Close"), systemImage: "xmark") {
                        model.stop()
                        onClose()
                    }
                    .accessibilityIdentifier("ai.askCard.close")
                }
                InkAskCard(
                    title: Text(verbatim: model.asked ?? AIL10n.tr("Ask about the selection")),
                    suggestions: AIAskSuggestion.allCases.map(\.label),
                    question: $model.question,
                    placeholder: Text(ai: "Ask about this…"),
                    sendLabel: Text(ai: "Send"),
                    reads: Text(verbatim: model.readsLine),
                    // A caret alone while the first words are on their way.
                    answer: model.running && model.answer.isEmpty ? "…" : model.answer,
                    isStreaming: model.running,
                    source: model.sourceLine.map { Text(verbatim: $0) },
                    primaryLabel: Text(ai: "Put on page"),
                    onSuggestion: { label in
                        guard let suggestion = AIAskSuggestion.from(label: label) else { return }
                        Task { await model.ask(suggestion.localizedQuestion, shownAs: suggestion.label) }
                    },
                    onSend: { Task { await model.ask(model.question) } },
                    onPrimary: { onPutOnPage(AIAskCardText.plain(model.answer)) }
                )
                .disabled(model.reading)
                .accessibilityIdentifier("ai.askCard")
                ForEach(model.notices, id: \.self) { notice in
                    let text = AINoticeText.text(notice, summary: false, hidePrivateCount: LumenFlags.shared.ai)
                    if !text.isEmpty { AIBanner(tone: .info, text: text) }
                }
                if let failure = model.failure {
                    AIBanner(tone: .danger, text: failure)
                }
                if model.running {
                    InkButton(Text(ai: "Stop"), variant: .secondary, action: model.stop)
                        .accessibilityIdentifier("ai.askCard.stop")
                } else if model.hasAnswer {
                    InkButton(Text(ai: "Continue in Ask"), variant: .quiet, action: onContinue)
                        .accessibilityIdentifier("ai.askCard.continue")
                }
            }
            .padding(Tokens.Spacing.s3)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(idealWidth: 380, maxWidth: 420)
        .background(colors.surface)
        .accessibilityLabel(Text(ai: "Ask about the selection"))
        .sheet(isPresented: Binding(get: { model.consentPlan != nil }, set: { if !$0, model.consentPlan != nil { model.decline() } })) {
            if let plan = model.consentPlan {
                AIConsentSheet(
                    plan: plan, localAvailable: model.service.localAvailable,
                    onSend: { Task { await model.approve() } },
                    onLocal: { model.decline() },
                    onCancel: { model.decline() }
                )
                .inkThemed()
            }
        }
        .task { AIBackgroundWatcher.watch(model.service) }
    }
}

extension NotebookEditorModel {
    /// What Ask sends about the selection: the recognized handwriting and any text boxes in it, and its
    /// picture for an engine that reads pictures (AUD-24 step 2).
    func selectionForAsk() async -> (text: String, picture: Data?) {
        let strokes = selectedStrokes
        var parts: [String] = []
        var png: Data?
        if let image = Self.snapshot(strokes) {
            png = image.pngData()
            let read = await Self.readText(image).trimmingCharacters(in: .whitespacesAndNewlines)
            if !read.isEmpty { parts.append(read) }
        }
        for id in canvasSelection.objects {
            if let object = canvas?.pageView.object(id), let md = object.string("md"), !md.isEmpty {
                parts.append(md)
            }
        }
        return (parts.joined(separator: "\n"), png)
    }

    /// The selection on screen and the window it is in, both in window points; nil when the page has no window.
    var selectionOnScreen: (selection: CGRect?, window: CGRect)? {
        guard let page = canvas?.pageView, let window = page.window else { return nil }
        return (page.selectionFrameInWindow, window.bounds)
    }

    /// Where the answer's note goes: beside the selection on the side away from the page edge, else
    /// under it (`f14_ask_the_answer_on_the_page`). Pure, for the tests.
    static func answerNoteOrigin(beside box: CGRect, page: CGSize, side: CGFloat, gap: CGFloat = 12) -> CGPoint {
        if box.maxX + gap + side <= page.width {
            return CGPoint(x: box.maxX + gap, y: max(0, box.minY))
        }
        let x = min(max(0, box.minX), max(0, page.width - side))
        return CGPoint(x: x, y: box.maxY + gap)
    }

    /// Put on page (AUD-24 step 3): the answer as a blue sticky note beside the selection, with Undo.
    func putAnswerOnPage(_ text: String, compact: Bool) {
        guard !text.isEmpty else { return }
        let side = StickyNote.side
        let box = selectionBounds ?? CGRect(origin: defaultInsertPoint, size: .zero)
        let origin = Self.answerNoteOrigin(beside: box, page: currentPage?.size ?? Units.a4, side: side)
        let json = InkObject.json(type: "sticky", rect: CGRect(origin: origin, size: CGSize(width: side, height: side)), extra: [
            "color": StickyNote.colors[2], "folded": false,
            "children": [["type": "text", "x": StickyNote.padding, "y": StickyNote.padding,
                          "w": side - 2 * StickyNote.padding, "md": text] as [String: Any]],
        ])
        clearSelection()
        guard let note = addObject(json, select: false) else { return }
        let message = compact ? AIL10n.tr("Answer put on the page.") : AIL10n.tr("Answer put on the page as a sticky note.")
        toast = EditorToast(message: message, actionTitle: L10n.tr("Undo")) { [weak self] in
            self?.removeObject(note.id)
        }
    }
}
