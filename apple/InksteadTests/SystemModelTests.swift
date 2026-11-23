// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// AUD-23: the messages the core sends become the Foundation Models
/// session's instructions and prompt. The model itself is not called here.
final class SystemModelTests: XCTestCase {
    func testSystemMessagesBecomeInstructions() {
        let p = SystemModelPrompt(messages: [
            (role: "system", content: "You summarize."),
            (role: "user", content: "[1] (Cells)\nThe nucleus."),
        ])
        XCTAssertEqual(p.instructions, "You summarize.")
        XCTAssertEqual(p.prompt, "[1] (Cells)\nThe nucleus.")
    }

    func testEarlierTurnsKeepTheirRoles() {
        let p = SystemModelPrompt(messages: [
            (role: "system", content: "S"),
            (role: "user", content: "Q1"),
            (role: "assistant", content: "A1"),
            (role: "user", content: "Q2"),
        ])
        XCTAssertEqual(p.prompt, "Question: Q1\n\nAnswer: A1\n\nQuestion: Q2")
    }

    func testStubListsTheBuiltInViews() {
        let service = StubAIService(library: StubLibraryBackend.shared)
        XCTAssertEqual(service.viewSpecs().count, 12)
        XCTAssertEqual(service.viewSpecs().first?.view, "overview")
        XCTAssertEqual(service.viewsSettings, AIViewsSettings())
    }
}
