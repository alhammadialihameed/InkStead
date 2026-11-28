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
}
