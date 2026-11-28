// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AUD-25, Ask during a recording: the answer's moment, the core's "live transcript is off" and the footer.
final class AskRecordingTests: XCTestCase {
    // These compare English strings; the in-app language is a synced setting that an Arabic UI run can leave behind.
    private var languageBefore = AppLanguage.system

    override func setUp() {
        super.setUp()
        languageBefore = AppSettings.shared.language
        AppSettings.shared.setLanguage(.en)
    }

    override func tearDown() {
        AppSettings.shared.setLanguage(languageBefore)
        super.tearDown()
    }

    func testTheMomentReadsAsAClock() {
        XCTAssertEqual(AskRecordingText.moment(492_000), "at 8:12")
        XCTAssertEqual(AskRecordingText.moment(0), "at 0:00")
    }

    func testTheCoresLiveTranscriptMessageOffersToTurnItOn() {
        XCTAssertTrue(AskRecordingText.needsLiveTranscript("The live transcript is off. Turn it on to ask."))
        XCTAssertFalse(AskRecordingText.needsLiveTranscript("The live transcript is paused for low battery."))
        XCTAssertFalse(AskRecordingText.needsLiveTranscript("network: timed out"))
    }

    func testTheFooterSaysWhereTheQuestionGoes() {
        XCTAssertEqual(AskRecordingText.footer(external: false, engine: "Local model"), "From the transcript so far · on this device")
        XCTAssertEqual(AskRecordingText.footer(external: true, engine: "My server"), "From the transcript so far · sent to My server")
    }

    func testTheTranscriptSitsNextToTheAudio() {
        XCTAssertEqual(PendingRecordingQuestions.transcriptPath(ofAudio: "Lab.ink/audio/r_1.m4a"), "Lab.ink/audio/r_1.vtt")
    }

    func testAFinishedJobFindsItsRecordingsQuestions() {
        let pending = PendingRecordingQuestions.Pending(notebookPath: "Lab.ink", recordingID: "r_1",
                                                        audioPath: "Lab.ink/audio/r_1.m4a", questions: [])
        XCTAssertTrue(PendingRecordingQuestions.matches(pending, audioPath: "Lab.ink/audio/r_1.m4a"))
        XCTAssertTrue(PendingRecordingQuestions.matches(pending, audioPath: "Physics/Lab.ink/audio/r_1.m4a"))
        XCTAssertFalse(PendingRecordingQuestions.matches(pending, audioPath: "Lab.ink/audio/r_2.m4a"))
        var unsaved = pending
        unsaved.audioPath = nil
        XCTAssertFalse(PendingRecordingQuestions.matches(unsaved, audioPath: "Lab.ink/audio/r_1.m4a"), "before Stop nothing matches")
    }

    func testQuestionsWaitInTheirFileUntilWritten() {
        let id = "test-\(UUID().uuidString)"
        defer { PendingRecordingQuestions.remove(id) }
        let q = PendingRecordingQuestions.Question(question: "Deadline?", answer: "Friday.", atMs: 492_000)
        PendingRecordingQuestions.record(recordingID: id, notebookPath: "Lab.ink", questions: [q])
        PendingRecordingQuestions.recordingSaved(recordingID: id, audioPath: "Lab.ink/audio/\(id).m4a")
        let kept = PendingRecordingQuestions.load(id)
        XCTAssertEqual(kept?.questions, [q])
        XCTAssertEqual(kept?.audioPath, "Lab.ink/audio/\(id).m4a")
        PendingRecordingQuestions.remove(id)
        XCTAssertNil(PendingRecordingQuestions.load(id))
    }

    func testNoPlainFileRemainsAfterTheQuestionsAreWritten() throws {
        let id = "flush-\(UUID().uuidString)"
        let audio = "Lab.ink/audio/\(id).m4a"
        let q = PendingRecordingQuestions.Question(question: "Deadline?", answer: "Friday.", atMs: 492_000)
        PendingRecordingQuestions.record(recordingID: id, notebookPath: "Lab.ink", questions: [q])
        PendingRecordingQuestions.recordingSaved(recordingID: id, audioPath: audio)
        let file = PendingRecordingQuestions.file(id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path), "the questions are not kept until the transcript")
        XCTAssertEqual(try file.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true)

        var written: [AIRecordingQuestion] = []
        PendingRecordingQuestions.transcriptMade(audioPath: audio, kept: { _ in [] }) { path, questions in
            XCTAssertEqual(path, "Lab.ink/audio/\(id).vtt")
            written = questions
        }
        XCTAssertEqual(written, [AIRecordingQuestion(question: "Deadline?", answer: "Friday.", atMs: 492_000)])
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "a plain file stayed after the flush")
        XCTAssertNil(PendingRecordingQuestions.load(id))
    }

    func testAnEncryptedNotebooksQuestionsNeverReachTheDisk() {
        let id = "private-\(UUID().uuidString)"
        defer { PendingRecordingQuestions.remove(id) }
        let q = PendingRecordingQuestions.Question(question: "Diagnosis?", answer: "Private.", atMs: nil)
        PendingRecordingQuestions.record(recordingID: id, notebookPath: "Journal.ink", questions: [q], private: true)
        PendingRecordingQuestions.recordingSaved(recordingID: id, audioPath: "Journal.ink/audio/\(id).m4a")
        XCTAssertFalse(FileManager.default.fileExists(atPath: PendingRecordingQuestions.file(id).path), "written to disk")
        XCTAssertEqual(PendingRecordingQuestions.load(id)?.questions, [q], "not kept in memory")
        XCTAssertEqual(PendingRecordingQuestions.load(id)?.inMemoryOnly, true)
    }

    /// A notebook recording feeds the live transcript only while Ask can be shown and the setting is on, and never
    /// while a voice note holds the core's one live transcript.
    func testANotebookRecordingFeedsTheLiveTranscriptOnlyWhenAskCanUseIt() {
        let wants = RecordingController.wantsLiveTranscript
        XCTAssertTrue(wants(true, true, true, false))
        XCTAssertFalse(wants(false, true, true, false), "fed without a recording")
        XCTAssertFalse(wants(true, false, true, false), "fed while Ask is not shown (AI or its switch off)")
        XCTAssertFalse(wants(true, true, false, false), "fed with Settings › Speech › Live transcript off")
        XCTAssertFalse(wants(true, true, true, true), "fed while a voice note records")
    }

    @MainActor
    func testNothingIsFedWithoutARecordingRunning() {
        let controller = RecordingController()
        controller.updateLiveTranscript(true, speech: StubLibraryBackend())
        XCTAssertFalse(controller.feedsLiveTranscript, "the live transcript started with no recording")
        controller.updateLiveTranscript(false, speech: nil)
        XCTAssertFalse(controller.feedsLiveTranscript)
    }
}

