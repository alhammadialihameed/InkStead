// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AUD-22: AI features are off by default, each feature has its own
/// switch, and Writing Tools follow the switch. Uses the stub service; the
/// core's own tests cover the synced settings.
final class AISwitchTests: XCTestCase {
    func testOffByDefaultAndEveryFeatureHidden() {
        let service = StubAIService(library: StubLibraryBackend.shared)
        let state = service.aiState
        XCTAssertFalse(state.enabled)
        XCTAssertTrue(state.showCard)
        for feature in AISwitch.allCases {
            XCTAssertFalse(state.shows(feature), feature.rawValue)
        }
        XCTAssertFalse(AIWritingTools.allowed)
    }

    func testOneSwitchHidesExactlyItsFeature() throws {
        let service = StubAIService(library: StubLibraryBackend.shared)
        try service.setAIEnabled(true)
        try service.setFeatureSwitch(.noteViews, false)
        let state = service.aiState
        XCTAssertFalse(state.shows(.noteViews))
        for feature in AISwitch.allCases where feature != .noteViews {
            XCTAssertTrue(state.shows(feature), feature.rawValue)
        }
        XCTAssertTrue(AIWritingTools.allowed)
        try service.setFeatureSwitch(.writingTools, false)
        XCTAssertFalse(AIWritingTools.allowed)
        try service.setAIEnabled(false)
        XCTAssertFalse(service.aiState.shows(.summaries))
    }

    func testManagedSettingHidesTheSwitch() throws {
        let service = StubAIService(library: StubLibraryBackend.shared)
        try service.setAIEnabled(true)
        service.setManagedOff(true)
        XCTAssertTrue(service.aiState.managedOff)
        XCTAssertFalse(service.aiState.enabled)
        XCTAssertFalse(service.aiState.showCard)
        XCTAssertThrowsError(try service.setAIEnabled(true))
    }

    func testSummariesNeedTheirSwitch() throws {
        let library = StubLibraryBackend.shared
        let service = StubAIService(library: library)
        let entry = try library.createNote(in: "", title: "Switch \(UUID().uuidString.prefix(6))")
        try library.openNote(entry.path).setText("# Cells\n\nThe nucleus holds DNA.")
        try service.setEngineConfig(nil, AIEngineConfig(engine: .ownServer, name: "T", baseURL: "http://127.0.0.1:9/v1", model: "m", adapter: ""))
        // A library that chose an engine before AUD-22 keeps AI on.
        XCTAssertTrue(service.aiState.enabled)
        try service.setFeatureSwitch(.summaries, false)
        XCTAssertThrowsError(try service.prepareSummary(path: entry.path, pages: nil, format: nil, key: nil))
        XCTAssertNil(AIFeature.transcribe.aiSwitch)
    }

    func testRawValuesAreTheCoreNames() {
        XCTAssertEqual(
            AISwitch.allCases.map(\.rawValue),
            ["summaries", "ask", "noteViews", "askSelection", "askRecording", "listen", "generateCards", "writingTools"])
    }
}
