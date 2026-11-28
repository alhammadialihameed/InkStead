// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Version history from a notebook (M8, ORG-12): a version row opens its preview, where "Show changes" is. On the
/// iPad the sheet is a form sheet, whose size class can read regular while the versions load and compact after; a
/// row then opened nothing (E hand check, 28 Nov). On the iPhone the preview is pushed.
final class VersionHistoryUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testAVersionRowOpensItsPreviewWithShowChanges() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"] + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()

        // A stroke, then Back: closing the notebook saves a version of the changed page.
        var canvas = PhoneLibrary.openNotebook(app)
        EditorPage.point(app, canvas, 0.3, 0.75).press(forDuration: 0.05, thenDragTo: EditorPage.point(app, canvas, 0.6, 0.76))
        Thread.sleep(forTimeInterval: 1)
        let back = app.buttons["editor.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "no Back in the editor")
        back.tap()
        // The version is saved in the background as the notebook closes.
        Thread.sleep(forTimeInterval: 2)
        canvas = PhoneLibrary.openNotebook(app)
        XCTAssertTrue(canvas.exists)

        openHistory(app)
        let row = app.descendants(matching: .any).matching(identifier: "history.version").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 15), "no version in the history")
        row.tap()

        let showChanges = app.descendants(matching: .any).matching(identifier: "history.showChanges").firstMatch
        XCTAssertTrue(showChanges.waitForExistence(timeout: 10), "the version row did not open its preview")
        XCTAssertTrue(app.descendants(matching: .any)["history.preview"].firstMatch.exists, "no preview")
        XCTAssertTrue(showChanges.isHittable, "Show changes can't be tapped")
        showChanges.tap()
        // Still in the preview, with the plain text now (the chip switches between the two).
        XCTAssertTrue(app.descendants(matching: .any)["history.preview"].firstMatch.waitForExistence(timeout: 5),
                      "the preview closed after Show changes")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "version-history-preview"
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// The editor's More menu, scrolled to Version history, which sits near its end.
    @MainActor
    private func openHistory(_ app: XCUIApplication) {
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the editor")
        more.tap()
        let menu = app.descendants(matching: .any).matching(identifier: "editor.moreMenu").firstMatch
        let history = app.buttons["editor.history"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "More did not open")
        var tries = 0
        while !history.isHittable, tries < 8, menu.exists {
            menu.swipeUp(velocity: .slow)
            tries += 1
        }
        XCTAssertTrue(history.isHittable, "no Version history in More")
        history.tap()
        XCTAssertTrue(app.descendants(matching: .any)["history.timeline"].firstMatch.waitForExistence(timeout: 10),
                      "the version history did not open")
    }
}
