// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// New flashcard (#185, flow 6): + in Study's title bar opens the Simple form; two typed sides and Add card make a
/// card, the sheet stays for the next one with Undo, a card typed and swiped away comes back (F11), and Advanced is
/// one tap away with its card types. With SCREENSHOT_DIR it saves the screens.
final class StudyNewCardUITests: XCTestCase {
    private var outputDir: URL?
    private var isPad = true

    override func setUpWithError() throws {
        continueAfterFailure = false
        if let dir = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"], !dir.isEmpty {
            outputDir = URL(fileURLWithPath: dir, isDirectory: true)
            try FileManager.default.createDirectory(at: outputDir!, withIntermediateDirectories: true)
        }
    }

    @MainActor
    func testSimpleCardWithTwoTypedSides() throws {
        isPad = UIDevice.current.userInterfaceIdiom == .pad
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed"]
        // English, so Simple and Advanced can be found by their words.
        app.launchArguments += UITestLaunch.fresh(language: "en")
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 10), "app did not start")
        openStudy(app)

        let plus = app.buttons["study.newCard"].firstMatch
        XCTAssertTrue(plus.waitForExistence(timeout: 10), "New flashcard not in Study's title bar")
        plus.tap()
        // Simple is the default: start there even when an earlier run left Advanced.
        let simple = app.buttons["Simple"].firstMatch
        XCTAssertTrue(simple.waitForExistence(timeout: 5), "Simple / Advanced not shown")
        tapSegment(simple, app)

        let front = app.textFields["newCard.front"].firstMatch
        XCTAssertTrue(front.waitForExistence(timeout: 5), "Front not shown")
        let add = app.buttons["newCard.add"].firstMatch
        XCTAssertTrue(add.exists, "Add card not shown")
        XCTAssertFalse(add.isEnabled, "Add card works with empty sides")
        front.tap()
        // Return moves to the back, as the sheet says: no tap on Back, which on the iPad's form sheet can sit under
        // the keyboard, where a tap lands outside the sheet and closes it (r7 iPad: newCard.back gone).
        front.typeText("What does the mitochondrion make?\n")
        let back = app.textFields["newCard.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "Back not shown")
        back.typeText("ATP")
        shot("card-simple", app)
        XCTAssertTrue(add.isEnabled, "Add card stays off with two sides")
        add.tap()

        // The sheet stays, cleared, with the count and Undo.
        let count = app.staticTexts["newCard.count"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 5), "count not shown")
        XCTAssertTrue(count.label.contains("1 card added"), "count says \(count.label)")
        XCTAssertTrue(app.otherElements["library.toast"].firstMatch.waitForExistence(timeout: 3)
            || app.buttons["toast.action"].firstMatch.exists, "no toast after Add card")
        XCTAssertTrue(isEmpty(front), "Front not cleared")
        shot("card-simple-next", app)

        // A second card with Return: Front moves to Back, Back adds it.
        front.tap()
        front.typeText("Osmosis\n")
        back.typeText("Water through a membrane\n")
        XCTAssertTrue(app.staticTexts["newCard.count"].firstMatch.label.contains("2 cards added"),
                      "Return did not add the card: \(app.staticTexts["newCard.count"].firstMatch.label)")

        // Typed and swiped away: the card comes back with +, until Done (F11).
        front.tap()
        front.typeText("Kept")
        swipeAway(app)
        let sheetFront = app.textFields["newCard.front"].firstMatch
        waitHittable(plus)
        plus.tap()
        XCTAssertTrue(sheetFront.waitForExistence(timeout: 5), "sheet not open again")
        XCTAssertEqual(sheetFront.value as? String, "Kept", "the typed card was lost")

        // Advanced is one tap away, with its card types.
        app.buttons["Advanced"].firstMatch.tap()
        XCTAssertTrue(app.buttons["newCard.type.bothWays"].firstMatch.waitForExistence(timeout: 5), "card types not shown")
        XCTAssertTrue(app.buttons["newCard.save"].firstMatch.exists, "Save card not shown")
        shot("card-advanced", app)
        app.buttons["newCard.type.bothWays"].firstMatch.tap()
        app.buttons["newCard.cancel"].firstMatch.tap()
        XCTAssertTrue(app.otherElements["newCard.sheet"].firstMatch.waitForNonExistence(timeout: 5), "sheet did not close")
        waitHittable(plus)
        // Cancel kept nothing; leave Simple as the remembered choice.
        plus.tap()
        XCTAssertTrue(app.buttons["Simple"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(isEmpty(app.textFields["newCard.front"].firstMatch), "Cancel kept the card")
        tapSegment(app.buttons["Simple"].firstMatch, app)
        let done = app.buttons["newCard.done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 5), "Simple did not come back (no Done)")
        done.tap()
    }

    /// A Simple / Advanced segment, scrolled back into view first. With a side focused the sheet scrolls that field
    /// up, and in Advanced the card types push the segments under the bar (b5b iPhone: 'Simple' at y 28.7, the sheet
    /// starting at 62), where a tap does nothing.
    @MainActor
    private func tapSegment(_ segment: XCUIElement, _ app: XCUIApplication) {
        let sheet = app.otherElements["newCard.sheet"].firstMatch
        let scroll = sheet.scrollViews.firstMatch
        for _ in 0..<3 where !(segment.isHittable && segment.frame.minY > sheet.frame.minY + 44) {
            guard scroll.exists else { break }
            // A drag inside the content scrolls it; it starts well below the sheet's top, so it doesn't close it.
            let from = scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            from.press(forDuration: 0.05, thenDragTo: scroll.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
        }
        segment.tap()
    }

    /// Swipes the sheet down from its own top, until it is gone. Not the window's middle: on the open Duo that is the
    /// hinge (r7 Duo open: + was still covered, "sheet not open again"). A first swipe can go to the keyboard.
    @MainActor
    private func swipeAway(_ app: XCUIApplication) {
        let sheet = app.otherElements["newCard.sheet"].firstMatch
        for _ in 0..<3 where sheet.exists {
            let top = sheet.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03))
            top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 500)),
                      withVelocity: .fast, thenHoldForDuration: 0)
            _ = sheet.waitForNonExistence(timeout: 2)
        }
        XCTAssertFalse(sheet.exists, "a swipe down did not close the sheet")
    }

    /// Until `element` can be tapped: a button behind a closing sheet exists but takes no tap.
    @MainActor
    private func waitHittable(_ element: XCUIElement) {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND hittable == true"), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [hittable], timeout: 5), .completed, "\(element) not tappable")
    }

    /// An empty field reads as nothing or as its placeholder.
    @MainActor
    private func isEmpty(_ field: XCUIElement) -> Bool {
        let value = field.value as? String ?? ""
        return value.isEmpty || value == field.placeholderValue
    }

    @MainActor
    private func openStudy(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            // The split view can keep the sidebar hidden, even in landscape (b5b iPad: "Study not in the sidebar").
            LibraryTestSteps.showSidebar(app)
            // Below the fold: the sidebar list scrolls only with a press and a slow drag inside it (SidebarList, r6b).
            let study = SidebarList.row(app, "sidebar.study")
            XCTAssertTrue(study.waitForExistence(timeout: 5), "Study not in the sidebar")
            study.tap()
        } else {
            PhoneTabs.tab(app, 2).tap()
        }
    }

    @MainActor
    private func shot(_ name: String, _ app: XCUIApplication) {
        guard let outputDir else { return }
        let device = isPad ? "ipad" : "iphone"
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = "\(device)-en-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
        try? shot.pngRepresentation.write(to: outputDir.appendingPathComponent("\(device)-en-\(name).png"))
    }
}
