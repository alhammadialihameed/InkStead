// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AUD-25, Ask during a recording: the answer's moment, the core's "live transcript is off" and the footer.
final class AskRecordingTests: XCTestCase {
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
}
