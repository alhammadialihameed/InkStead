// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Security review of AUD-22: with AI off, Writing Tools are off in every text field Inkstead makes,
/// not only in Markdown notes.
@MainActor
final class WritingToolsSwitchTests: XCTestCase {
    private func turn(_ on: Bool) {
        var state = AIState()
        state.enabled = on
        AIWritingTools.update(state)
    }

    override func tearDown() {
        turn(false)
        super.tearDown()
    }

    private func object() -> InkObject {
        InkObject(id: "o-1", kind: .unknown, layer: "l-main", z: "a0", x: 0, y: 0, w: 10, h: 10, rot: 0,
                  locked: false, group: nil, link: nil, json: "{}", path: [])
    }

    func testTextBoxesAndTableCellsFollowTheSwitch() {
        turn(false)
        XCTAssertEqual(TextBoxEditorView(object: object(), cell: nil, text: "", rightToLeft: false).writingToolsBehavior, .none)
        XCTAssertEqual(TextBoxEditorView(object: object(), cell: "r0c0", text: "", rightToLeft: false).writingToolsBehavior, .none)
    }

    func testATextViewFollowsTheSwitchWhileItLives() {
        turn(false)
        let view = UITextView()
        view.followAIWritingTools()
        XCTAssertEqual(view.writingToolsBehavior, .none)
        turn(true)
        // The change is posted on the main queue and delivered to the observer on OperationQueue.main.
        let changed = expectation(description: "switch")
        DispatchQueue.main.async {
            OperationQueue.main.addOperation { changed.fulfill() }
        }
        wait(for: [changed], timeout: 1)
        XCTAssertEqual(view.writingToolsBehavior, .default)
    }

    func testSwiftUIFieldsGetTheBehaviourOfTheSwitch() {
        XCTAssertEqual(AIWritingTools.swiftUIBehavior(allowed: false), .disabled)
        XCTAssertEqual(AIWritingTools.swiftUIBehavior(allowed: true), .automatic)
    }
}
