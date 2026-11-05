// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import XCTest
@testable import Inkstead

/// Voice notes and transcripts (M5, AUD-07 to AUD-11): the stub's speech
/// calls, the decoder the queue uses, and the helpers the views draw from.
final class SpeechTests: XCTestCase {
    private var library: StubLibraryBackend!

    override func setUpWithError() throws {
        StubSpeechState.shared.reset()
        library = StubLibraryBackend()
    }

    override func tearDown() {
        StubSpeechState.shared.reset()
        super.tearDown()
    }

    /// Answers every piece with two words, one of them unsure.
    private final class FakeEngine: InkSpeechEngine, @unchecked Sendable {
        let engineID = "fake"
        var calls = 0

        func transcribe(samples: [Float], request: InkSpeechRequest) throws -> [InkSpeechSegment] {
            calls += 1
            XCTAssertLessThanOrEqual(samples.count, 30 * 16_000)
            return [InkSpeechSegment(fromMs: 0, toMs: 900, lang: "nl", pieces: [
                InkSpeechPiece(text: " Hallo", fromMs: 0, toMs: 400, p: 0.9),
                InkSpeechPiece(text: " wereld", fromMs: 400, toMs: 900, p: 0.3),
            ])]
        }
    }

    /// Writes `seconds` of a tone as a WAV file at `rate`.
    private func tone(seconds: Double, rate: Double = 48_000) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tone-\(UUID().uuidString).wav")
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        let format = try XCTUnwrap(AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false))
        let file = try AVAudioFile(forWriting: url, settings: format.settings)
        let frames = AVAudioFrameCount(seconds * rate)
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        for i in 0..<Int(frames) {
            buffer.floatChannelData![0][i] = 0.3 * sin(Float(i) * 2 * .pi * 440 / Float(rate))
        }
        try file.write(from: buffer)
        return url
    }

    // MARK: Voice notes

    func testInboxComesFirstAndConversationsGetUniqueNames() throws {
        XCTAssertEqual(try library.voiceInbox(), "Voice notes/Inbox.md")
        let biology = try library.createVoiceConversation(title: "Biology")
        let again = try library.createVoiceConversation(title: "Biology")
        XCTAssertEqual(biology.path, "Voice notes/Biology.md")
        XCTAssertEqual(again.path, "Voice notes/Biology (2).md")
        let list = try library.voiceConversations()
        XCTAssertEqual(list.first?.isInbox, true)
        XCTAssertEqual(list.count, 3)
        XCTAssertThrowsError(try library.createVoiceConversation(title: "  "))
    }

    func testTypedMessagesCanBeEditedAndDeleted() throws {
        let inbox = try library.voiceInbox()
        let message = try library.addVoiceText(conversation: inbox, text: "  Report due Friday  ")
        XCTAssertEqual(message.kind, .text)
        XCTAssertEqual(message.text, "Report due Friday")
        let edited = try library.editVoiceMessage(conversation: inbox, id: message.id, text: "Report due Thursday")
        XCTAssertEqual(edited.text, "Report due Thursday")
        XCTAssertEqual(try library.voiceMessages(conversation: inbox).map(\.text), ["Report due Thursday"])
        try library.deleteVoiceMessage(conversation: inbox, id: message.id)
        XCTAssertTrue(try library.voiceMessages(conversation: inbox).isEmpty)
        XCTAssertThrowsError(try library.addVoiceText(conversation: inbox, text: " "))
    }

    func testAShortVoiceNoteIsDropped() throws {
        let start = try library.startVoiceNote(conversation: try library.voiceInbox())
        XCTAssertTrue(library.voiceNoteRecording())
        XCTAssertThrowsError(try library.startVoiceNote(conversation: try library.voiceInbox()))
        XCTAssertNil(try library.finishVoiceNote())
        XCTAssertFalse(library.voiceNoteRecording())
        XCTAssertFalse(FileManager.default.fileExists(atPath: start.chunkPath))
    }

    /// A voice note becomes a message at once; the queue's job turns its
    /// audio into the transcript and the message's text.
    func testVoiceNoteIsTranscribedByAnAppEngine() throws {
        let inbox = try library.voiceInbox()
        let start = try library.startVoiceNote(conversation: inbox)
        try Data(repeating: 0xFF, count: 64).write(to: URL(fileURLWithPath: start.chunkPath))
        Thread.sleep(forTimeInterval: 0.6)
        let message = try XCTUnwrap(try library.finishVoiceNote())
        XCTAssertEqual(message.kind, .voice)
        XCTAssertEqual(message.transcript, .notStarted)
        let audio = try XCTUnwrap(message.audioPath)
        XCTAssertTrue(audio.hasPrefix("Voice notes/audio/"))
        XCTAssertNotNil(library.audioFileURL(for: audio))

        var options = InkSpeechJobOptions()
        options.model = "system"
        let job = try library.queueTranscription(audioPath: audio, options: options, user: true)
        XCTAssertEqual(job.state, .queued)
        XCTAssertEqual(library.nextSpeechJob()?.id, job.id)
        XCTAssertEqual(try library.voiceMessages(conversation: inbox).first?.transcript, .queued)

        // One second of silence at 16 kHz, as the decoder writes it.
        let input = try library.speechJobInput(id: job.id)
        XCTAssertEqual(input.sampleRate, 16_000)
        try Data(count: 32_000).write(to: URL(fileURLWithPath: input.pcmFile))
        let engine = FakeEngine()
        let done = try library.runSpeechJob(id: job.id, engine: engine)
        XCTAssertEqual(done.state, .done)
        XCTAssertEqual(engine.calls, 1)

        let transcript = try XCTUnwrap(try library.transcript(audioPath: audio, pauseMs: 2000))
        XCTAssertEqual(transcript.text, "Hallo wereld")
        XCTAssertEqual(transcript.cues.first?.words.map(\.lowConfidence), [false, true])
        let updated = try XCTUnwrap(try library.voiceMessages(conversation: inbox).first)
        XCTAssertEqual(updated.transcript, .done)
        XCTAssertEqual(updated.text, "Hallo wereld")
        XCTAssertEqual(updated.lang, "nl")
    }

    func testWithoutAnEngineTheStubSaysTranscriptionIsMissing() throws {
        let job = try library.queueTranscription(audioPath: "Courses/Bio.ink/audio/r_1.m4a", options: InkSpeechJobOptions(), user: false)
        XCTAssertEqual(job.state, .waitingModel)
        XCTAssertNil(library.nextSpeechJob())
        let failed = try library.runSpeechJob(id: job.id, engine: nil)
        XCTAssertEqual(failed.state, .failed)
        XCTAssertFalse(failed.message.isEmpty)
        XCTAssertFalse(library.speechEngineBuiltIn)
    }

    func testPausedQueueHandsOutNothing() throws {
        var options = InkSpeechJobOptions()
        options.model = "system"
        _ = try library.queueTranscription(audioPath: "Voice notes/audio/a.m4a", options: options, user: false)
        library.pauseSpeechJobs()
        XCTAssertNil(library.nextSpeechJob())
        library.resumeSpeechJobs()
        XCTAssertNotNil(library.nextSpeechJob())
    }

    func testModelListHasTheCatalogAndRecommendsByMemory() {
        let small = library.speechModels(ramMb: 3000)
        XCTAssertEqual(small.count, 7)
        XCTAssertEqual(Set(small.filter(\.recommended).map(\.id)), ["small-q5_1", "base-q5_1", "tiny-q5_1"])
        XCTAssertFalse(small.first { $0.id == "large-v3-turbo-q5_0" }?.fits ?? true)
        XCTAssertTrue(small.allSatisfy { !$0.installed })
    }

    // MARK: Transcript helpers

    private func sample() -> InkTranscript {
        func w(_ text: String, _ at: UInt64) -> InkTranscriptWord { InkTranscriptWord(text: text, atMs: at, conf: 0.9, lowConfidence: false) }
        return InkTranscript(
            audioPath: "a.m4a", engine: "local", model: "small-q5_1", lang: "nl", created: "", complete: true, doneMs: 5000,
            durationMs: 5000,
            cues: [
                InkTranscriptCue(index: 0, startMs: 0, endMs: 1500, speaker: nil, speakerName: nil, lang: nil, approximate: false,
                                 newParagraph: true, words: [w("Goedemorgen", 0), w("allemaal", 800)]),
                InkTranscriptCue(index: 1, startMs: 3000, endMs: 5000, speaker: nil, speakerName: nil, lang: "ar", approximate: false,
                                 newParagraph: true, words: [w("صباح", 3000), w("الخير", 3600)]),
            ],
            speakers: [], filtered: 0
        )
    }

    func testPositionAndWordRanges() {
        let t = sample()
        XCTAssertEqual(t.text, "Goedemorgen allemaal\n\nصباح الخير")
        XCTAssertEqual(t.position(at: 900)?.cue, 0)
        XCTAssertEqual(t.position(at: 900)?.word, 1)
        XCTAssertEqual(t.position(at: 3700)?.word, 1)
        XCTAssertEqual(t.words(from: 700, to: 3100), [InkWordRef(cue: 0, word: 1), InkWordRef(cue: 1, word: 0)])
    }

    func testTranscriptPanelGroupsCuesIntoPassagesBySpeakerAndPause() {
        func cue(_ i: UInt32, _ from: UInt64, _ speaker: String?, newParagraph: Bool) -> InkTranscriptCue {
            InkTranscriptCue(index: i, startMs: from, endMs: from + 900, speaker: speaker, speakerName: speaker.map { "Speaker \($0)" },
                             lang: nil, approximate: false, newParagraph: newParagraph,
                             words: [InkTranscriptWord(text: "w\(i)", atMs: from, conf: 0.9, lowConfidence: false)])
        }
        var t = sample()
        t.cues = [
            cue(0, 0, "S1", newParagraph: true), cue(1, 1000, "S1", newParagraph: false),
            cue(2, 2000, "S2", newParagraph: false), cue(3, 6000, "S2", newParagraph: true),
        ]
        let passages = TranscriptPanel.paragraphs(t)
        XCTAssertEqual(passages.map(\.cues), [0..<2, 2..<3, 3..<4])
        XCTAssertEqual(passages.map(\.speaker), ["S1", "S2", "S2"])
        XCTAssertEqual(passages[0].startMs, 0)
        XCTAssertEqual(passages[0].endMs, 1900)
        XCTAssertTrue(passages[1].overlaps((fromMs: 2500, toMs: 3000)))
        XCTAssertFalse(passages[2].overlaps((fromMs: 0, toMs: 5000)))
    }

    func testParagraphsTakeTheDirectionOfTheirFirstStrongCharacter() {
        XCTAssertEqual(TranscriptWords.direction(of: "صباح الخير, Ali"), .rightToLeft)
        XCTAssertEqual(TranscriptWords.direction(of: "12 Goedemorgen صباح"), .leftToRight)
        XCTAssertEqual(TranscriptWords.direction(of: "123"), .leftToRight)
    }

    // MARK: Decoding and settings

    /// The queue's decoder writes 16 kHz mono 16-bit PCM, about 32 000 bytes a second.
    func testDecoderWritesSixteenKilohertzPCM() throws {
        let url = try tone(seconds: 1.5)
        let pcm = FileManager.default.temporaryDirectory.appendingPathComponent("decode-\(UUID().uuidString).pcm")
        addTeardownBlock { try? FileManager.default.removeItem(at: pcm) }
        try SpeechQueue.decode(InkSpeechJobInput(audioFile: url.path, pcmFile: pcm.path, fromMs: 500, sampleRate: 16_000))
        let bytes = try XCTUnwrap(FileManager.default.attributesOfItem(atPath: pcm.path)[.size] as? Int)
        XCTAssertEqual(Double(bytes), 32_000, accuracy: 1_600)
    }

    func testSettingsDefaultsAndJobOptions() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "speech-tests-\(UUID().uuidString)"))
        let settings = SpeechSettings(defaults: defaults)
        XCTAssertEqual(settings.recordMode, .hold)
        XCTAssertEqual(settings.when, .now)
        XCTAssertEqual(settings.language, "auto")
        XCTAssertEqual(settings.pauseMs, 2000)
        settings.language = "nl"
        settings.model = "system"
        let options = settings.jobOptions(again: true)
        XCTAssertEqual(options.lang, "nl")
        XCTAssertEqual(options.model, "system")
        XCTAssertTrue(options.again)
        XCTAssertEqual(SpeechSettings(defaults: defaults).language, "nl")
    }

    func testMessagesAreGroupedByDay() throws {
        let model = try XCTUnwrap(VoiceNotesModel(backend: library))
        let expectation = expectation(description: "loaded")
        let inbox = try library.voiceInbox()
        _ = try library.addVoiceText(conversation: inbox, text: "One")
        Thread.sleep(forTimeInterval: 0.01)
        _ = try library.addVoiceText(conversation: inbox, text: "Two")
        Task { @MainActor in
            await model.load()
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 5)
        XCTAssertEqual(model.days.count, 1)
        XCTAssertEqual(model.days.first?.messages.map(\.text), ["One", "Two"])
        XCTAssertEqual(VoiceNotesModel.dayTitle(Date()), SpeechL10n.tr("Today"))
    }

    func testFailureTextDropsTheCorePrefixes() {
        XCTAssertEqual(
            SpeechL10n.failed("invalid argument: transcription: speech recognition is off for Inkstead"),
            SpeechL10n.format("Transcription failed: %@", "Speech recognition is off for Inkstead")
        )
        XCTAssertEqual(SpeechL10n.failed(""), SpeechL10n.tr("Transcription failed"))
    }
}
