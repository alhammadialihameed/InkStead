// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The speech part of the stub core (M5): conversations and messages in
// memory, a voice note's ADTS chunk kept as its audio file in the temporary
// folder, and a queue that runs only with an engine from the app (the stub
// has no whisper.cpp). It follows the core's contract in a simple way.

final class StubSpeechState {
    struct Conversation {
        var path: String
        var title: String
        var messages: [InkVoiceMessage] = []
    }

    struct Recording {
        var id: String
        var conversation: String
        var chunkPath: String
        var started: Date
    }

    var conversations: [String: Conversation] = [:]
    var recording: Recording?
    /// Library path of an audio file to the file in the temporary folder.
    var files: [String: String] = [:]
    var transcripts: [String: InkTranscript] = [:]
    var jobs: [InkSpeechJob] = []
    var paused = false

    static let shared = StubSpeechState()

    /// Forgets everything, for tests.
    func reset() {
        locked {
            conversations = [:]
            recording = nil
            files = [:]
            transcripts = [:]
            jobs = []
            paused = false
        }
    }

    static var folder: URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("StubSpeech", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

private let inboxPath = "Voice notes/Inbox.md"

private func heading(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "MMM d, yyyy, HH:mm"
    return f.string(from: date)
}

private func fileStem(_ date: Date) -> String {
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.dateFormat = "yyyy-MM-dd HHmmss"
    return f.string(from: date)
}

/// The stub's model list: the core's catalog, nothing downloadable.
private let stubModels: [(String, InkSpeechModelTier, UInt32, UInt32, UInt64, Bool)] = [
    ("tiny-q5_1", .veryFast, 32, 200, 0, false),
    ("base-q5_1", .fast, 60, 300, 1500, false),
    ("small-q5_1", .standard, 190, 700, 2500, false),
    ("large-v3-turbo-q5_0", .accurate, 575, 1600, 5000, false),
    ("medium-q5_0", .veryAccurate, 540, 1400, 5000, false),
    ("base.en-q5_1", .english, 60, 300, 1500, true),
    ("small.en-q5_1", .english, 190, 700, 2500, true),
]

extension StubLibraryBackend: SpeechLibraryBackend {
    private var speech: StubSpeechState { .shared }

    private func ensureInbox() {
        if speech.conversations[inboxPath] == nil {
            speech.conversations[inboxPath] = .init(path: inboxPath, title: "Inbox")
        }
    }

    private func conversation(_ path: String) throws -> StubSpeechState.Conversation {
        ensureInbox()
        guard let c = speech.conversations[path] else { throw StubError.notFound(path) }
        return c
    }

    private func refreshed(_ m: InkVoiceMessage) -> InkVoiceMessage {
        var m = m
        guard let audio = m.audioPath else { return m }
        if let job = speech.jobs.last(where: { $0.audioPath == audio }) {
            m.transcript = job.state.transcriptState
            m.doneMs = job.doneMs
            m.message = job.message
        } else if speech.transcripts[audio] != nil {
            m.transcript = .done
        }
        return m
    }

    private func add(_ m: InkVoiceMessage, to path: String) {
        speech.conversations[path]?.messages.append(m)
        speech.conversations[path]?.messages.sort { $0.atMs < $1.atMs }
    }

    func voiceInbox() throws -> String {
        locked {
            ensureInbox()
            return inboxPath
        }
    }

    func voiceConversations() throws -> [InkVoiceConversation] {
        locked {
            ensureInbox()
            return speech.conversations.values
                .map { c in
                    InkVoiceConversation(
                        path: c.path, title: c.title, messages: UInt32(c.messages.count), lastMs: c.messages.last?.atMs ?? 0
                    )
                }
                .sorted { a, b in
                    if a.isInbox != b.isInbox { return a.isInbox }
                    if a.lastMs != b.lastMs { return a.lastMs > b.lastMs }
                    return a.title < b.title
                }
        }
    }

    func createVoiceConversation(title: String) throws -> InkVoiceConversation {
        try locked {
            ensureInbox()
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw StubError.invalid("a conversation needs a name") }
            var path = "Voice notes/\(name).md"
            var n = 2
            while speech.conversations[path] != nil {
                path = "Voice notes/\(name) (\(n)).md"
                n += 1
            }
            speech.conversations[path] = .init(path: path, title: LibraryPath.stem(path))
            return InkVoiceConversation(path: path, title: LibraryPath.stem(path), messages: 0, lastMs: 0)
        }
    }

    func voiceMessages(conversation path: String) throws -> [InkVoiceMessage] {
        try locked { try conversation(path).messages.map(refreshed) }
    }

    func startVoiceNote(conversation path: String) throws -> InkVoiceNoteStart {
        try locked {
            _ = try conversation(path)
            guard speech.recording == nil, StubAudioState.shared.running == nil else {
                throw StubError.invalid("a recording is running")
            }
            let id = "v_" + newID("x").dropFirst(2)
            let chunk = StubSpeechState.folder.appendingPathComponent(".\(id).aac.part").path
            FileManager.default.createFile(atPath: chunk, contents: nil)
            speech.recording = .init(id: id, conversation: path, chunkPath: chunk, started: Date())
            return InkVoiceNoteStart(id: id, chunkPath: chunk)
        }
    }

    func finishVoiceNote() throws -> InkVoiceMessage? {
        try locked {
            guard let r = speech.recording else { throw StubError.invalid("no voice note is being recorded") }
            speech.recording = nil
            let durationMs = UInt64(max(0, Date().timeIntervalSince(r.started)) * 1000)
            let size = (try? FileManager.default.attributesOfItem(atPath: r.chunkPath)[.size] as? Int) ?? 0
            guard durationMs >= 500, size > 0 else {
                try? FileManager.default.removeItem(atPath: r.chunkPath)
                return nil
            }
            let stem = fileStem(r.started)
            let audio = "Voice notes/audio/\(stem).m4a"
            let file = StubSpeechState.folder.appendingPathComponent("\(stem).aac").path
            try? FileManager.default.removeItem(atPath: file)
            try? FileManager.default.moveItem(atPath: r.chunkPath, toPath: file)
            speech.files[audio] = file
            let message = InkVoiceMessage(
                id: r.id, kind: .voice, atMs: Int64(r.started.timeIntervalSince1970 * 1000), heading: heading(r.started),
                audioPath: audio, photoPath: nil, durationMs: durationMs, lang: "", model: "", text: "",
                transcript: .notStarted, doneMs: 0, message: ""
            )
            add(message, to: r.conversation)
            return message
        }
    }

    func cancelVoiceNote() throws {
        try locked {
            guard let r = speech.recording else { throw StubError.invalid("no voice note is being recorded") }
            speech.recording = nil
            try? FileManager.default.removeItem(atPath: r.chunkPath)
        }
    }

    func voiceNoteRecording() -> Bool {
        locked { speech.recording != nil }
    }

    func audioFileURL(for audioPath: String) -> URL? {
        locked { speech.files[audioPath].map { URL(fileURLWithPath: $0) } }
    }

    func repairVoiceNotes() throws -> [InkVoiceMessage] {
        []
    }

    func addVoiceText(conversation path: String, text: String) throws -> InkVoiceMessage {
        try locked {
            _ = try conversation(path)
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw StubError.invalid("the message is empty") }
            let now = Date()
            let message = InkVoiceMessage(
                id: "v_" + newID("x").dropFirst(2), kind: .text, atMs: Int64(now.timeIntervalSince1970 * 1000),
                heading: heading(now), audioPath: nil, photoPath: nil, durationMs: 0, lang: "", model: "", text: trimmed,
                transcript: .notStarted, doneMs: 0, message: ""
            )
            add(message, to: path)
            return message
        }
    }

    func addVoicePhoto(conversation path: String, sourcePath: String, caption: String) throws -> InkVoiceMessage {
        try locked {
            _ = try conversation(path)
            let now = Date()
            let ext = (sourcePath as NSString).pathExtension.isEmpty ? "jpg" : (sourcePath as NSString).pathExtension
            let photo = "Voice notes/photos/\(fileStem(now)).\(ext)"
            let file = StubSpeechState.folder.appendingPathComponent("\(fileStem(now)).\(ext)").path
            try? FileManager.default.removeItem(atPath: file)
            try? FileManager.default.copyItem(atPath: sourcePath, toPath: file)
            speech.files[photo] = file
            let message = InkVoiceMessage(
                id: "v_" + newID("x").dropFirst(2), kind: .photo, atMs: Int64(now.timeIntervalSince1970 * 1000),
                heading: heading(now), audioPath: nil, photoPath: photo, durationMs: 0, lang: "", model: "",
                text: caption.trimmingCharacters(in: .whitespacesAndNewlines), transcript: .notStarted, doneMs: 0, message: ""
            )
            add(message, to: path)
            return message
        }
    }

    func editVoiceMessage(conversation path: String, id: String, text: String) throws -> InkVoiceMessage {
        try locked {
            var c = try conversation(path)
            guard let i = c.messages.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            c.messages[i].text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            speech.conversations[path] = c
            return refreshed(c.messages[i])
        }
    }

    func deleteVoiceMessage(conversation path: String, id: String) throws {
        try locked {
            var c = try conversation(path)
            guard let i = c.messages.firstIndex(where: { $0.id == id }) else { throw StubError.notFound(id) }
            let m = c.messages.remove(at: i)
            speech.conversations[path] = c
            if let audio = m.audioPath {
                speech.transcripts[audio] = nil
                speech.jobs.removeAll { $0.audioPath == audio }
            }
        }
    }

    func moveVoiceMessage(conversation path: String, id: String, notePath: String?, newTitle: String) throws -> String {
        let message: InkVoiceMessage = try locked {
            let c = try conversation(path)
            guard let m = c.messages.first(where: { $0.id == id }) else { throw StubError.notFound(id) }
            return m
        }
        let target = try notePath ?? createNote(in: "", title: newTitle.isEmpty ? message.heading : newTitle).path
        let note = try openNote(target)
        var piece = ""
        for file in [message.audioPath, message.photoPath].compactMap({ $0 }) { piece += "![[\(file)]]\n" }
        if !message.text.isEmpty { piece += (piece.isEmpty ? "" : "\n") + message.text + "\n" }
        var text = note.text().trimmingCharacters(in: .whitespacesAndNewlines)
        if !text.isEmpty { text += "\n\n" }
        try note.setText(text + piece)
        try note.save()
        try deleteVoiceMessage(conversation: path, id: id)
        return target
    }

    // MARK: Transcripts

    private func requireTranscript(_ audio: String) throws -> InkTranscript {
        guard let t = speech.transcripts[audio] else { throw StubError.notFound("transcript of \(audio)") }
        return t
    }

    func transcript(audioPath: String, pauseMs: UInt64) throws -> InkTranscript? {
        locked { speech.transcripts[audioPath] }
    }

    func editTranscriptCue(audioPath: String, cue: UInt32, text: String, pauseMs: UInt64) throws -> InkTranscript {
        try locked {
            var t = try requireTranscript(audioPath)
            guard Int(cue) < t.cues.count else { throw StubError.invalid("no such cue") }
            let old = t.cues[Int(cue)]
            let tokens = text.split(whereSeparator: \.isWhitespace).map(String.init)
            if tokens.isEmpty {
                t.cues.remove(at: Int(cue))
            } else {
                t.cues[Int(cue)].words = tokens.enumerated().map { i, token in
                    let at = i < old.words.count ? old.words[i].atMs : (old.words.last?.atMs ?? old.startMs)
                    return InkTranscriptWord(text: token, atMs: at, conf: 1, lowConfidence: false)
                }
            }
            for i in t.cues.indices { t.cues[i].index = UInt32(i) }
            speech.transcripts[audioPath] = t
            return t
        }
    }

    func renameTranscriptSpeaker(audioPath: String, key: String, name: String, pauseMs: UInt64) throws -> InkTranscript {
        try locked {
            var t = try requireTranscript(audioPath)
            let shown = name.trimmingCharacters(in: .whitespaces).isEmpty
                ? "Speaker \(key.dropFirst())" : name.trimmingCharacters(in: .whitespaces)
            for i in t.speakers.indices where t.speakers[i].key == key { t.speakers[i].name = shown }
            for i in t.cues.indices where t.cues[i].speaker == key { t.cues[i].speakerName = shown }
            speech.transcripts[audioPath] = t
            return t
        }
    }

    func assignTranscriptSpeaker(audioPath: String, cue: UInt32, key: String, pauseMs: UInt64) throws -> InkTranscript {
        try locked {
            var t = try requireTranscript(audioPath)
            guard Int(cue) < t.cues.count else { throw StubError.invalid("no such cue") }
            let used = t.speakers.compactMap { Int($0.key.dropFirst()) }
            let k = key.isEmpty ? "S\((used.max() ?? 0) + 1)" : key
            if !t.speakers.contains(where: { $0.key == k }) {
                t.speakers.append(InkTranscriptSpeaker(key: k, name: "Speaker \(k.dropFirst())"))
            }
            t.cues[Int(cue)].speaker = k
            t.cues[Int(cue)].speakerName = t.speakers.first { $0.key == k }?.name
            speech.transcripts[audioPath] = t
            return t
        }
    }

    func searchTranscript(audioPath: String, query: String) throws -> [InkTranscriptMatch] {
        locked {
            guard let t = speech.transcripts[audioPath], !query.isEmpty else { return [] }
            var out: [InkTranscriptMatch] = []
            for cue in t.cues {
                for (i, word) in cue.words.enumerated()
                where word.text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil {
                    out.append(InkTranscriptMatch(cue: cue.index, word: UInt32(i), len: 1, atMs: word.atMs))
                }
            }
            return out
        }
    }

    func exportTranscript(audioPath: String, format: InkTranscriptFormat, pauseMs: UInt64) throws -> String {
        try locked { try requireTranscript(audioPath).text + "\n" }
    }

    // MARK: Queue

    func queueTranscription(audioPath: String, options: InkSpeechJobOptions, user: Bool) throws -> InkSpeechJob {
        locked {
            speech.jobs.removeAll { $0.audioPath == audioPath && !($0.state == .running) }
            let job = InkSpeechJob(
                id: "j_" + newID("x").dropFirst(2), audioPath: audioPath,
                state: options.model == "system" ? .queued : .waitingModel, doneMs: 0, durationMs: 0, message: "",
                user: user, options: options
            )
            speech.jobs.append(job)
            return job
        }
    }

    func speechJobs() -> [InkSpeechJob] {
        locked { speech.jobs }
    }

    func speechJob(for audioPath: String) -> InkSpeechJob? {
        locked { speech.jobs.last { $0.audioPath == audioPath } }
    }

    func nextSpeechJob() -> InkSpeechJob? {
        locked {
            guard !speech.paused else { return nil }
            return speech.jobs.filter { $0.state == .queued }.sorted { $0.user && !$1.user }.first
        }
    }

    func speechJobInput(id: String) throws -> InkSpeechJobInput {
        try locked {
            guard let job = speech.jobs.first(where: { $0.id == id }) else { throw StubError.notFound(id) }
            return InkSpeechJobInput(
                audioFile: speech.files[job.audioPath] ?? "",
                pcmFile: StubSpeechState.folder.appendingPathComponent("\(id).pcm").path, fromMs: 0, sampleRate: 16_000
            )
        }
    }

    func runSpeechJob(id: String, engine: InkSpeechEngine?) throws -> InkSpeechJob {
        let input = try speechJobInput(id: id)
        guard var job = locked({ speech.jobs.first { $0.id == id } }) else { throw StubError.notFound(id) }
        func store(_ job: InkSpeechJob) {
            locked {
                if let i = speech.jobs.firstIndex(where: { $0.id == job.id }) { speech.jobs[i] = job }
            }
        }
        guard let engine else {
            job.state = .failed
            job.message = "on-device transcription is not part of this build"
            store(job)
            return job
        }
        guard let data = FileManager.default.contents(atPath: input.pcmFile) else {
            throw StubError.invalid("decode the audio to the job's PCM file first")
        }
        let samples: [Float] = stride(from: 0, to: data.count - 1, by: 2).map { i in
            Float(Int16(bitPattern: UInt16(data[i]) | UInt16(data[i + 1]) << 8)) / 32768
        }
        job.durationMs = UInt64(samples.count / 16)
        var cues: [InkTranscriptCue] = []
        var start = 0
        while start < samples.count {
            let end = min(samples.count, start + 30 * 16_000)
            let offset = UInt64(start / 16)
            let request = InkSpeechRequest(lang: job.options.lang == "auto" ? nil : job.options.lang, prompt: "", translate: false, threads: 1, modelPath: "")
            for segment in try engine.transcribe(samples: Array(samples[start..<end]), request: request) {
                var words: [InkTranscriptWord] = []
                for piece in segment.pieces {
                    let text = piece.text.trimmingCharacters(in: .whitespaces)
                    guard !text.isEmpty else { continue }
                    if piece.text.first?.isWhitespace == true || words.isEmpty {
                        words.append(InkTranscriptWord(text: text, atMs: offset + piece.fromMs, conf: piece.p, lowConfidence: piece.p < 0.5))
                    } else {
                        words[words.count - 1].text += text
                    }
                }
                guard !words.isEmpty else { continue }
                cues.append(InkTranscriptCue(
                    index: UInt32(cues.count), startMs: offset + segment.fromMs, endMs: offset + segment.toMs, speaker: nil,
                    speakerName: nil, lang: segment.lang.isEmpty ? nil : segment.lang, approximate: segment.approximate,
                    newParagraph: cues.isEmpty, words: words
                ))
            }
            start = end
        }
        let transcript = InkTranscript(
            audioPath: job.audioPath, engine: "local", model: job.options.model, lang: job.options.lang, created: "",
            complete: true, doneMs: job.durationMs, durationMs: job.durationMs, cues: cues, speakers: [], filtered: 0
        )
        locked {
            speech.transcripts[job.audioPath] = transcript
            for path in speech.conversations.keys {
                guard let i = speech.conversations[path]?.messages.firstIndex(where: { $0.audioPath == job.audioPath }) else { continue }
                speech.conversations[path]?.messages[i].text = transcript.text
                speech.conversations[path]?.messages[i].lang = cues.first?.lang ?? ""
                speech.conversations[path]?.messages[i].model = job.options.model
            }
        }
        try? FileManager.default.removeItem(atPath: input.pcmFile)
        job.state = cues.isEmpty ? .noSpeech : .done
        job.doneMs = job.durationMs
        store(job)
        return job
    }

    func pauseSpeechJobs() {
        locked { speech.paused = true }
    }

    func resumeSpeechJobs() {
        locked {
            speech.paused = false
            for i in speech.jobs.indices where speech.jobs[i].state == .paused { speech.jobs[i].state = .queued }
        }
    }

    func cancelSpeechJob(id: String) {
        locked { speech.jobs.removeAll { $0.id == id } }
    }

    var speechEngineBuiltIn: Bool { false }

    // MARK: Models

    func speechModels(ramMb: UInt64) -> [InkSpeechModel] {
        let recommended: [String] = ramMb == 0 || ramMb >= 5000
            ? ["large-v3-turbo-q5_0", "small-q5_1", "base-q5_1"]
            : ramMb >= 2500 ? ["small-q5_1", "base-q5_1", "tiny-q5_1"] : ["base-q5_1", "tiny-q5_1", "base.en-q5_1"]
        return stubModels.map { id, tier, size, ram, minRam, english in
            InkSpeechModel(
                id: id, tier: tier, file: "ggml-\(id).bin", sizeMb: size, ramMb: ram, englishOnly: english,
                recommended: recommended.contains(id), fits: ramMb == 0 || ramMb >= minRam, available: false,
                installed: false, downloadBytes: 0, version: nil, newerVersion: nil, lastUsedMs: 0, unused: false,
                license: "MIT"
            )
        }
    }

    func refreshSpeechManifest(baseURL: String?) throws -> UInt64 {
        throw StubError.notFound("the model list is not available")
    }

    func downloadSpeechModel(id: String, ramMb: UInt64, baseURL: String?) throws {
        throw StubError.notFound("the model list is not available; connect and try again")
    }

    func speechModelDownload(id: String) -> InkModelDownload? {
        nil
    }

    func stopSpeechModelDownload(id: String) {}

    func deleteSpeechModel(id: String) throws {}

    func speechModelsDir() throws -> String {
        StubSpeechState.folder.appendingPathComponent("models", isDirectory: true).path
    }

    func speakerModels() -> [InkSpeakerModel] { [] }

    func downloadSpeakerModel(id: String, baseURL: String?) throws {
        throw StubError.notFound("the model list is not available; connect and try again")
    }

    func deleteSpeakerModel(id: String) throws {}

    var speakerLabelsAvailable: Bool { false }

    func mathModels() -> [InkSpeakerModel] { [] }

    func downloadMathModel(id: String, baseURL: String?) throws {
        throw StubError.notFound("the model list is not available; connect and try again")
    }

    func deleteMathModel(id: String) throws {}

    func startLiveTranscript(lang: String, rate: UInt32) throws -> String {
        throw StubError.notFound("on-device transcription is not part of this build")
    }

    func pushLiveAudio(_ samples: [Float], rate: UInt32) {}

    func stepLiveTranscript() throws -> InkLiveTranscript? { nil }

    func setLiveLowPower(_ low: Bool) {}

    @discardableResult func stopLiveTranscript() -> InkLiveTranscript? { nil }
}

extension StubPageBackend: SpeechPageBackend {
    func transcriptRange(ids: [String], rec: String) -> (fromMs: UInt64, toMs: UInt64)? {
        nil
    }
}
