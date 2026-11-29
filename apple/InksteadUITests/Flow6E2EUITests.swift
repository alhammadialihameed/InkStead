// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 6 end to end, flashcards and study, on an iPad (landscape) and an iPhone, in the prototype's order:
///
/// - Home → Make → Review → Stats: Study's home, + New flashcard (Simple, two typed sides, Add card, Done), Start, a
///   card missed and the rest known, the summary with Review the cards you missed, that review, then Statistics over
///   7 days. On both.
/// - Make A1 → Review A3: a word written on a page, Lasso picks cards and the card panel, then the card in a session
///   with its page beside it. iPad: the lasso's card maker is the iPad's (iPhone: notes and typed cards).
///
/// Branches walked elsewhere: tape cards (Tape A2/A3) and the missed cards in the summary in StudyMakeUITests, the
/// Advanced card types and a swiped-away card in StudyNewCardUITests, the timer and focus mode in StudyTimerUITests.
final class Flow6E2EUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testFlow6NewCardSessionMissedCardsAndStatistics() {
        let app = launch(["-demo.seed"])
        openStudy(app)

        // Home: + New flashcard, Simple, two typed sides.
        let plus = app.buttons["study.newCard"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "New flashcard not in Study's title bar")
        XCTAssertTrue(app.buttons["study.start"].firstMatch.exists, "no Start on Study's home")
        plus.tap()
        let simple = app.buttons["Simple"].firstMatch
        XCTAssertTrue(simple.waitForExistence(timeout: 5), "Simple / Advanced not shown")
        if !simple.isSelected { simple.tap() }
        let front = app.textFields["newCard.front"].firstMatch
        XCTAssertTrue(front.waitForExistence(timeout: 5), "Front not shown")
        front.tap()
        // Return moves to the back, as the sheet says.
        front.typeText("What does the mitochondrion make?\n")
        let back = app.textFields["newCard.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Back not shown")
        back.typeText("ATP")
        let add = app.buttons["newCard.add"].firstMatch
        XCTAssertTrue(add.isEnabled, "Add card stays off with two sides")
        add.tap()
        let count = app.staticTexts["newCard.count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5), "no count after Add card")
        XCTAssertTrue(count.label.contains("1 card added"), "count says \(count.label)")
        app.buttons["newCard.done"].firstMatch.tap()
        XCTAssertTrue(app.otherElements["newCard.sheet"].firstMatch.waitForNonExistence(timeout: 5), "Done left the sheet")

        // Review: one card missed, the rest known, until the summary.
        let start = app.buttons["study.start"].firstMatch
        XCTAssertTrue(waitHittable(start), "Start not shown after the new card")
        start.tap()
        let flip = app.buttons["study.flip"].firstMatch
        XCTAssertTrue(flip.waitForExistence(timeout: 10), "the session did not start")
        let done = app.buttons["study.done"].firstMatch
        studyUntilDone(app, missOne: true)
        XCTAssertTrue(done.waitForExistence(timeout: 10), "summary not shown")

        // The summary's Review the cards you missed, studied to the end.
        let missed = app.buttons["study.reviewMissed"].firstMatch
        XCTAssertTrue(missed.exists, "Review the cards you missed not in the summary")
        missed.tap()
        XCTAssertTrue(flip.waitForExistence(timeout: 10) || done.exists, "the missed cards did not open")
        studyUntilDone(app, missOne: false)
        XCTAssertTrue(done.waitForExistence(timeout: 10), "the review of the missed cards did not end")
        done.tap()

        // Stats: the second tab, over 7 days.
        let statistics = app.buttons["study.tab.statistics"].firstMatch
        XCTAssertTrue(statistics.waitForExistence(timeout: 5), "Statistics tab not shown")
        statistics.tap()
        let week = app.buttons["stats.range.7"].firstMatch
        XCTAssertTrue(week.waitForExistence(timeout: 5), "no 7 days in the statistics")
        week.tap()
        XCTAssertTrue(week.isSelected, "7 days did not get picked")
    }

    @MainActor
    func testFlow6CardFromALassoIsReviewedWithItsPage() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "Lasso picks cards is the iPad's card maker")
        // The simulator has no Apple Pencil: the finger writes.
        let app = launch(["-pen.fingerDrawing", "always"])

        // Make A1: a word on a new page, Lasso picks cards, a tap on the ink opens the card panel.
        EditorPage.openNewNotebook(app)
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")
        EditorPage.point(app, canvas, 0.3, 0.2).press(forDuration: 0.1, thenDragTo: EditorPage.point(app, canvas, 0.55, 0.22))
        sleep(1)
        let lassoCards = app.buttons["editor.lassoCards"].firstMatch
        XCTAssertTrue(lassoCards.waitForExistence(timeout: 5), "Lasso picks cards not in the title bar")
        lassoCards.tap()
        EditorPage.point(app, canvas, 0.42, 0.21).tap()
        var answer = app.textFields["card.answerText"].firstMatch
        if !answer.waitForExistence(timeout: 5) { answer = app.textViews["card.answerText"].firstMatch }
        XCTAssertTrue(answer.waitForExistence(timeout: 5), "the lasso did not open the card panel")
        answer.tap()
        answer.typeText("The pendulum")
        app.buttons["card.save"].firstMatch.tap()
        sleep(2)

        // Review A3: the card in a session, its page beside it, then the session to its end.
        app.buttons["editor.back"].firstMatch.tap()
        openStudy(app)
        let start = app.buttons["study.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10), "study overview not shown")
        start.tap()
        let flip = app.buttons["study.flip"].firstMatch
        let done = app.buttons["study.done"].firstMatch
        var sawPage = false
        for _ in 0..<40 where !done.exists {
            guard flip.waitForExistence(timeout: 5) else { continue }
            if !sawPage, app.buttons["study.fromHandwriting"].exists {
                app.buttons["study.sourceButton"].firstMatch.tap()
                XCTAssertTrue(app.otherElements["study.source"].firstMatch.waitForExistence(timeout: 5), "the card's page did not show")
                app.buttons["study.source.close"].firstMatch.tap()
                sawPage = true
            }
            flip.tap()
            let easy = app.buttons["study.rate.4"].firstMatch
            if easy.waitForExistence(timeout: 3) { easy.tap() }
        }
        XCTAssertTrue(sawPage, "the lasso's card did not show its page")
        XCTAssertTrue(done.waitForExistence(timeout: 10), "summary not shown")
        done.tap()
    }

    // MARK: Steps

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        // English, so Simple can be found by its word.
        app.launchArguments += extra + UITestLaunch.fresh(language: "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 10) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "app did not start")
        return app
    }

    @MainActor
    private func openStudy(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            let study = SidebarList.row(app, "sidebar.study")
            XCTAssertTrue(study.waitForExistence(timeout: 5), "Study not in the sidebar")
            study.tap()
        } else {
            // Tabs by position, so this works in every language.
            PhoneTabs.tab(app, 2).tap()
        }
    }

    /// Flips and rates until the summary: Again on the first card when `missOne`, Easy on every other one (a new card
    /// rated Easy graduates at once, so the session ends). The missed cards again are practice, rated Wrong or Right
    /// only (study.rate.1 and study.rate.3, ReviewSession): Right there (b13 iPhone and iPad: no Easy, the run stalled).
    @MainActor
    private func studyUntilDone(_ app: XCUIApplication, missOne: Bool) {
        let flip = app.buttons["study.flip"].firstMatch
        let done = app.buttons["study.done"].firstMatch
        let easy = app.buttons["study.rate.4"].firstMatch
        let right = app.buttons["study.rate.3"].firstMatch
        let again = app.buttons["study.rate.1"].firstMatch
        var missedOne = !missOne
        for _ in 0..<40 where !done.exists {
            if flip.waitForExistence(timeout: 3) { flip.tap() }
            guard again.waitForExistence(timeout: 3) else { continue }
            let rating = !missedOne ? again : easy.exists ? easy : right
            rating.tap()
            missedOne = true
        }
    }

    /// Until `element` can be tapped: a button behind a closing sheet exists but takes no tap.
    @MainActor
    private func waitHittable(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if element.exists, element.isHittable { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return element.exists && element.isHittable
    }
}
