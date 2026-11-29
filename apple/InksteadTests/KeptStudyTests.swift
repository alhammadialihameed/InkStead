// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 6 kept rows: Revert to defaults keeps the preset's own things, and the timer presets show their minutes.
@MainActor
final class KeptStudyTests: XCTestCase {
    func testRevertKeepsTheNameTheDecksAndTraining() {
        let preset = StudyPresetEntry(name: "Default", w: [0.4, 1.2], retention: 0.8, decks: ["Biology"], newPerDay: 5,
                                      reviewsPerDay: 50, learningSteps: [5], relearningSteps: [30], maxInterval: 100,
                                      order: "new-first", buttons: 2, autoTrain: false, trainedAtMs: 7,
                                      errorBefore: 0.06, errorAfter: 0.04)
        let reverted = DeckPresetsSheet.reverted(preset)
        XCTAssertEqual(reverted.name, "Default")
        XCTAssertEqual(reverted.decks, ["Biology"])
        XCTAssertEqual(reverted.w, [0.4, 1.2], "what training learned stays")
        XCTAssertEqual(reverted.trainedAtMs, 7)
        XCTAssertEqual(reverted.order, "reviews-first")
        XCTAssertEqual(reverted.buttons, 4)
        XCTAssertEqual(reverted.newPerDay, 20)
        XCTAssertEqual(reverted.reviewsPerDay, 200)
        XCTAssertEqual(reverted.retention, 0.9, accuracy: 0.0001)
        XCTAssertEqual(reverted.learningSteps, [1, 10])
        XCTAssertEqual(reverted.relearningSteps, [10])
        XCTAssertEqual(reverted.maxInterval, 36_500)
        XCTAssertTrue(reverted.autoTrain)
    }

    func testTheTimerPresetsAreTheCoresPhases() {
        XCTAssertEqual(TimerPreset.allCases.map(\.rawValue), ["focus", "short-break", "long-break", "stopwatch"])
        var settings = TimerSettingsInfo()
        settings.focusMin = 50
        XCTAssertTrue(TimerPreset.focus.title(settings).contains("50"))
    }
}
