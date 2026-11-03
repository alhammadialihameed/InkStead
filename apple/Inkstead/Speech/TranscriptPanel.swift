// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The transcript of a notebook's recording next to the page (AUD-08 to
/// AUD-11): it follows playback, a tap on a word plays from it, a cue can be
/// edited, speakers renamed, the text searched and exported, and the
/// stretch of a lasso selection shown and inserted as a text box.
struct TranscriptPanel: View {
    @Bindable var model: NotebookEditorModel

    @Environment(\.inkColors) private var colors
    @State private var recordingID: String?
    @State private var transcript: InkTranscript?
    @State private var job: InkSpeechJob?
    @State private var query = ""
    @State private var matches: [InkTranscriptMatch] = []
    @State private var editingCue: InkTranscriptCue?
    @State private var editText = ""
    @State private var renaming: InkTranscriptSpeaker?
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
        NavigationStack {
            content
                .navigationTitle(Text(speech: "Transcript"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .task(id: "\(audioPath ?? "")|\(queue.revision)") { await reload() }
        .task(id: job?.state == .running) {
            // A running job writes the transcript as it goes.
            while job?.state == .running, !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2))
                await reload()
            }
        }
        .onChange(of: query) { _, _ in search() }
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
        .alert(Text(speech: "Rename speaker"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(SpeechL10n.tr("Name"), text: $newName)
            Button(SpeechL10n.tr("Rename")) { rename() }
            Button(L10n.tr("Cancel"), role: .cancel) {}
        } message: {
            Text(speech: "Every cue of this speaker gets the new name.")
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.audio.recordings.isEmpty {
            ContentUnavailableView {
                Label { Text(speech: "No recordings yet") } icon: { Image(systemName: "waveform") }
            } description: {
                Text(speech: "Record in this notebook, then its transcript shows here.")
            }
        } else {
            List {
                if model.audio.recordings.count > 1 {
                    Picker(selection: Binding(get: { recording?.id ?? "" }, set: { recordingID = $0 })) {
                        ForEach(model.audio.recordings) { Text(verbatim: $0.title).tag($0.id) }
                    } label: {
                        Text(speech: "Recording")
                    }
                }
                status
                if let recording, let range = model.lassoRange(in: recording) {
                    lassoSection(recording, range: range)
                }
                if let transcript, !transcript.cues.isEmpty {
                    if !transcript.speakers.isEmpty { speakers(transcript) }
                    cues(transcript)
                }
            }
            .listStyle(.plain)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text(speech: "Search the transcript"))
        }
    }

    // MARK: State

    @ViewBuilder
    private var status: some View {
        if let job, job.state != .done {
            Section {
                switch job.state {
                case .queued, .running, .paused:
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                        Text(speech: job.state == .paused ? "Transcription paused" : "Transcribing on this device…")
                            .font(.subheadline)
                        if job.durationMs > 0 {
                            ProgressView(value: Double(job.doneMs), total: Double(job.durationMs))
                        } else {
                            ProgressView().controlSize(.small)
                        }
                        if queue.heldBack {
                            Text(speech: "Paused while the device is hot or the battery is low. It goes on by itself.")
                                .font(.caption)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    Button(SpeechL10n.tr("Stop transcribing"), role: .destructive) { queue.cancel(job) }
                case .waitingModel:
                    Text(speech: "Transcription is waiting for a speech model")
                        .font(.subheadline)
                    Button(SpeechL10n.tr("Open settings")) { openSettings = true }
                case .noSpeech:
                    Text(speech: "No speech found in this recording.")
                        .font(.subheadline)
                case .failed:
                    Text(verbatim: job.message.isEmpty ? SpeechL10n.tr("Transcription failed") : SpeechL10n.format("Transcription failed: %@", job.message))
                        .font(.subheadline)
                        .foregroundStyle(colors.danger)
                    transcribeButton(again: true)
                case .done:
                    EmptyView()
                }
            }
        } else if transcript == nil {
            Section {
                Text(speech: "This recording has no transcript yet. It is made on this device; the audio does not leave it.")
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                transcribeButton(again: false)
            }
        } else if let transcript, transcript.filtered > 0 {
            Section {
                Text(verbatim: SpeechL10n.format("%lld repeated passages were left out.", Int(transcript.filtered)))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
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

    // MARK: Lasso

    private func lassoSection(_ recording: InkRecording, range: (fromMs: UInt64, toMs: UInt64)) -> some View {
        Section {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                Text(verbatim: SpeechL10n.format("Written from %@ to %@", AudioTime.clock(range.fromMs), AudioTime.clock(range.toMs)))
                    .font(.subheadline.weight(.semibold))
                let words = transcript.map { selectedText($0, from: range.fromMs, to: range.toMs) } ?? ""
                if !words.isEmpty {
                    Text(verbatim: words)
                        .font(.reading(.body))
                        .lineLimit(6)
                }
                HStack {
                    Button(SpeechL10n.tr("Play")) { model.play(recording, from: range.fromMs) }
                    Spacer()
                    if !words.isEmpty {
                        Button(SpeechL10n.tr("Insert as text box")) {
                            model.insertTranscriptText(words, recording: recording, fromMs: range.fromMs, toMs: range.toMs)
                        }
                    }
                }
                .buttonStyle(.borderless)
                .font(.subheadline.weight(.semibold))
            }
            .padding(.vertical, Tokens.Spacing.s1)
        } header: {
            Text(speech: "Lasso selection")
        }
    }

    private func selectedText(_ transcript: InkTranscript, from: UInt64, to: UInt64) -> String {
        let refs = transcript.words(from: from, to: to)
        var out: [String] = []
        for (c, cue) in transcript.cues.enumerated() {
            for (w, word) in cue.words.enumerated() where refs.contains(InkWordRef(cue: c, word: w)) {
                out.append(word.text)
            }
        }
        return out.joined(separator: " ")
    }

    // MARK: Speakers and cues

    private func speakers(_ transcript: InkTranscript) -> some View {
        Section {
            ForEach(transcript.speakers) { speaker in
                Button {
                    newName = speaker.name
                    renaming = speaker
                } label: {
                    HStack {
                        Label { Text(verbatim: speaker.name) } icon: { Image(systemName: "person.wave.2") }
                        Spacer()
                        Image(systemName: "pencil").foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                .accessibilityLabel(Text(verbatim: SpeechL10n.format("Rename %@", speaker.name)))
            }
        } header: {
            Text(speech: "Speakers")
        }
    }

    private func cues(_ transcript: InkTranscript) -> some View {
        let playing = recording.map { player.isLoaded($0.id) } ?? false
        let hits = Set(matches.map(\.cue))
        return Section {
            ForEach(transcript.cues) { cue in
                VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                    if cue.newParagraph || settings.showsTimes {
                        HStack(spacing: Tokens.Spacing.s2) {
                            if let name = cue.speakerName {
                                Text(verbatim: name).font(.caption.weight(.semibold)).foregroundStyle(colors.accent)
                            }
                            Text(verbatim: AudioTime.clock(cue.startMs))
                                .font(.caption)
                                .monospacedDigit()
                                .foregroundStyle(colors.onSurfaceMuted)
                            if let lang = cue.lang, lang != transcript.lang {
                                Text(verbatim: SpeechSettings.languageName(lang)).font(.caption).foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                    }
                    TranscriptWords(
                        transcript: InkTranscript(
                            audioPath: transcript.audioPath, engine: transcript.engine, model: transcript.model, lang: transcript.lang,
                            created: transcript.created, complete: transcript.complete, doneMs: transcript.doneMs,
                            durationMs: transcript.durationMs, cues: [cue], speakers: [], filtered: 0
                        ),
                        positionMs: playing && player.positionMs >= cue.startMs && player.positionMs <= cue.endMs + 400 ? player.positionMs : nil,
                        font: .reading(.body)
                    ) { ms in
                        if let recording { model.play(recording, from: ms) }
                    }
                }
                .listRowBackground(hits.contains(cue.index) ? colors.warningContainer : Color.clear)
                .contextMenu { cueMenu(cue, transcript: transcript) }
            }
        } footer: {
            Text(verbatim: footer(transcript))
        }
    }

    @ViewBuilder
    private func cueMenu(_ cue: InkTranscriptCue, transcript: InkTranscript) -> some View {
        Button {
            editText = cue.text
            editingCue = cue
        } label: {
            Label { Text(speech: "Edit") } icon: { Image(systemName: "pencil") }
        }
        Button {
            UIPasteboard.general.string = cue.text
        } label: {
            Label { Text(speech: "Copy text") } icon: { Image(systemName: "doc.on.doc") }
        }
        if let recording {
            Button {
                model.insertTranscriptText(cue.text, recording: recording, fromMs: cue.startMs, toMs: cue.endMs)
            } label: {
                Label { Text(speech: "Insert as text box") } icon: { Image(systemName: "textformat") }
            }
        }
        Menu {
            ForEach(transcript.speakers) { speaker in
                Button(speaker.name) { assign(cue, key: speaker.key) }
            }
            Button(SpeechL10n.tr("New speaker")) { assign(cue, key: "") }
        } label: {
            Label { Text(speech: "Speaker") } icon: { Image(systemName: "person") }
        }
    }

    private func footer(_ transcript: InkTranscript) -> String {
        var parts: [String] = []
        if !transcript.model.isEmpty {
            parts.append(transcript.model == "system" ? SpeechL10n.tr("Apple on-device recognizer") : transcript.model)
        }
        parts.append(SpeechL10n.tr("On device"))
        if !transcript.complete {
            parts.append(SpeechL10n.format("%@ of %@ so far", AudioTime.clock(transcript.doneMs), AudioTime.clock(transcript.durationMs)))
        }
        return parts.joined(separator: " · ")
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button { model.audio.showsTranscript = false } label: {
                Label { Text(speech: "Close") } icon: { Image(systemName: "xmark") }
            }
        }
        ToolbarItem(placement: .primaryAction) {
            Menu {
                ForEach(InkTranscriptFormat.allCases) { format in
                    Button(title(format)) { export(format) }
                }
                if transcript != nil {
                    Divider()
                    transcribeButton(again: true)
                    if model.speechLibrary?.speakerLabelsAvailable == true {
                        identifySpeakersButton
                    }
                }
            } label: {
                Label { Text(speech: "Export") } icon: { Image(systemName: "square.and.arrow.up") }
            }
            .disabled(transcript == nil)
        }
    }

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
        let (loaded, current) = await Task.detached(priority: .userInitiated) {
            (((try? library.transcript(audioPath: audioPath, pauseMs: pause)) ?? nil), library.speechJob(for: audioPath))
        }.value
        transcript = loaded
        job = current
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

    private func rename() {
        guard let speaker = renaming, let library = model.speechLibrary, let audioPath else { return }
        do {
            transcript = try library.renameTranscriptSpeaker(audioPath: audioPath, key: speaker.key, name: newName, pauseMs: settings.pauseMs)
        } catch {
            model.report(error)
        }
        renaming = nil
    }

    private func assign(_ cue: InkTranscriptCue, key: String) {
        guard let library = model.speechLibrary, let audioPath else { return }
        do {
            transcript = try library.assignTranscriptSpeaker(audioPath: audioPath, cue: cue.index, key: key, pauseMs: settings.pauseMs)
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
