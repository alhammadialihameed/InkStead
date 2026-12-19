// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 5 in Phase 4 (recording, transcript and voice notes against the design, with Ali's R1–R15): the recording
/// card's copy and marks, the recordings list's lines, the playback options' order, "After a recording", moving a
/// passage to a new speaker, and the first speech model's choices.
@MainActor
final class Flow5Phase4Tests: XCTestCase {
    override func setUp() {
        super.setUp()
        StubSpeechState.shared.reset()
    }

    override func tearDown() {
        StubSpeechState.shared.reset()
        super.tearDown()
    }

    // MARK: Recording card and marks (`rec-ipad`, `rec-marked`)

    func testTheMarkToastNamesTheMarksNumberAndTime() {
        XCTAssertEqual(
            RecordingCopy.marked(number: 3, atMs: 768_000),
            AudioL10n.format("Moment %1$lld marked at %2$@. Long press it later to rename it.", 3, AudioTime.clock(768_000))
        )
        XCTAssertTrue(RecordingCopy.marked(number: 3, atMs: 768_000).contains(AudioTime.clock(768_000)))
    }

    // MARK: Recordings in this notebook (`recordings`)

    func testARecordingsLineHasTheDayTheTimeAndTheLength() throws {
        // Compares English strings; the library can be left in another language (TestLanguage).
        TestLanguage.pinEnglish(for: self)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let locale = Locale(identifier: "en_GB")
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 14)))
        let today = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 27, hour: 9, minute: 12)))
        let earlier = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 2, hour: 10, minute: 30)))

        let made = RecordingRowMeta.text(date: today, durationMs: 2_472_000, imported: false, local: true, isPad: true,
                                         now: now, calendar: calendar, locale: locale)
        XCTAssertTrue(made.hasPrefix(AudioL10n.tr("Today")), made)
        XCTAssertTrue(made.hasSuffix(AudioTime.clock(2_472_000)), made)
        XCTAssertEqual(made.components(separatedBy: " · ").count, 2, made)

        let imported = RecordingRowMeta.text(date: earlier, durationMs: 3_125_000, imported: true, local: true, isPad: true,
                                             now: now, calendar: calendar, locale: locale)
        XCTAssertTrue(imported.hasPrefix(AudioL10n.format("Imported, %@", "").trimmingCharacters(in: .whitespaces)), imported)

        // Made on another device and not here yet: the day, where it is, the length.
        let elsewhere = RecordingRowMeta.text(date: earlier, durationMs: 920_000, imported: false, local: false, isPad: true,
                                              now: now, calendar: calendar, locale: locale)
        let parts = elsewhere.components(separatedBy: " · ")
        XCTAssertEqual(parts.count, 3, elsewhere)
        XCTAssertEqual(parts[1], AudioL10n.tr("not on this iPad yet"))
        XCTAssertEqual(parts[2], AudioTime.clock(920_000))
        XCTAssertEqual(RecordingRowMeta.text(date: nil, durationMs: 920_000, imported: false, local: false, isPad: false,
                                             now: now, calendar: calendar, locale: locale),
                       "\(AudioL10n.tr("not on this iPhone yet")) · \(AudioTime.clock(920_000))")
    }

    // MARK: Playback options (`player-options`, R4)

    func testPlaybackOptionsStartWithFollowAndOfferTheDesignsSpeeds() {
        XCTAssertEqual(PlaybackOptions.modeChoices, [.follow, .buildUp, .dimFuture, .off])
        XCTAssertEqual(PlaybackOptions.speedChoices, [0.75, 1, 1.25, 1.5, 2])
        XCTAssertTrue(PlaybackOptions.speedChoices.allSatisfy { AudioSettings.speeds.contains($0) })
    }

    // MARK: After a recording (R2)

    func testAfterARecordingAsksByDefaultAndOnlyAlwaysWaitsForTheCharger() throws {
        let name = "flow5.phase4.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let audio = AudioSettings(defaults: defaults)
        let speech = SpeechSettings(defaults: defaults)
        XCTAssertEqual(audio.afterStop, .ask)
        XCTAssertEqual(AfterStopChoice.allCases.map(\.shortTitle), [AudioL10n.tr("Ask"), AudioL10n.tr("Always"), AudioL10n.tr("Never")])

        SpeechAfterRecording.choose(.always, audio: audio, speech: speech)
        speech.when = .charging
        XCTAssertEqual(audio.afterStop, .always)
        // Leaving Always lets a Transcribe the user asks for run at once again.
        SpeechAfterRecording.choose(.ask, audio: audio, speech: speech)
        XCTAssertEqual(audio.afterStop, .ask)
        XCTAssertEqual(speech.when, .now)
        // The old "Only when I ask" doesn't stay behind Always.
        speech.when = .manual
        SpeechAfterRecording.choose(.always, audio: audio, speech: speech)
        XCTAssertEqual(speech.when, .now)
    }

    // MARK: Speakers (R6)

    private func transcript() -> InkTranscript {
        func cue(_ i: UInt32, _ from: UInt64, _ speaker: String) -> InkTranscriptCue {
            InkTranscriptCue(index: i, startMs: from, endMs: from + 900, speaker: speaker, speakerName: "Speaker \(speaker.dropFirst())",
                             lang: nil, approximate: false, newParagraph: false,
                             words: [InkTranscriptWord(text: "w\(i)", atMs: from, conf: 0.9, lowConfidence: false)])
        }
        return InkTranscript(
            audioPath: "Physics.ink/audio/r1.m4a", engine: "local", model: "base.en", lang: "en", created: "", complete: true,
            doneMs: 4000, durationMs: 4000,
            cues: [cue(0, 0, "S1"), cue(1, 1000, "S1"), cue(2, 2000, "S2"), cue(3, 3000, "S1")],
            speakers: [InkTranscriptSpeaker(key: "S1", name: "Speaker 1"), InkTranscriptSpeaker(key: "S2", name: "Speaker 2")],
            filtered: 0
        )
    }

    func testRenamingOnePassageMovesItToOneNewNamedSpeaker() throws {
        let library = StubLibraryBackend()
        let start = transcript()
        StubSpeechState.shared.transcripts[start.audioPath] = start

        let moved = try TranscriptSpeakerMove.toNewSpeaker(
            [0, 1], named: "Dr. Lewis", in: start, library: library, audioPath: start.audioPath, pauseMs: 2000
        )
        XCTAssertEqual(moved.speakers.count, 3, "one new speaker for the whole passage")
        let added = try XCTUnwrap(moved.speakers.first { $0.key != "S1" && $0.key != "S2" })
        XCTAssertEqual(added.name, "Dr. Lewis")
        XCTAssertEqual(moved.cues.map(\.speaker), [added.key, added.key, "S2", "S1"])
        // The rest of Speaker 1 keeps its name.
        XCTAssertEqual(moved.cues[3].speakerName, "Speaker 1")
    }

    func testNewSpeakerWithoutANameStillMakesOnlyOne() throws {
        let library = StubLibraryBackend()
        let start = transcript()
        StubSpeechState.shared.transcripts[start.audioPath] = start
        let moved = try TranscriptSpeakerMove.toNewSpeaker(
            [0, 1], named: nil, in: start, library: library, audioPath: start.audioPath, pauseMs: 2000
        )
        XCTAssertEqual(moved.speakers.count, 3)
        XCTAssertEqual(Set(moved.cues.prefix(2).map(\.speaker)).count, 1)
    }

    // MARK: First speech model (`speech-first-model`)

    private func model(_ id: String, _ tier: InkSpeechModelTier, size: UInt32, recommended: Bool = false, fits: Bool = true) -> InkSpeechModel {
        InkSpeechModel(id: id, tier: tier, file: "\(id).bin", sizeMb: size, ramMb: size * 2, englishOnly: tier == .english,
                       recommended: recommended, fits: fits, available: true, installed: false, downloadBytes: 0, version: nil,
                       newerVersion: nil, lastUsedMs: 0, unused: false, license: "MIT")
    }

    func testTheFirstModelOffersTwoEnglishModelsAndAccurateThatFit() {
        let all = [
            model("large-v3", .veryAccurate, size: 3100, fits: false),
            model("medium", .accurate, size: 1500),
            model("small.en", .english, size: 466, recommended: true),
            model("base.en", .english, size: 75),
            model("tiny", .veryFast, size: 40),
        ]
        let choices = FirstSpeechModels.choices(all)
        XCTAssertEqual(choices.map(\.id), ["base.en", "small.en", "medium"])
        XCTAssertTrue(FirstSpeechModels.detail(choices[0]).hasSuffix(SpeechL10n.tr("quick, fewer details")))
        XCTAssertTrue(FirstSpeechModels.detail(choices[1]).hasSuffix(SpeechL10n.tr("good for lectures")))
        XCTAssertTrue(FirstSpeechModels.detail(choices[2]).hasSuffix(SpeechL10n.tr("accents and Arabic dialects, slower")))
    }

    // MARK: Voice note sheets (`voice-retranscribe-ipad`, `voice-edit-ipad`, R15)

    func testTranscribeAgainHandsOnlyTheChosenOverride() {
        XCTAssertTrue(RetranscribeChoice.overrides(.same, model: "medium", language: "ar") == (nil, nil))
        XCTAssertTrue(RetranscribeChoice.overrides(.model, model: "medium", language: "ar") == (nil, "medium"))
        XCTAssertTrue(RetranscribeChoice.overrides(.language, model: "medium", language: "ar") == ("ar", nil))
        XCTAssertEqual(RetranscribeChoice.allCases, [.same, .model, .language])
    }

    func testAnotherModelSaysWhatItDownloads() {
        let accurate = model("medium", .accurate, size: 1500)
        XCTAssertEqual(RetranscribeChoice.modelLine(accurate), SpeechL10n.format(
            "%1$@ · %2$@ to download", accurate.tierTitle,
            ByteCountFormatter.string(fromByteCount: 1_500_000_000, countStyle: .file)
        ))
        var here = accurate
        here.installed = true
        XCTAssertEqual(RetranscribeChoice.modelLine(here), accurate.tierTitle)
    }

    func testTheEditSheetsLineIsTheMessagesLine() {
        let message = InkVoiceMessage(
            id: "m1", kind: .voice, atMs: 1_795_000_000_000, heading: "", audioPath: "Voice notes/a.m4a", photoPath: nil,
            durationMs: 42_000, lang: "en", model: "base.en", text: "Ten swings", transcript: .done, doneMs: 42_000, message: ""
        )
        let parts = VoiceMeta.line(message).components(separatedBy: " · ")
        XCTAssertEqual(parts, [VoiceNotesModel.time(message.date), SpeechSettings.languageName("en"), SpeechL10n.tr("On device")])
        var waiting = message
        waiting.transcript = .queued
        waiting.lang = ""
        XCTAssertEqual(VoiceMeta.line(waiting), VoiceNotesModel.time(message.date))
    }

    // MARK: Owner answers A5-2, A5-3

    func testStorageRunningOutOffersTheTrashAndOtherNoticesNothing() {
        var opened = false
        let storage = RecordingNotice.toast("full", offersTrash: true) { opened = true }
        XCTAssertEqual(storage.actionTitle, AudioL10n.tr("Free up space"))
        storage.perform?()
        XCTAssertTrue(opened, "Free up space does not open the Trash")
        let other = RecordingNotice.toast("The recording reached 8 hours and stopped.", offersTrash: false) { opened = false }
        XCTAssertNil(other.actionTitle)
        XCTAssertNil(other.perform)
    }

    func testSpeechSettingsOfferTheSystemRecognizerAndNoOwnKeyYet() {
        XCTAssertFalse(SpeechEngine.ownKeySupported)
        XCTAssertEqual(SpeechEngine.shown, [.model, .system])
    }
}
