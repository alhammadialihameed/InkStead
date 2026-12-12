// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The transcript of a notebook's recording next to the page (AUD-08 to
/// AUD-11; flow 5, Transcript): the speakers as chips that name them, the
/// passages with their speaker and time, the passage and word playing now,
/// "Transcribing on this iPad" while it is made, and for a lasso selection
/// the passages spoken while it was written, with Insert as text box, Copy
/// and Play. A tap on a passage or a word plays from there; a long press edits
/// it, and the text can be searched and exported.
struct TranscriptPanel: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors
    @State private var recordingID: String?
    @State private var transcript: InkTranscript?
    @State private var job: InkSpeechJob?
    @State private var models: [InkSpeechModel] = []
    @State private var query = ""
    @State private var matches: [InkTranscriptMatch] = []
    /// The match shown now, for "1 of 3" (flow 5 `transcript-find`).
    @State private var matchIndex = 0
    /// Edit cue happens in the passage itself (flow 5 `transcript-edit`).
    @State private var editingCue: InkTranscriptCue?
    @State private var editText = ""
    @State private var naming: InkTranscriptSpeaker?
    @State private var newName = ""
    @State private var openSettings = false
    @State private var choosesModel = false
    @State private var exportURL: URL?

    private var player: AudioPlayer { .shared }
    private var queue: SpeechQueue { .shared }
    private var settings: SpeechSettings { .shared }

    private var recording: InkRecording? {
        let id = recordingID ?? model.playerRecording?.id ?? model.audio.recordings.first?.id
        return model.audio.recordings.first { $0.id == id }
    }

    private var audioPath: String? { recording.map(model.audioLibraryPath) }

    var body: some View {
        VStack(spacing: 0) {
            header
            content
        }
        .background(colors.surfaceRaised)
        .task(id: "\(audioPath ?? "")|\(queue.revision)") { await reload() }
        .task(id: job?.state == .running) {
            // A running job writes the transcript as it goes.
            while job?.state == .running, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                await reload()
            }
        }
        .onChange(of: query) { _, _ in search() }
        .onChange(of: job?.state) { old, new in
            if old != nil, old != .done, new == nil || new == .done, transcript?.cues.isEmpty == false {
                model.toast = EditorToast(message: SpeechL10n.tr("Transcript ready. Tap any word to jump there."))
            }
        }
        // "Open settings" when the transcript waits for a model: the speech models are there.
        .sheet(isPresented: $openSettings) {
            NavigationStack { SpeechSettingsView() }.inkThemed()
        }
        // "Download a model" when the transcript waits for one (flow 5 `speech-first-model`).
        .sheet(isPresented: $choosesModel) {
            FirstSpeechModelSheet(onMoreModels: {
                choosesModel = false
                openSettings = true
            })
            .inkThemed()
        }
        .sheet(isPresented: AppLockController.shared.protectedPresentation(
            Binding(get: { exportURL != nil }, set: { if !$0 { exportURL = nil } }), blocked: false
        )) {
            if let exportURL {
                ShareSheet(items: [exportURL])
                    .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: Header

    /// "Transcript", its options and Close (flow 5 `transcript`, `transcript-menu`).
    private var header: some View {
        HStack(spacing: 4) {
            Text(speech: "Transcript")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            optionsMenu
            InkIconButton(Text(speech: "Close transcript"), systemImage: "xmark") {
                model.audio.showsTranscript = false
            }
            .accessibilityIdentifier("transcript.close")
        }
        .padding(.leading, 18)
        .padding(.trailing, 8)
        .padding(.vertical, 4)
        .frame(minHeight: 52)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline).frame(height: 1) }
    }

    /// Under the header: the recording's chip, which chooses another one, and where the transcript was made.
    private var recordingRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s2) { recordingChip; whereLine }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) { recordingChip; whereLine }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private var recordingChip: some View {
        InkMenuButton {
            ForEach(model.audio.recordings) { item in
                InkMenuItemButton {
                    recordingID = item.id
                } label: {
                    if item.id == recording?.id {
                        Label { Text(verbatim: item.title); Text(verbatim: recordingDay(item)) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: item.title)
                        Text(verbatim: recordingDay(item))
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "waveform").font(.caption.weight(.semibold)).accessibilityHidden(true)
                Text(verbatim: recording?.title ?? "")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).accessibilityHidden(true)
            }
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, 12)
            .frame(minHeight: 32)
            .background(Capsule().fill(colors.surfaceSunken))
            .frame(minHeight: Tokens.Size.hitTarget)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(speech: "Choose recording"))
        .accessibilityValue(Text(verbatim: recording?.title ?? ""))
        .accessibilityIdentifier("transcript.recording")
    }

    private func recordingDay(_ item: InkRecording) -> String {
        guard let date = item.startDate else { return AudioTime.clock(item.durationMs) }
        let day = Calendar.current.isDateInToday(date)
            ? SpeechL10n.tr("Today")
            : date.formatted(Date.FormatStyle(locale: AppSettings.shared.locale).day().month(.abbreviated))
        return "\(day) · \(AudioTime.clock(item.durationMs))"
    }

    private var whereLine: some View {
        Text(verbatim: subtitle)
            .font(.caption)
            .foregroundStyle(colors.onSurfaceMuted)
            .lineLimit(2)
            .accessibilityIdentifier("transcript.subtitle")
    }

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    private var subtitle: String {
        if let job, job.state.transcriptState.isPending {
            return SpeechL10n.tr(isPad ? "Transcribing on this iPad" : "Transcribing on this iPhone")
        }
        if let job, job.state == .waitingModel { return SpeechL10n.tr("No speech model") }
        guard let transcript else { return "" }
        var parts = [isPad ? SpeechL10n.tr("On this iPad") : SpeechL10n.tr("On this iPhone")]
        if !transcript.model.isEmpty { parts.append(modelTitle(transcript.model)) }
        if !transcript.lang.isEmpty, transcript.lang != "auto", !(models.first { $0.id == transcript.model }?.englishOnly ?? false) {
            parts.append(SpeechSettings.languageName(transcript.lang))
        }
        return parts.joined(separator: " · ")
    }

    /// The model's name as Settings shows it ("English, standard"), not its file.
    private func modelTitle(_ id: String) -> String {
        if id == "system" { return SpeechL10n.tr("Apple on-device recognizer") }
        if let model = models.first(where: { $0.id == id }) {
            return model.tierTitle
        }
        return id
    }

    /// Transcript options: Copy text, Export, then Transcribe again and Identify speakers (flow 5 `transcript-menu`).
    private var optionsMenu: some View {
        InkMenuButton {
            if let transcript {
                InkMenuItemButton {
                    copyAll(transcript)
                } label: {
                    Label { Text(speech: "Copy text") } icon: { Image(systemName: "doc.on.doc") }
                }
                .accessibilityIdentifier("transcript.copyAll")
                InkMenuButton {
                    ForEach(InkTranscriptFormat.allCases) { format in
                        InkMenuItemButton(title(format)) { export(format) }
                    }
                } label: {
                    Label {
                        Text(speech: "Export")
                        Text(speech: "Markdown, plain text, WebVTT, SRT")
                    } icon: { Image(systemName: "square.and.arrow.up") }
                }
                .accessibilityIdentifier("transcript.export")
                Divider()
                transcribeButton(again: true)
                if model.speechLibrary?.speakerLabelsAvailable == true {
                    identifySpeakersButton
                }
            } else {
                transcribeButton(again: false)
            }
            if let job, job.state.transcriptState.isPending {
                InkMenuItemButton(SpeechL10n.tr("Stop transcribing"), role: .destructive) { queue.cancel(job) }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body)
                .foregroundStyle(colors.onSurface)
                .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(Text(speech: "Transcript options"))
        .accessibilityIdentifier("transcript.options")
    }

    private func copyAll(_ transcript: InkTranscript) {
        let list = Self.paragraphs(transcript)
        UIPasteboard.general.string = list.map { transcript.cues[$0.cues].map(\.text).joined(separator: " ") }.joined(separator: "\n\n")
        model.toast = EditorToast(message: SpeechL10n.format("Copied %lld passages.", list.count))
    }

    /// Search the transcript, always there; Return goes to the next match (flow 5 `transcript-find`).
    private var searchField: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            InkSearchField(
                Text(verbatim: SpeechL10n.tr("Search the transcript")),
                text: $query,
                cancelLabel: Text(verbatim: L10n.tr("Cancel")),
                fieldIdentifier: "transcript.query"
            )
            .submitLabel(.search)
            .onSubmit(nextMatch)
            if !query.isEmpty {
                Text(verbatim: matches.isEmpty
                    ? SpeechL10n.format("%lld found", 0)
                    : SpeechL10n.format("%1$lld of %2$lld", matchIndex + 1, matches.count))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityIdentifier("transcript.matchCount")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    private func nextMatch() {
        guard !matches.isEmpty else { return }
        matchIndex = (matchIndex + 1) % matches.count
        if let recording { model.play(recording, from: matches[matchIndex].atMs) }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if model.audio.recordings.isEmpty {
            InkEmptyState(
                systemImage: "waveform",
                title: Text(speech: "No recordings yet"),
                message: Text(speech: "Record in this notebook, then its transcript shows here.")
            )
            .frame(maxHeight: .infinity)
        } else {
            let selection = recording.flatMap { model.lassoRange(in: $0) }
            VStack(spacing: 0) {
                recordingRow
                if let transcript, !transcript.cues.isEmpty {
                    searchField
                    if !transcript.speakers.isEmpty { speakers(transcript) }
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            status
                            if let transcript, !transcript.cues.isEmpty {
                                passages(transcript, selection: selection)
                            }
                        }
                        .padding(.bottom, 40)
                    }
                    .onChange(of: currentPassage) { _, index in
                        guard let index, player.isPlaying else { return }
                        withAnimation(InkMotion.movement(Tokens.Motion.scroll)) { proxy.scrollTo(index, anchor: UnitPoint(x: 0.5, y: 0.25)) }
                    }
                    .onChange(of: selection.map { "\($0.fromMs)-\($0.toMs)" }) { _, _ in
                        guard let transcript, let selection,
                              let first = Self.paragraphs(transcript).firstIndex(where: { $0.overlaps(selection) }) else { return }
                        withAnimation(InkMotion.movement(Tokens.Motion.scroll)) { proxy.scrollTo(first, anchor: .top) }
                    }
                }
                if let recording, let selection {
                    selectionBar(recording, range: selection)
                        .transition(.inkSlide(.bottom))
                }
            }
        }
    }

    // MARK: State

    /// While it is made, waiting for a model, no speech, failed, or not made yet (flow 5 `transcript-making`,
    /// `transcript-no-model`, `transcript-nospeech`, `transcript-empty`).
    @ViewBuilder
    private var status: some View {
        if let job, job.state != .done {
            switch job.state {
            case .queued, .running, .paused:
                progressCard(job)
            case .waitingModel:
                AudioPanelState(
                    systemImage: "arrow.down.circle",
                    title: Text(speech: "Transcription is waiting for a speech model"),
                    message: Text(speech: isPad
                        ? "Download one model once. After that every recording is transcribed on this iPad, also offline."
                        : "Download one model once. After that every recording is transcribed on this iPhone, also offline.")
                ) {
                    InkButton(SpeechL10n.tr("Download a model"), variant: .primary) { choosesModel = true }
                        .accessibilityIdentifier("transcript.downloadModel")
                    InkButton(SpeechL10n.tr("Open settings"), variant: .secondary) { openSettings = true }
                }
            case .noSpeech:
                AudioPanelState(
                    systemImage: "waveform.slash",
                    title: Text(speech: "No speech found in this recording"),
                    message: Text(speech: "It may be silent or too quiet. Try again with another language or a more accurate model.")
                ) {
                    InkButton(SpeechL10n.tr("Transcribe again"), variant: .primary) { transcribe(again: true) }
                    InkButton(SpeechL10n.tr("Change language or model"), variant: .secondary) { openSettings = true }
                }
            case .failed:
                noticeCard(SpeechL10n.failed(job.message), danger: true) {
                    transcribeButton(again: true)
                }
            case .done:
                EmptyView()
            }
        } else if transcript == nil {
            AudioPanelState(
                systemImage: "text.quote",
                title: Text(speech: "No transcript yet"),
                message: Text(speech: "This recording has no transcript yet. It is made on this device; the audio does not leave it.")
            ) {
                InkButton(SpeechL10n.tr("Transcribe"), variant: .primary) { transcribe(again: false) }
                    .accessibilityIdentifier("transcript.transcribe")
                InkButton(SpeechL10n.tr("Change language or model"), variant: .secondary) { openSettings = true }
            }
        }
    }

    /// "Still transcribing, 62% ready" with Stop transcribing (InkTranscribingCard).
    private func progressCard(_ job: InkSpeechJob) -> some View {
        let pct = percent(job)
        return InkTranscribingCard(
            text: Text(verbatim: job.state == .paused
                ? SpeechL10n.tr("Transcription paused")
                : SpeechL10n.format("Still transcribing, %lld%% ready", pct)),
            detail: Text(speech: queue.heldBack
                ? "Paused while the device is hot or the battery is low. It goes on by itself."
                : "Nothing leaves the device. You can read what is ready."),
            fraction: Double(pct) / 100,
            actionLabel: Text(speech: "Stop transcribing")
        ) {
            queue.cancel(job)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 2)
        .accessibilityElement(children: .contain)
        .accessibilityValue(Text(verbatim: "\(pct)%"))
        .accessibilityIdentifier("transcript.progress")
    }

    @Environment(\.layoutDirection) private var layoutDirection
    private var layoutIsRTL: Bool { layoutDirection == .rightToLeft }

    private func noticeCard<Action: View>(_ text: String, danger: Bool = false, @ViewBuilder action: () -> Action) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Text(verbatim: text)
                .font(.subheadline)
                .foregroundStyle(danger ? colors.danger : colors.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            action()
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.accent)
                .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.surfaceSunken))
        .padding(.horizontal, 16)
        .padding(.top, 12)
    }

    private func percent(_ job: InkSpeechJob) -> Int {
        guard job.durationMs > 0 else { return 0 }
        return min(100, Int(Double(job.doneMs) / Double(job.durationMs) * 100))
    }

    private func transcribe(again: Bool) {
        guard let audioPath else { return }
        queue.queue(audioPath: audioPath, options: settings.jobOptions(again: again), user: true)
    }

    private func transcribeButton(again: Bool) -> some View {
        // A menu item in the options, and the action of the failed card.
        InkMenuItemButton {
            transcribe(again: again)
        } label: {
            Label {
                Text(speech: again ? "Transcribe again" : "Transcribe")
                if again { Text(speech: "Same settings, or another model or language") }
            } icon: { Image(systemName: "text.quote") }
        }
        .accessibilityIdentifier(again ? "transcript.transcribeAgain" : "transcript.transcribeMenu")
    }

    /// Labels the speakers of the transcript there is (AUD-10), with the
    /// speaker model.
    private var identifySpeakersButton: some View {
        InkMenuItemButton {
            guard let audioPath else { return }
            queue.queue(audioPath: audioPath, options: settings.jobOptions(speakersOnly: true), user: true)
        } label: {
            Label {
                Text(speech: "Identify speakers")
                Text(speech: "Expect 2 to 4 speakers")
            } icon: { Image(systemName: "person.2") }
        }
        .accessibilityIdentifier("transcript.speakers")
    }

    // MARK: Speakers

    private func speakerColor(_ key: String?, in transcript: InkTranscript) -> Color {
        let palette = [colors.accent, colors.warning, colors.success, colors.danger]
        guard let key, let index = transcript.speakers.firstIndex(where: { $0.key == key }) else { return colors.accent }
        return palette[index % palette.count]
    }

    /// The speakers as chips with how often each talks (flow 5 `transcript`); a chip names its speaker.
    private func speakers(_ transcript: InkTranscript) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) { speakerChips(transcript) }
                .padding(.horizontal, 16)
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
    }

    private func speakerChips(_ transcript: InkTranscript) -> some View {
        ForEach(transcript.speakers) { speaker in
            let tint = speakerColor(speaker.key, in: transcript)
            let on = naming?.key == speaker.key
            let parts = transcript.cues.filter { $0.speaker == speaker.key }.count
            InkTapArea {
                newName = speaker.name.hasPrefix("Speaker") || speaker.name.hasPrefix(SpeechL10n.tr("Speaker")) ? "" : speaker.name
                naming = speaker
            } label: {
                HStack(spacing: 6) {
                    Circle().fill(tint).frame(width: 8, height: 8)
                    Text(verbatim: speaker.name)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                    Text(verbatim: "\(parts)")
                        .font(.footnote.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(Capsule().fill(colors.surfaceRaised))
                .overlay(Capsule().strokeBorder(on ? colors.accent : colors.outline, lineWidth: on ? 2 : 1))
                .frame(minHeight: Tokens.Size.hitTarget)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(Text(verbatim: "\(speaker.name), \(parts)"))
            .accessibilityHint(Text(speech: "Tap to name"))
            .accessibilityIdentifier("transcript.speaker")
            .popover(isPresented: Binding(get: { naming?.key == speaker.key }, set: { if !$0 { naming = nil } })) {
                SpeakerNamer(
                    speaker: speaker,
                    parts: parts,
                    canRenameOne: parts > 1,
                    name: $newName,
                    onCancel: { naming = nil },
                    onSave: { all in rename(speaker, all: all) }
                )
                .presentationCompactAdaptation(.popover)
                .inkThemed()
            }
        }
    }

    // MARK: Passages

    /// A passage: cues in a row by one speaker, until a pause.
    struct Passage: Hashable {
        var cues: Range<Int>
        var speaker: String?
        var speakerName: String?
        var startMs: UInt64
        var endMs: UInt64

        func overlaps(_ range: (fromMs: UInt64, toMs: UInt64)) -> Bool {
            endMs >= range.fromMs && startMs <= range.toMs
        }
    }

    static func paragraphs(_ transcript: InkTranscript) -> [Passage] {
        var out: [Passage] = []
        var start = 0
        func close(_ end: Int) {
            guard start < end else { return }
            let cues = transcript.cues[start..<end]
            out.append(Passage(
                cues: start..<end, speaker: cues.first?.speaker, speakerName: cues.first?.speakerName,
                startMs: cues.first?.startMs ?? 0, endMs: cues.last?.endMs ?? 0
            ))
        }
        for (i, cue) in transcript.cues.enumerated() where i > 0 {
            if cue.newParagraph || cue.speaker != transcript.cues[i - 1].speaker {
                close(i)
                start = i
            }
        }
        close(transcript.cues.count)
        return out
    }

    /// The passage playing now.
    private var currentPassage: Int? {
        guard let transcript, let recording, player.isLoaded(recording.id) else { return nil }
        let ms = player.positionMs
        return Self.paragraphs(transcript).lastIndex { $0.startMs <= ms }
    }

    private func passages(_ transcript: InkTranscript, selection: (fromMs: UInt64, toMs: UInt64)?) -> some View {
        let list = Self.paragraphs(transcript)
        let loaded = recording.map { player.isLoaded($0.id) } ?? false
        let current = currentPassage
        let hits = Set(matches.map { Int($0.cue) })
        return VStack(alignment: .leading, spacing: 4) {
            let marks = Self.marks(recording?.markers ?? [], in: list)
            ForEach(Array(list.enumerated()), id: \.offset) { index, passage in
                let selected = selection.map { passage.overlaps($0) } ?? false
                passageView(
                    passage, in: transcript, isCurrent: index == current, isFuture: loaded && current.map { index > $0 } ?? false,
                    selected: selected, hit: passage.cues.contains { hits.contains($0) }, marks: marks[index] ?? []
                )
                .id(index)
            }
            if !transcript.complete {
                VStack(alignment: .leading, spacing: 8) {
                    skeleton.frame(maxWidth: .infinity)
                    skeleton.frame(maxWidth: .infinity).padding(.trailing, 120)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
                .accessibilityHidden(true)
            }
            if transcript.filtered > 0 {
                Text(verbatim: SpeechL10n.format("%lld repeated passages were left out.", Int(transcript.filtered)))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, 12)
                    .padding(.top, 8)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 6)
    }

    /// A marked moment with its number in the recording.
    struct NumberedMark: Hashable {
        var number: Int
        var event: InkRecordingEvent
    }

    /// The marked moments, numbered in order (flow 5), by the passage they
    /// fall in: from a passage's start to the next one's.
    static func marks(_ markers: [InkRecordingEvent], in passages: [Passage]) -> [Int: [NumberedMark]] {
        guard !passages.isEmpty else { return [:] }
        var out: [Int: [NumberedMark]] = [:]
        for (i, marker) in markers.sorted(by: { $0.atMs < $1.atMs }).enumerated() {
            let index = passages.lastIndex { $0.startMs <= marker.atMs } ?? 0
            out[index, default: []].append(NumberedMark(number: i + 1, event: marker))
        }
        return out
    }

    private func markChip(_ mark: NumberedMark) -> some View {
        let name = MarkLabel.text(index: mark.number - 1, label: mark.event.detail)
        return InkTapArea {
            if let recording { model.play(recording, from: mark.event.atMs) }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "flag.fill").font(.system(size: 9, weight: .semibold))
                Text(verbatim: "\(mark.number)").font(.caption2.weight(.bold)).monospacedDigit()
            }
            .foregroundStyle(colors.danger)
            .padding(.horizontal, 6)
            .frame(minHeight: 22)
            .background(Capsule().fill(colors.dangerContainer))
        }
        .accessibilityLabel(Text(verbatim: AudioL10n.format("%@, %@", name, AudioTime.clock(mark.event.atMs))))
        .accessibilityHint(Text(speech: "Plays from here"))
        .accessibilityIdentifier("transcript.mark")
    }

    private var skeleton: some View {
        RoundedRectangle(cornerRadius: 7).fill(colors.surfaceSunken).frame(height: 13)
    }

    private func passageView(
        _ passage: Passage, in transcript: InkTranscript, isCurrent: Bool, isFuture: Bool, selected: Bool, hit: Bool,
        marks: [NumberedMark] = []
    ) -> some View {
        let tint = speakerColor(passage.speaker, in: transcript)
        let text = transcript.cues[passage.cues].map(\.text).joined(separator: " ")
        let words = InkTranscript(
            audioPath: transcript.audioPath, engine: transcript.engine, model: transcript.model, lang: transcript.lang,
            created: transcript.created, complete: transcript.complete, doneMs: transcript.doneMs,
            durationMs: transcript.durationMs,
            cues: transcript.cues[passage.cues].enumerated().map { i, cue in
                var c = cue
                c.newParagraph = i == 0
                return c
            },
            speakers: [], filtered: 0
        )
        // Lumen: the passage that plays on tint-soft (board `cue.on`).
        let background: Color = selected ? TranscriptTokens.current(colors)
            : hit ? TranscriptTokens.match(colors)
            : isCurrent ? (LumenVoice.isOn ? colors.tintSoft : TranscriptTokens.card(colors)) : .clear
        let radius: CGFloat = LumenVoice.isOn ? 14 : 12
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: Tokens.Spacing.s2) {
                if let name = passage.speakerName {
                    HStack(spacing: 6) {
                        Circle().fill(tint).frame(width: 8, height: 8)
                        Text(verbatim: name)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                }
                Spacer(minLength: 0)
                ForEach(marks, id: \.self) { markChip($0) }
                // Lumen: the time in the accent, the way into the audio (board `cue .tm`).
                Text(verbatim: AudioTime.clock(passage.startMs))
                    .font(LumenVoice.isOn ? .caption.weight(.semibold) : .caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(LumenVoice.isOn ? colors.accent : colors.onSurfaceMuted)
            }
            if let cue = editingCue, transcript.cues[passage.cues].contains(where: { $0.index == cue.index }) {
                cueEditor(cue)
            } else {
                TranscriptWords(
                    transcript: words,
                    positionMs: isCurrent ? player.positionMs : nil,
                    font: .reading(size: 16, relativeTo: .callout),
                    muted: isFuture,
                    strongHighlight: true
                ) { ms in
                    if let recording { model.play(recording, from: ms) }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(background))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(isCurrent && !selected && !LumenVoice.isOn ? colors.accentContainer : .clear, lineWidth: 1)
        )
        .overlay(alignment: .leading) {
            if selected {
                UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 12).fill(colors.accent).frame(width: 3)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let recording { model.play(recording, from: passage.startMs) }
        }
        .contextMenu { passageMenu(passage, text: text, transcript: transcript) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: [passage.speakerName, AudioTime.clock(passage.startMs), text].compactMap { $0 }.joined(separator: ", ")))
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityHint(Text(speech: "Plays from here"))
        .accessibilityAction { if let recording { model.play(recording, from: passage.startMs) } }
        // The marked moments in the passage, by their numbers.
        .accessibilityActions {
            ForEach(marks, id: \.self) { mark in
                Button(AudioL10n.format( // ink-native: an accessibility action, which SwiftUI takes only as a Button
                    "%@, %@", MarkLabel.text(index: mark.number - 1, label: mark.event.detail), AudioTime.clock(mark.event.atMs)
                )) {
                    if let recording { model.play(recording, from: mark.event.atMs) }
                }
            }
        }
        .accessibilityIdentifier("transcript.passage")
    }

    /// The passage's menu (flow 5 `transcript-passage-menu`): Copy text, Insert as text box, Edit cue, then the
    /// speakers, the current one checked, and New speaker.
    @ViewBuilder
    private func passageMenu(_ passage: Passage, text: String, transcript: InkTranscript) -> some View {
        let cues = Array(transcript.cues[passage.cues])
        InkMenuItemButton(Text(speech: "Copy text"), systemImage: "doc.on.doc") {
            UIPasteboard.general.string = text
            model.toast = EditorToast(message: SpeechL10n.format("Copied %lld passages.", 1))
        }
        if let recording {
            InkMenuItemButton(Text(speech: "Insert as text box"), systemImage: "textformat") {
                model.insertTranscriptText(text, recording: recording, fromMs: passage.startMs, toMs: passage.endMs)
            }
        }
        if cues.count == 1, let cue = cues.first {
            InkMenuItemButton(Text(speech: "Edit cue"), systemImage: "pencil") {
                editText = cue.text
                editingCue = cue
            }
        } else {
            InkMenuButton {
                ForEach(cues) { cue in
                    InkMenuItemButton("\(AudioTime.clock(cue.startMs))  \(cue.text.prefix(40))") {
                        editText = cue.text
                        editingCue = cue
                    }
                }
            } label: {
                Label { Text(speech: "Edit cue") } icon: { Image(systemName: "pencil") }
            }
        }
        Divider()
        ForEach(transcript.speakers) { speaker in
            if speaker.key == passage.speaker {
                InkMenuItemButton(Text(verbatim: speaker.name), systemImage: "checkmark") {}
                    .accessibilityAddTraits(.isSelected)
            } else {
                InkMenuItemButton(speaker.name) { assign(cues, key: speaker.key) }
            }
        }
        InkMenuItemButton(Text(speech: "New speaker"), systemImage: "person.badge.plus") { assign(cues, key: "") }
    }

    /// Edit cue in the passage: the text in a field, Cancel and Save (off while empty).
    private func cueEditor(_ cue: InkTranscriptCue) -> some View {
        VStack(alignment: .trailing, spacing: Tokens.Spacing.s2) {
            InkTextField(Text(speech: "Text"), text: $editText, kind: .multiline, labelHidden: true)
                .accessibilityIdentifier("transcript.cueField")
            HStack(spacing: Tokens.Spacing.s2) {
                InkButton(L10n.tr("Cancel"), variant: .secondary) { editingCue = nil }
                InkButton(SpeechL10n.tr("Save"), variant: .primary) { saveCue(cue) }
                    .disabled(editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("transcript.cueSave")
            }
        }
    }

    // MARK: Lasso

    /// Under the passages while strokes are selected: what was said while
    /// they were written (AUD-11 point 4).
    private func selectionBar(_ recording: InkRecording, range: (fromMs: UInt64, toMs: UInt64)) -> some View {
        let said = transcript.map { Self.paragraphs($0).filter { $0.overlaps(range) } } ?? []
        let text = transcript.map { t in said.map { t.cues[$0.cues].map(\.text).joined(separator: " ") }.joined(separator: "\n\n") } ?? ""
        return VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: said.isEmpty
                ? SpeechL10n.tr("Nothing was said near these strokes")
                : SpeechL10n.format("With the %lld passages spoken while you wrote this", said.count))
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s2) { selectionButtons(recording, range: range, said: said, text: text) }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) { selectionButtons(recording, range: range, said: said, text: text) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 16)
        .background(colors.surfaceRaised)
        .overlay(alignment: .top) { Rectangle().fill(colors.outline).frame(height: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("transcript.selection")
    }

    @ViewBuilder
    private func selectionButtons(
        _ recording: InkRecording, range: (fromMs: UInt64, toMs: UInt64), said: [Passage], text: String
    ) -> some View {
        selectionButton(SpeechL10n.tr("Insert as text box"), icon: "textformat", filled: true, id: "transcript.insert") {
            guard let first = said.first, let last = said.last else {
                model.toast = EditorToast(message: SpeechL10n.tr("No spoken passage to insert."))
                return
            }
            model.insertTranscriptText(text, recording: recording, fromMs: first.startMs, toMs: last.endMs)
        }
        selectionButton(SpeechL10n.tr("Copy"), icon: "doc.on.doc", filled: false, id: "transcript.copy") {
            UIPasteboard.general.string = text
            model.toast = EditorToast(message: SpeechL10n.format("Copied %lld passages.", said.count))
        }
        .disabled(said.isEmpty)
        selectionButton(SpeechL10n.tr("Play"), icon: "play.fill", filled: false, id: "transcript.play") {
            model.play(recording, from: said.first?.startMs ?? range.fromMs)
        }
    }

    private func selectionButton(_ title: String, icon: String, filled: Bool, id: String, action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .foregroundStyle(filled ? colors.onAccent : colors.onSurface)
                .padding(.horizontal, 14)
                .frame(minHeight: 38)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(filled ? colors.accent : colors.surfaceRaised))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(filled ? .clear : colors.outline))
                .contentShape(Rectangle())
        }
        .accessibilityIdentifier(id)
    }

    // MARK: Export

    private func title(_ format: InkTranscriptFormat) -> String {
        switch format {
        case .markdown: SpeechL10n.tr("Markdown with time links")
        case .text: SpeechL10n.tr("Plain text")
        case .webVtt: SpeechL10n.tr("WebVTT subtitles")
        case .srt: SpeechL10n.tr("SRT subtitles")
        }
    }

    // MARK: Actions

    private func reload() async {
        guard let library = model.speechLibrary, let audioPath else {
            transcript = nil
            job = nil
            return
        }
        let pause = settings.pauseMs
        let ram = SpeechSettings.deviceRamMb
        let (loaded, current, list) = await Task.detached(priority: .userInitiated) {
            (((try? library.transcript(audioPath: audioPath, pauseMs: pause)) ?? nil), library.speechJob(for: audioPath), library.speechModels(ramMb: ram))
        }.value
        transcript = loaded
        job = current
        models = list
        search()
    }

    private func search() {
        guard let library = model.speechLibrary, let audioPath, !query.isEmpty else {
            matches = []
            return
        }
        matches = (try? library.searchTranscript(audioPath: audioPath, query: query)) ?? []
        matchIndex = 0
        if let first = matches.first, let recording { model.play(recording, from: first.atMs) }
    }

    private func saveCue(_ cue: InkTranscriptCue?) {
        guard let cue, let library = model.speechLibrary, let audioPath else { return }
        do {
            transcript = try library.editTranscriptCue(audioPath: audioPath, cue: cue.index, text: editText, pauseMs: settings.pauseMs)
        } catch {
            model.report(error)
        }
        editingCue = nil
    }

    /// Save in "Name this speaker" (R6): every cue of the speaker, or with Rename all off only the passage that
    /// plays now (or the speaker's first), which moves to a new speaker with the name.
    private func rename(_ speaker: InkTranscriptSpeaker, all: Bool) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        naming = nil
        guard !name.isEmpty, let library = model.speechLibrary, let audioPath, let current = transcript else { return }
        let parts = current.cues.filter { $0.speaker == speaker.key }.count
        do {
            if all {
                transcript = try library.renameTranscriptSpeaker(audioPath: audioPath, key: speaker.key, name: name, pauseMs: settings.pauseMs)
                model.toast = EditorToast(message: SpeechL10n.format("Renamed in all %lld parts", parts))
                return
            }
            let list = Self.paragraphs(current)
            let playing = currentPassage.flatMap { list.indices.contains($0) ? list[$0] : nil }
            guard let passage = playing?.speaker == speaker.key ? playing : list.first(where: { $0.speaker == speaker.key }) else { return }
            transcript = try TranscriptSpeakerMove.toNewSpeaker(
                passage.cues.map { current.cues[$0].index }, named: name, in: current,
                library: library, audioPath: audioPath, pauseMs: settings.pauseMs
            )
        } catch {
            model.report(error)
        }
    }

    private func assign(_ cues: [InkTranscriptCue], key: String) {
        guard let library = model.speechLibrary, let audioPath else { return }
        do {
            if key.isEmpty, let current = transcript {
                // New speaker: one new speaker for the whole passage, not one per cue.
                transcript = try TranscriptSpeakerMove.toNewSpeaker(
                    cues.map(\.index), named: nil, in: current, library: library, audioPath: audioPath, pauseMs: settings.pauseMs
                )
                return
            }
            for cue in cues {
                transcript = try library.assignTranscriptSpeaker(audioPath: audioPath, cue: cue.index, key: key, pauseMs: settings.pauseMs)
            }
        } catch {
            model.report(error)
        }
    }

    private func export(_ format: InkTranscriptFormat) {
        guard let library = model.speechLibrary, let audioPath, let recording else { return }
        do {
            let text = try library.exportTranscript(audioPath: audioPath, format: format, pauseMs: settings.pauseMs)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent(recording.title.replacingOccurrences(of: "/", with: "-"))
                .appendingPathExtension(format.fileExtension)
            try text.write(to: url, atomically: true, encoding: .utf8)
            exportURL = url
        } catch {
            model.report(error)
        }
    }
}

/// Moves cues to one new speaker, and names it (R6: Rename all off; the passage menu's New speaker). The core makes
/// a new speaker for each cue given the empty key, so the first cue makes it and the others join it.
enum TranscriptSpeakerMove {
    static func toNewSpeaker(
        _ cues: [UInt32], named name: String?, in current: InkTranscript,
        library: SpeechLibraryBackend, audioPath: String, pauseMs: UInt64
    ) throws -> InkTranscript {
        guard let first = cues.first else { return current }
        let before = Set(current.speakers.map(\.key))
        var updated = try library.assignTranscriptSpeaker(audioPath: audioPath, cue: first, key: "", pauseMs: pauseMs)
        guard let added = updated.speakers.first(where: { !before.contains($0.key) }) else { return updated }
        for cue in cues.dropFirst() {
            updated = try library.assignTranscriptSpeaker(audioPath: audioPath, cue: cue, key: added.key, pauseMs: pauseMs)
        }
        if let name, !name.isEmpty {
            updated = try library.renameTranscriptSpeaker(audioPath: audioPath, key: added.key, name: name, pauseMs: pauseMs)
        }
        return updated
    }
}

/// "Name this speaker" (flow 5 `speaker-name`, R6): the name, suggestions,
/// Rename all (on: every cue of the speaker; off: only one passage), Cancel
/// and Save.
private struct SpeakerNamer: View {
    let speaker: InkTranscriptSpeaker
    let parts: Int
    let canRenameOne: Bool
    @Binding var name: String
    let onCancel: () -> Void
    let onSave: (_ all: Bool) -> Void

    @State private var all = true
    @Environment(\.inkColors) private var colors
    @FocusState private var focused: Bool

    private var isEmpty: Bool { name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            Text(speech: "Name this speaker")
                .font(.headline)
                .foregroundStyle(colors.onSurface)
                .accessibilityAddTraits(.isHeader)
            InkTextField(Text(verbatim: SpeechL10n.tr("Speaker name")), text: $name, focus: $focused)
                .submitLabel(.done)
                .onSubmit { if !isEmpty { onSave(all || !canRenameOne) } }
                .accessibilityIdentifier("transcript.speakerName")
            WordFlow(spacing: 6, lineSpacing: 6) {
                ForEach([SpeechL10n.tr("Teacher"), SpeechL10n.tr("Me"), SpeechL10n.tr("Guest")], id: \.self) { suggestion in
                    InkTapArea { name = suggestion } label: {
                        Text(verbatim: suggestion)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(colors.onSurface)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 32)
                            .background(Capsule().fill(colors.surfaceSunken))
                            .frame(minHeight: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                }
            }
            if canRenameOne {
                VStack(alignment: .leading, spacing: 2) {
                    InkToggle(isOn: $all, kind: .checkbox) {
                        Text(verbatim: SpeechL10n.format("Rename all %lld", parts))
                    }
                    .accessibilityIdentifier("transcript.renameAll")
                    Text(speech: "Every cue of this speaker gets the new name.")
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: Tokens.Spacing.s2) {
                Spacer(minLength: 0)
                InkButton(L10n.tr("Cancel"), variant: .secondary, action: onCancel)
                InkButton(SpeechL10n.tr("Save"), variant: .primary) { onSave(all || !canRenameOne) }
                    .disabled(isEmpty)
                    .accessibilityIdentifier("transcript.speakerSave")
            }
        }
        .padding(16)
        .frame(width: 340)
        .onAppear { focused = true }
    }
}

extension InkSpeechModel {
    /// The model's name in the speech settings.
    var tierTitle: String {
        switch tier {
        case .veryFast: SpeechL10n.tr("Very fast")
        case .fast: SpeechL10n.tr("Fast")
        case .standard: SpeechL10n.tr("Standard")
        case .accurate: SpeechL10n.tr("Accurate")
        case .veryAccurate: SpeechL10n.tr("Very accurate")
        case .english: id.hasPrefix("base") ? SpeechL10n.tr("English, fast") : SpeechL10n.tr("English, standard")
        }
    }
}
