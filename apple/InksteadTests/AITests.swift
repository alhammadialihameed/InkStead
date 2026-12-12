// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Summaries, questions and consent (M5, AUD-15 to AUD-17, AUD-20): the
/// insert position, the settings round trip and the consent gate, with the
/// real core when it is linked and with the stub otherwise. Nothing here
/// reaches a network.
final class AITests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-ai-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: folder)
        super.tearDown()
    }

    func testInsertGoesAfterFrontMatterAndTitle() {
        XCTAssertEqual(AIInsert.offset(in: "# T\nbody"), 4)
        XCTAssertEqual(AIInsert.offset(in: "---\na: 1\n---\n# T\nx"), 17)
        XCTAssertEqual(AIInsert.offset(in: "plain"), 0)
        let text = "# Title\nBody"
        let at = AIInsert.offset(in: text)
        XCTAssertEqual(AIInsert.block("> [!summary] S", in: text, at: at), "\n> [!summary] S\n\n")
        XCTAssertEqual(AIInsert.range(ofLine: 1, in: "a\nbc\nd"), NSRange(location: 2, length: 2))
    }

    func testRightToLeftAndLabels() {
        XCTAssertTrue("الخلية تحتوي على نواة".isMostlyRightToLeft)
        XCTAssertFalse("The cell has a nucleus".isMostlyRightToLeft)
        let passage = AIPassage(
            id: "x", n: 1, path: "Courses/Biology.md", kind: .note,
            anchor: AIAnchor(kind: .line, line: 3, heading: "Cells", link: "Courses/Biology#Cells"),
            label: "", text: "", tokens: 1, included: true
        )
        XCTAssertEqual(passage.displayLabel, "Biology › Cells")
    }

    private func library() throws -> (LibraryBackend, AIService) {
        let path = folder.appendingPathComponent("Library", isDirectory: true).path(percentEncoded: false)
        let library = try CoreBridge.openLibrary(path: path)
        let service = try XCTUnwrap((library as? AILibraryBackend)?.ai)
        return (library, service)
    }

    func testSettingsAndEngineRoundTrip() throws {
        let (_, service) = try library()
        var settings = service.settings
        XCTAssertEqual(settings.summaryFormat, .keyPoints)
        settings.consent = .session
        settings.askChunks = 16
        try service.setSettings(settings)
        XCTAssertEqual(service.settings.consent, .session)
        XCTAssertEqual(service.settings.askChunks, 16)

        let config = AIEngineConfig(engine: .ownServer, name: "Laptop", baseURL: "http://192.168.1.5:8080/v1", model: "qwen", adapter: "")
        try service.setEngineConfig(nil, config)
        XCTAssertEqual(service.engineConfig(.summarize).engine, .ownServer)
        XCTAssertEqual(service.engineConfig(nil).baseURL, "http://192.168.1.5:8080/v1")
        XCTAssertFalse(service.keyID(config).isEmpty)
        XCTAssertTrue(service.isOn)
        XCTAssertTrue(service.adapters().contains { $0.name == "anthropic" })

        try service.setEngineConfig(nil, AIEngineConfig())
        XCTAssertFalse(service.isOn)
    }

    func testNoLocalModelMeansKeywordsAndNoLocalEngine() throws {
        let (_, service) = try library()
        // Nothing downloaded: nothing to load, and "Local model" is not available.
        XCTAssertTrue(service.localModels(ramBytes: 8 << 30).allSatisfy { !$0.installed })
        let status = service.loadLocalModels(ramBytes: 8 << 30)
        XCTAssertNil(status.chat)
        XCTAssertNil(status.embed)
        XCTAssertFalse(service.localAvailable)
        XCTAssertNil(service.localModelDownload("none"))
        XCTAssertThrowsError(try service.deleteLocalModel("none"))
        // The question index still builds without an embedding model once AI is on.
        try service.setAIEnabled(true)
        XCTAssertNoThrow(try service.updateIndex())
    }

    #if canImport(InksteadCore)
    func testUnreadableLogIsNotAnEmptyLog() throws {
        let (_, service) = try library()
        XCTAssertTrue(try service.logEntries().isEmpty)
        // A regular file in place of the log directory makes the lookup fail even as root.
        let directory = folder.appendingPathComponent("Library/.inkstead/ai")
        if FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.moveItem(at: directory, to: folder.appendingPathComponent("saved-ai"))
        }
        try Data().write(to: directory)
        XCTAssertThrowsError(try service.logEntries())
    }
    #endif

    func testOffEngineSendsNothing() throws {
        let (library, service) = try library()
        let note = try library.createNote(in: "", title: "Biology")
        XCTAssertThrowsError(try service.prepareSummary(path: note.path, pages: nil, format: nil, key: nil)) { error in
            guard case .notAvailable = error as? AIFailure else { return XCTFail("\(error)") }
        }
        XCTAssertTrue(try service.logEntries().isEmpty)
    }

    /// An external plan needs consent, and "Cancel" sends nothing.
    func testConsentGateCancelSendsNothing() throws {
        let (library, service) = try library()
        let entry = try library.createNote(in: "", title: "Biology")
        let note = try library.openNote(entry.path)
        try note.setText("# Biology\n\nThe cell nucleus holds the genetic material and controls growth.\n")
        try note.save()
        // An address nothing listens on: the test must not need it.
        try service.setEngineConfig(nil, AIEngineConfig(engine: .ownServer, name: "Nowhere", baseURL: "http://127.0.0.1:9/v1", model: "m", adapter: ""))
        let plan = try service.prepareSummary(path: entry.path, pages: nil, format: .short, key: nil)
        XCTAssertTrue(plan.needsConsent)
        XCTAssertTrue(plan.engine.external)
        XCTAssertFalse(plan.passages.isEmpty)
        XCTAssertGreaterThan(plan.tokensToSend, 0)
        XCTAssertTrue(plan.preview.contains("nucleus"))
        XCTAssertThrowsError(
            try service.run(plan, decision: .cancel, cancel: service.newCancel(), onText: { _ in }, onPhase: { _, _ in })
        ) { error in
            XCTAssertEqual(error as? AIFailure, .noConsent)
        }
        XCTAssertTrue(try service.logEntries().isEmpty)
        try service.setEngineConfig(nil, AIEngineConfig())
    }

    /// The stub engine answers from the passages and cites them.
    func testStubSummaryCitesItsPassages() throws {
        let library = StubLibraryBackend.shared
        let service = StubAIService(library: library)
        let entry = try library.createNote(in: "", title: "Stub AI \(UUID().uuidString.prefix(6))")
        let note = try library.openNote(entry.path)
        try note.setText("# Cells\n\nThe nucleus holds DNA. It controls growth.\n\nMitochondria make energy.")
        try service.setEngineConfig(nil, AIEngineConfig(engine: .ownServer, name: "Test", baseURL: "http://127.0.0.1:9/v1", model: "m", adapter: ""))
        let plan = try service.prepareSummary(path: entry.path, pages: nil, format: nil, key: nil)
        XCTAssertTrue(plan.needsConsent)
        var streamed = ""
        let outcome = try service.run(plan, decision: .send, cancel: service.newCancel(), onText: { streamed += $0 }, onPhase: { _, _ in })
        XCTAssertFalse(streamed.isEmpty)
        XCTAssertEqual(outcome.parts.count, 3)
        XCTAssertEqual(outcome.parts[1].refs, [2])
        XCTAssertEqual(service.logEntries().first?.feature, "summarize")
        let md = try XCTUnwrap(service.summaryMarkdown(plan, title: "Summary", links: true))
        XCTAssertTrue(md.contains("> [!summary] Summary"))
    }
}
