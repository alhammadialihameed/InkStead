// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The local graph (classic look) keeps its picture right to left: the nodes sit where the drawn edges end, the same
/// places as in English. Mirrored, a node moved to the other side of the centre and its edge pointed at nothing.
final class GraphRightToLeftUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testTheGraphIsNotMirroredRightToLeft() {
        let english = linkedNodeOffsets(language: "en")
        let arabic = linkedNodeOffsets(language: "ar")
        XCTAssertEqual(english.count, arabic.count, "a different graph: \(english) and \(arabic)")
        XCTAssertFalse(english.isEmpty, "no linked node on the graph")
        for (en, ar) in zip(english, arabic) {
            XCTAssertEqual(en.dx, ar.dx, accuracy: 2, "the node moved right to left: \(en) and \(ar)")
            XCTAssertEqual(en.dy, ar.dy, accuracy: 6, "the node moved right to left: \(en) and \(ar)")
        }
    }

    /// A new note linking to a note not made yet, its graph opened: each other node's offset from the centre.
    @MainActor
    private func linkedNodeOffsets(language: String) -> [CGVector] {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        defer { app.terminate() }
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        let new = app.descendants(matching: .any).matching(identifier: "library.new").firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 15), "New menu not found")
        new.tap()
        app.buttons["new.note"].firstMatch.tap()
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "Markdown editor not shown")
        text.tap()
        text.typeText("See [[Pendulum lab]] ")

        var graphButton = app.descendants(matching: .any)["markdown.graph"].firstMatch
        if !graphButton.waitForExistence(timeout: 2) {
            let more = app.buttons["markdown.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 5), "no More menu")
            more.tap()
            graphButton = app.descendants(matching: .any)["markdown.graph"].firstMatch
        }
        XCTAssertTrue(graphButton.waitForExistence(timeout: 5), "no Graph")
        graphButton.tap()

        let centre = app.descendants(matching: .any)["graph.center"].firstMatch
        XCTAssertTrue(centre.waitForExistence(timeout: 10), "no centre on the graph")
        let nodes = app.descendants(matching: .any).matching(identifier: "graph.node")
        XCTAssertTrue(nodes.firstMatch.waitForExistence(timeout: 10), "no linked node on the graph")
        let c = centre.frame
        return nodes.allElementsBoundByIndex.map { node in
            CGVector(dx: node.frame.midX - c.midX, dy: node.frame.midY - c.midY)
        }
        .sorted { ($0.dx, $0.dy) < ($1.dx, $1.dy) }
    }
}
