// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// AUD-26 (design f5-m12 "Listen to a note", "Listen as a conversation"): a note read aloud with the device's own
// voices, at 1×, 1.25× or 1.5×. Reading aloud is not an AI feature: the core writes the script (headings, lists and
// formulas said in words) and NoteSpeaker reads it. "As a conversation" needs AI and its Listen switch: the engine
// writes a dialogue from the notes, read with two system voices. "Save as recording" keeps the spoken version in the
// notebook as a recording.

/// The times and words of the Listen panel. Pure, for the tests.
enum ListenText {
    /// About 160 words a minute at 1×.
    static let wordsPerSecond = 160.0 / 60.0

    /// How long `script` takes at `speed`, in seconds (an estimate from its words).
    static func seconds(_ script: [ListenUtterance], speed: Float) -> Double {
        let words = script.reduce(0) { $0 + $1.text.split(whereSeparator: \.isWhitespace).count }
        return Double(words) / (wordsPerSecond * Double(max(speed, 0.5)))
    }

    /// "1:55".
    static func clock(_ seconds: Double) -> String {
        let s = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    /// The language to pick a voice for: the utterance's own, else the note's.
    static func language(_ utterance: ListenUtterance, note: String) -> String {
        utterance.lang.isEmpty ? note : utterance.lang
    }

    /// "Voice 1", "Voice 2".
    static func speaker(_ utterance: ListenUtterance) -> String {
        AudioL10n.format("Voice %lld", Int(utterance.speaker) + 1)
    }
}

@MainActor
@Observable
final class ListenModel: Identifiable {
    let service: AIService
    let library: LibraryBackend
    let path: String
    let title: String
    let notebookID: String?
    /// A note view to read instead of the whole note (Listen in the Views panel): its Markdown.
    let markdown: String?
    /// "Key points · Pendulum lab" for a view, else the note's title.
    let subtitle: String
    /// The language of the note's own text, for utterances without one.
    let noteLang: String

    var script: [ListenUtterance] = []
    /// The utterance being read.
    var index = 0
    var playing = false
    var speed: Float = 1
    var conversation = false
    var preparing = false
    var saving = false
    var failure: String?
    var saved: String?
    var consentPlan: AIPlanBackend?
    @ObservationIgnored private var pendingPlan: AIPlanBackend?
    @ObservationIgnored private let speaker = NoteSpeaker()
    @ObservationIgnored private var startIndex = 0
    @ObservationIgnored private var voiceCache: [String: [String]] = [:]

    init(service: AIService, library: LibraryBackend, path: String, title: String, notebookID: String?,
         markdown: String? = nil, viewName: String? = nil) {
        self.service = service
        self.library = library
        self.path = path
        self.title = title
        self.notebookID = notebookID
        self.markdown = markdown
        subtitle = viewName.map { "\($0) · \(title)" } ?? title
        noteLang = AppSettings.shared.locale.language.languageCode?.identifier ?? "en"
        speaker.onUtterance = { [weak self] i in
            Task { @MainActor in self?.spoke(i) }
        }
        speaker.onFinish = { [weak self] in
            Task { @MainActor in self?.finished() }
        }
    }

    /// "As a conversation" shows only while AI and its Listen switch are on.
    var conversationAllowed: Bool {
        // A view is read as it is; the conversation is written from the whole note.
        guard markdown == nil else { return false }
        let state = service.aiState
        return state.enabled && (state.features[.listen] ?? true)
    }

    var total: Double { ListenText.seconds(script, speed: speed) }
    var elapsed: Double { ListenText.seconds(Array(script.prefix(index)), speed: speed) }

    /// "System, English": the voice of the note's language.
    var voiceLine: String {
        let name = AppSettings.shared.locale.localizedString(forLanguageCode: noteLang) ?? noteLang
        return AudioL10n.format("System, %@", name)
    }

    private func spoke(_ i: Int) {
        index = min(script.count, startIndex + i + 1)
    }

    private func finished() {
        playing = false
        if index >= script.count { index = 0 }
    }

    // MARK: Play

    func toggle() async {
        if playing {
            speaker.pause()
            playing = false
            return
        }
        if script.isEmpty { await load() }
        guard !script.isEmpty else {
            // An empty notebook or unread handwriting: say so, rather than a Play that does nothing (M12d).
            if failure == nil { failure = AudioL10n.tr("Nothing to read in this note yet.") }
            return
        }
        start(at: index)
    }

    private func load() async {
        preparing = true
        defer { preparing = false }
        let service = service, path = path, markdown = markdown, lang = noteLang
        do {
            script = try await AIWork.run {
                if let markdown { return service.listenScript(markdown: markdown, noteLang: lang) }
                return try service.listenScript(path)
            }
            index = 0
        } catch {
            failure = AIWork.message(error)
        }
    }

    private func start(at i: Int) {
        failure = nil
        startIndex = min(i, max(0, script.count - 1))
        do {
            try speaker.speak(Array(script[startIndex...]), speed: speed, voice: voicePicker)
            playing = true
        } catch {
            failure = error.localizedDescription
        }
    }

    func setSpeed(_ value: Float) {
        speed = value
        if playing { start(at: index) }
    }

    func stop() {
        speaker.stop()
        playing = false
    }

    /// `voice` for NoteSpeaker, which calls it on the main thread while it builds the utterances.
    private var voicePicker: (String, UInt8) -> String? {
        { [unowned self] lang, who in MainActor.assumeIsolated { self.voice(lang, who) } }
    }

    /// The voice for an utterance: one voice for the note, two for a conversation.
    private func voice(_ lang: String, _ who: UInt8) -> String? {
        let lang = lang.isEmpty ? noteLang : lang
        let voices = NoteSpeaker.voices()
        let region = AppSettings.shared.locale.region?.identifier ?? ""
        if conversation {
            let pair = voiceCache[lang] ?? service.conversationVoices(lang: lang, voices: voices, region: region)
            voiceCache[lang] = pair
            return pair.isEmpty ? nil : pair[Int(who) % pair.count]
        }
        return service.pickVoice(lang: lang, voices: voices, chosen: nil, region: region)
    }

    // MARK: As a conversation

    func makeConversation() async {
        guard conversationAllowed, !preparing else { return }
        stop()
        preparing = true
        failure = nil
        let service = service, path = path, key = AIWork.key(service, .summarize)
        do {
            let plan = try await AIWork.run { try service.prepareListenConversation(path: path, key: key) }
            if plan.needsConsent {
                pendingPlan = plan
                consentPlan = plan
            } else {
                await write(plan)
            }
        } catch {
            preparing = false
            failure = AIWork.message(error)
        }
    }

    func approve() async {
        consentPlan = nil
        guard let plan = pendingPlan else { return }
        pendingPlan = nil
        await write(plan)
    }

    func decline() {
        consentPlan = nil
        pendingPlan = nil
        preparing = false
    }

    private func write(_ plan: AIPlanBackend) async {
        let service = service, lang = noteLang
        let token = service.newCancel()
        do {
            let lines = try await AIWork.run { () -> [ListenUtterance] in
                _ = try service.run(plan, decision: .send, cancel: token, onText: { _ in }, onPhase: { _, _ in })
                return service.conversationScript(plan, noteLang: lang)
            }
            preparing = false
            guard !lines.isEmpty else { return }
            script = lines
            conversation = true
            index = 0
            start(at: 0)
        } catch {
            preparing = false
            failure = AIWork.message(error)
        }
    }

    // MARK: Save as recording

    func saveAsRecording() async {
        guard !saving else { return }
        if script.isEmpty { await load() }
        guard !script.isEmpty, let audio = library as? AudioLibraryBackend else { return }
        saving = true
        failure = nil
        let file = SpokenSave.temporaryFile()
        let target: SpokenTarget = notebookID.map { .notebook(id: $0, title: title) } ?? .note(path: path)
        let result: Result<URL, Error> = await withCheckedContinuation { done in
            speaker.write(script, speed: speed, voice: voicePicker, to: file) { done.resume(returning: $0) }
        }
        do {
            let url = try result.get()
            _ = try SpokenSave.keep(url, as: target, in: audio)
            saved = AudioL10n.tr("Saved as a recording.")
        } catch {
            failure = error.localizedDescription
        }
        saving = false
    }
}

/// The Listen sheet (`f5-m12` "Listen to a note", "Listen as a conversation").
struct ListenPanel: View {
    @Bindable var model: ListenModel
    let onClose: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    Text(verbatim: model.subtitle)
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        // Whole at the largest text: it wraps, and the scroll view gives it the height (M12h).
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("listen.title")
                    if model.conversation { conversation } else { player }
                    if let failure = model.failure {
                        Text(verbatim: failure).font(.footnote).foregroundStyle(colors.danger)
                            .accessibilityIdentifier("listen.failure")
                    }
                    if let saved = model.saved {
                        Text(verbatim: saved).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                    }
                    InkButton(Text(audio: "Save as recording"), variant: .secondary) { Task { await model.saveAsRecording() } }
                        .disabled(model.saving)
                        .accessibilityIdentifier("listen.save")
                }
                .padding(Tokens.Spacing.s4)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(colors.surface)
            .navigationTitle(Text(audio: "Listen"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton(action: { model.stop(); onClose() }) { Text(audio: "Close") }
                        .accessibilityIdentifier("listen.close")
                        .largeToolbarLabel(Text(audio: "Close"))
                }
            }
        }
        .accessibilityIdentifier("listen.panel")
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

    private var player: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ProgressView(value: model.total > 0 ? min(model.elapsed / model.total, 1) : 0)
                .tint(colors.accent)
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
            HStack {
                Text(verbatim: ListenText.clock(model.elapsed))
                Spacer()
                Text(verbatim: ListenText.clock(model.total))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(colors.onSurfaceMuted)
            .environment(\.layoutDirection, .leftToRight)
            // The time is the Play button's value, as a player's position is (HIG: Playing audio): read on its own,
            // the 16 pt row kept failing "Hit area is too small" even framed to 44 pt (M12g, b11 iPad Arabic).
            .accessibilityHidden(true)
            HStack(spacing: Tokens.Spacing.s3) {
                InkPlayButton(isPlaying: model.playing, playLabel: Text(audio: "Play"), pauseLabel: Text(audio: "Pause")) {
                    Task { await model.toggle() }
                }
                .accessibilityValue(Text(verbatim: AudioL10n.format("%1$@ of %2$@", ListenText.clock(model.elapsed), ListenText.clock(model.total))))
                .accessibilityIdentifier("listen.play")
                if model.preparing { ProgressView() }
            }
            speedControl
            if model.conversationAllowed {
                InkTapArea { Task { await model.makeConversation() } } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        // Whole at the largest text: the button's label wraps (b11 iPhone: both cut off).
                        Text(audio: "As a conversation").foregroundStyle(colors.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("listen.conversation.title")
                        Text(audio: "Two voices talk the note through").font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("listen.conversation.detail")
                    }
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .disabled(model.preparing)
                .accessibilityIdentifier("listen.conversation")
            }
            voiceRow
                .accessibilityIdentifier("listen.voice")
        }
    }

    /// "Voice" and the voice side by side; at the accessibility sizes one above the other, where the voice has the
    /// whole width to wrap in (b11 iPhone: "System, English" cut off in a 189 pt column).
    @ViewBuilder private var voiceRow: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                Text(audio: "Voice").foregroundStyle(colors.onSurface)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: model.voiceLine).foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        } else {
            LabeledContent {
                Text(verbatim: model.voiceLine).foregroundStyle(colors.onSurfaceMuted)
            } label: {
                Text(audio: "Voice")
            }
        }
    }

    private var speedControl: some View {
        InkSegmentedControl(Text(audio: "Speed"), selection: Binding(get: { model.speed }, set: { model.setSpeed($0) }), segments: [
            InkSegment(Float(1), Text(verbatim: "1×"), spokenTitle: Text(verbatim: AudioSettings.spokenSpeed(1))),
            InkSegment(Float(1.25), Text(verbatim: "1.25×"), spokenTitle: Text(verbatim: AudioSettings.spokenSpeed(1.25))),
            InkSegment(Float(1.5), Text(verbatim: "1.5×"), spokenTitle: Text(verbatim: AudioSettings.spokenSpeed(1.5))),
        ])
        .accessibilityIdentifier("listen.speed")
    }

    private var conversation: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s3) {
                InkPlayButton(isPlaying: model.playing, playLabel: Text(audio: "Play"), pauseLabel: Text(audio: "Pause")) {
                    Task { await model.toggle() }
                }
                .accessibilityIdentifier("listen.play")
                Text(verbatim: AudioL10n.format("Playing · %@ of %@", ListenText.clock(model.elapsed), ListenText.clock(model.total)))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(model.script.enumerated()), id: \.offset) { i, line in
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: ListenText.speaker(line))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(i == model.index ? colors.accent : colors.onSurfaceMuted)
                    Text(verbatim: line.text)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            Text(audio: "Written from your notes on this device, then read with two system voices.")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
            speedControl
        }
        .accessibilityIdentifier("listen.conversationText")
    }
}
