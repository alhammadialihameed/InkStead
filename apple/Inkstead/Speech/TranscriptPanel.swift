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
    @State private var searching = false
    @State private var query = ""
    @State private var matches: [InkTranscriptMatch] = []
    @State private var editingCue: InkTranscriptCue?
    @State private var editText = ""
    @State private var naming: InkTranscriptSpeaker?
    @State private var newName = ""
    @State private var openSettings = false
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
            if searching { searchField }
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
        .sheet(isPresented: Binding(get: { exportURL != nil }, set: { if !$0 { exportURL = nil } })) {
            if let exportURL {
                ShareSheet(items: [exportURL])
                    .presentationDetents([.medium, .large])
            }
        }
        .alert(Text(speech: "Edit cue"), isPresented: Binding(get: { editingCue != nil }, set: { if !$0 { editingCue = nil } })) {
            TextField(SpeechL10n.tr("Text"), text: $editText, axis: .vertical)
            Button(SpeechL10n.tr("Save")) { saveCue() }
            Button(L10n.tr("Cancel"), role: .cancel) {}
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text(speech: "Transcript")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Text(verbatim: subtitle)
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(2)
                    .accessibilityIdentifier("transcript.subtitle")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            headerButton(icon: "magnifyingglass", label: SpeechL10n.tr("Search the transcript"), on: searching, id: "transcript.search") {
                searching.toggle()
                if !searching { query = "" }
            }
            .disabled(transcript == nil)
            exportMenu
            headerButton(icon: "xmark", label: SpeechL10n.tr("Close transcript"), on: false, id: "transcript.close") {
                model.audio.showsTranscript = false
            }
        }
        .padding(.leading, 18)
        .padding(.trailing, 10)
        .padding(.vertical, 6)
        .frame(minHeight: 52)
        .overlay(alignment: .bottom) { Rectangle().fill(colors.outline.opacity(0.5)).frame(height: 1) }
    }

    private var subtitle: String {
        if let job, job.state.transcriptState.isPending {
            return SpeechL10n.format("Still transcribing, %lld%% ready", percent(job))
        }
        guard let transcript else { return recording?.title ?? "" }
        var parts = [UIDevice.current.userInterfaceIdiom == .pad ? SpeechL10n.tr("On this iPad") : SpeechL10n.tr("On this iPhone")]
        if !transcript.model.isEmpty { parts.append(modelTitle(transcript.model)) }
        if !transcript.lang.isEmpty, transcript.lang != "auto" { parts.append(SpeechSettings.languageName(transcript.lang)) }
        return parts.joined(separator: " · ")
    }

    private func modelTitle(_ id: String) -> String {
        if id == "system" { return SpeechL10n.tr("Apple on-device recognizer") }
        if let model = models.first(where: { $0.id == id }) {
            return SpeechL10n.format("%@ model", model.tierTitle)
        }
        return id
    }

    private func headerButton(icon: String, label: String, on: Bool, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(on ? colors.onAccentContainer : colors.onSurface)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? colors.accentContainer : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier(id)
    }

    private var exportMenu: some View {
        Menu {
            if model.audio.recordings.count > 1 {
                Picker(selection: Binding(get: { recording?.id ?? "" }, set: { recordingID = $0 })) {
                    ForEach(model.audio.recordings) { Text(verbatim: $0.title).tag($0.id) }
                } label: {
                    Text(speech: "Recording")
                }
                .pickerStyle(.menu)
                Divider()
            }
            Menu {
                ForEach(InkTranscriptFormat.allCases) { format in
                    Button(title(format)) { export(format) }
                }
            } label: {
                Label { Text(speech: "Export") } icon: { Image(systemName: "square.and.arrow.up") }
            }
            .disabled(transcript == nil)
            if transcript != nil {
                transcribeButton(again: true)
                if model.speechLibrary?.speakerLabelsAvailable == true {
                    identifySpeakersButton
                }
            }
            if let job, job.state.transcriptState.isPending {
                Button(SpeechL10n.tr("Stop transcribing"), role: .destructive) { queue.cancel(job) }
            }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.body)
                .foregroundStyle(colors.onSurface)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(Text(speech: "Export"))
        .accessibilityIdentifier("transcript.export")
    }

    private var searchField: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            Image(systemName: "magnifyingglass").foregroundStyle(colors.onSurfaceMuted)
            TextField(SpeechL10n.tr("Search the transcript"), text: $query)
                .textFieldStyle(.plain)
                .submitLabel(.search)
                .accessibilityIdentifier("transcript.query")
            if !query.isEmpty {
                Text(verbatim: SpeechL10n.format("%lld found", matches.count))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(colors.surfaceSunken))
        .padding(.horizontal, 16)
        .padding(.top, 10)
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
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            status
                            if let transcript, !transcript.cues.isEmpty {
                                if !transcript.speakers.isEmpty { speakers(transcript) }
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

    @ViewBuilder
    private var status: some View {
        if let job, job.state != .done {
            switch job.state {
            case .queued, .running, .paused:
                progressCard(job)
            case .waitingModel:
                noticeCard(SpeechL10n.tr("Transcription is waiting for a speech model")) {
                    Button(SpeechL10n.tr("Open settings")) { openSettings = true }
                }
            case .noSpeech:
                noticeCard(SpeechL10n.tr("No speech found in this recording.")) { EmptyView() }
            case .failed:
                noticeCard(SpeechL10n.failed(job.message), danger: true) {
                    transcribeButton(again: true)
                }
            case .done:
                EmptyView()
            }
        } else if transcript == nil {
            noticeCard(SpeechL10n.tr("This recording has no transcript yet. It is made on this device; the audio does not leave it.")) {
                transcribeButton(again: false)
            }
        }
    }

    /// "Transcribing on this iPad" with how far it is.
    private func progressCard(_ job: InkSpeechJob) -> some View {
        let pct = percent(job)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "waveform")
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
                Text(speech: job.state == .paused
                    ? "Transcription paused"
                    : (UIDevice.current.userInterfaceIdiom == .pad ? "Transcribing on this iPad" : "Transcribing on this iPhone"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.onAccentContainer)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "\(pct)%")
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(colors.onAccentContainer)
            }
            .padding(.bottom, 10)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(colors.accent.opacity(0.15))
                    Capsule().fill(colors.accent).frame(width: geo.size.width * CGFloat(pct) / 100)
                }
            }
            .frame(height: 6)
            .environment(\.layoutDirection, .leftToRight)
            .scaleEffect(x: layoutIsRTL ? -1 : 1, y: 1)
            .accessibilityHidden(true)
            Text(speech: queue.heldBack
                ? "Paused while the device is hot or the battery is low. It goes on by itself."
                : "Nothing leaves the device. You can read what is ready.")
                .font(.caption)
                .foregroundStyle(colors.onAccentContainer.opacity(0.85))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(colors.accentContainer.opacity(0.55)))
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 2)
        .accessibilityElement(children: .combine)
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

    private func transcribeButton(again: Bool) -> some View {
        Button {
            guard let audioPath else { return }
            queue.queue(audioPath: audioPath, options: settings.jobOptions(again: again), user: true)
        } label: {
            Label { Text(speech: again ? "Transcribe again" : "Transcribe") } icon: { Image(systemName: "text.quote") }
        }
        .accessibilityIdentifier("transcript.transcribe")
    }

    /// Labels the speakers of the transcript there is (AUD-10), with the
    /// speaker model.
    private var identifySpeakersButton: some View {
        Button {
            guard let audioPath else { return }
            queue.queue(audioPath: audioPath, options: settings.jobOptions(speakersOnly: true), user: true)
        } label: {
            Label { Text(speech: "Identify speakers") } icon: { Image(systemName: "person.2") }
        }
        .accessibilityIdentifier("transcript.speakers")
    }

    // MARK: Speakers

    private func speakerColor(_ key: String?, in transcript: InkTranscript) -> Color {
        let palette = [colors.accent, colors.warning, colors.success, colors.danger]
        guard let key, let index = transcript.speakers.firstIndex(where: { $0.key == key }) else { return colors.accent }
        return palette[index % palette.count]
    }

    private func speakers(_ transcript: InkTranscript) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s2) {
                speakersLabel
                speakerChips(transcript)
                Spacer(minLength: 0)
                tapToName
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    speakersLabel
                    Spacer(minLength: 0)
                    tapToName
                }
                WordFlow(spacing: 8, lineSpacing: 6) { speakerChips(transcript) }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    private var speakersLabel: some View {
        Text(speech: "Speakers")
            .font(.caption.weight(.semibold))
            .foregroundStyle(colors.onSurfaceMuted)
            .accessibilityAddTraits(.isHeader)
    }

    private var tapToName: some View {
        Text(speech: "Tap to name")
            .font(.caption)
            .foregroundStyle(colors.onSurfaceMuted)
            .lineLimit(1)
    }

    private func speakerChips(_ transcript: InkTranscript) -> some View {
        ForEach(transcript.speakers) { speaker in
            let tint = speakerColor(speaker.key, in: transcript)
            let on = naming?.key == speaker.key
            Button {
                newName = speaker.name.hasPrefix("Speaker") || speaker.name.hasPrefix(SpeechL10n.tr("Speaker")) ? "" : speaker.name
                naming = speaker
            } label: {
                HStack(spacing: 6) {
                    Circle().fill(tint).frame(width: 8, height: 8)
                    Text(verbatim: speaker.name)
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 10)
                .frame(minHeight: 28)
                .background(Capsule().fill(colors.surfaceRaised))
                .overlay(Capsule().strokeBorder(on ? colors.accent : colors.outline, lineWidth: on ? 2 : 1))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: speaker.name))
            .accessibilityHint(Text(speech: "Tap to name"))
            .accessibilityIdentifier("transcript.speaker")
            .popover(isPresented: Binding(get: { naming?.key == speaker.key }, set: { if !$0 { naming = nil } })) {
                SpeakerNamer(
                    speaker: speaker,
                    parts: transcript.cues.filter { $0.speaker == speaker.key }.count,
                    name: $newName,
                    onCancel: { naming = nil },
                    onRename: { rename(speaker) }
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
        return Button {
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
        .buttonStyle(.plain)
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
        let background: Color = selected ? colors.accent.opacity(0.12)
            : hit ? colors.warningContainer
            : isCurrent ? colors.accentContainer.opacity(0.45) : .clear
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
                Text(verbatim: AudioTime.clock(passage.startMs))
                    .font(.caption.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(colors.onSurfaceMuted)
            }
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
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(background))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isCurrent && !selected ? colors.accentContainer : .clear, lineWidth: 1)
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
                Button(AudioL10n.format(
                    "%@, %@", MarkLabel.text(index: mark.number - 1, label: mark.event.detail), AudioTime.clock(mark.event.atMs)
                )) {
                    if let recording { model.play(recording, from: mark.event.atMs) }
                }
            }
        }
        .accessibilityIdentifier("transcript.passage")
    }

    @ViewBuilder
    private func passageMenu(_ passage: Passage, text: String, transcript: InkTranscript) -> some View {
        let cues = Array(transcript.cues[passage.cues])
        if cues.count == 1, let cue = cues.first {
            Button {
                editText = cue.text
                editingCue = cue
            } label: {
                Label { Text(speech: "Edit") } icon: { Image(systemName: "pencil") }
            }
        } else {
            Menu {
                ForEach(cues) { cue in
                    Button("\(AudioTime.clock(cue.startMs))  \(cue.text.prefix(40))") {
                        editText = cue.text
                        editingCue = cue
                    }
                }
            } label: {
                Label { Text(speech: "Edit") } icon: { Image(systemName: "pencil") }
            }
        }
        Button {
            UIPasteboard.general.string = text
        } label: {
            Label { Text(speech: "Copy text") } icon: { Image(systemName: "doc.on.doc") }
        }
        if let recording {
            Button {
                model.insertTranscriptText(text, recording: recording, fromMs: passage.startMs, toMs: passage.endMs)
            } label: {
                Label { Text(speech: "Insert as text box") } icon: { Image(systemName: "textformat") }
            }
        }
        Menu {
            ForEach(transcript.speakers) { speaker in
                Button(speaker.name) { assign(cues, key: speaker.key) }
            }
            Button(SpeechL10n.tr("New speaker")) { assign(cues, key: "") }
        } label: {
            Label { Text(speech: "Speaker") } icon: { Image(systemName: "person") }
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
        .overlay(alignment: .top) { Rectangle().fill(colors.outline.opacity(0.5)).frame(height: 1) }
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
        Button(action: action) {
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
        .buttonStyle(.plain)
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
        if let first = matches.first, let recording { model.play(recording, from: first.atMs) }
    }

    private func saveCue() {
        guard let cue = editingCue, let library = model.speechLibrary, let audioPath else { return }
        do {
            transcript = try library.editTranscriptCue(audioPath: audioPath, cue: cue.index, text: editText, pauseMs: settings.pauseMs)
        } catch {
            model.report(error)
        }
        editingCue = nil
    }

    private func rename(_ speaker: InkTranscriptSpeaker) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        naming = nil
        guard !name.isEmpty, let library = model.speechLibrary, let audioPath else { return }
        let parts = transcript?.cues.filter { $0.speaker == speaker.key }.count ?? 0
        do {
            transcript = try library.renameTranscriptSpeaker(audioPath: audioPath, key: speaker.key, name: name, pauseMs: settings.pauseMs)
            model.toast = EditorToast(message: SpeechL10n.format("Renamed in all %lld parts", parts))
        } catch {
            model.report(error)
        }
    }

    private func assign(_ cues: [InkTranscriptCue], key: String) {
        guard let library = model.speechLibrary, let audioPath else { return }
        do {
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

/// "Name this speaker": the name, three suggestions, Rename all.
private struct SpeakerNamer: View {
    let speaker: InkTranscriptSpeaker
    let parts: Int
    @Binding var name: String
    let onCancel: () -> Void
    let onRename: () -> Void

    @Environment(\.inkColors) private var colors
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(speech: "Name this speaker")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(colors.onSurface)
                .padding(.bottom, 4)
            Text(verbatim: SpeechL10n.format("%1$@ talks in %2$lld parts of this recording.", speaker.name, parts))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, 12)
            HStack(spacing: 8) {
                Image(systemName: "person")
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
                TextField(SpeechL10n.tr("Speaker name"), text: $name)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(onRename)
                    .accessibilityIdentifier("transcript.speakerName")
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(colors.accent, lineWidth: 1.5))
            WordFlow(spacing: 6, lineSpacing: 6) {
                ForEach([SpeechL10n.tr("Teacher"), SpeechL10n.tr("Me"), SpeechL10n.tr("Guest")], id: \.self) { suggestion in
                    Button { name = suggestion } label: {
                        Text(verbatim: suggestion)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(colors.onSurface)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 26)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(colors.surfaceSunken))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 14)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button(action: onCancel) {
                    Text(verbatim: L10n.tr("Cancel"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(colors.outline))
                }
                .buttonStyle(.plain)
                Button(action: onRename) {
                    Text(verbatim: SpeechL10n.format("Rename all %lld", parts))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onAccent)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(colors.accent))
                }
                .buttonStyle(.plain)
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("transcript.renameAll")
            }
        }
        .padding(16)
        .frame(width: 330)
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
