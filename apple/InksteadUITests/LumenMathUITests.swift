// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Math in Lumen (`-lumen.math`, Debug builds): the typed formula sheet shows the core's answer and solution as cards,
/// left to right, and its symbol keys as capsules.
final class LumenMathUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testTheAnswerAndTheSolutionShowAsCards() throws {
        let app = try LumenMath.openFormula()
        let field = LumenMath.field(app)
        field.tap()
        field.typeText("2*3+1")
        app.buttons["math.evaluate"].firstMatch.tap()
        let answer = app.descendants(matching: .any)["math.answer"].firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 5), "no answer card")
        XCTAssertTrue(answer.label.contains("= 7"), answer.label)

        LumenMath.replace(field, with: "2x+1=5")
        app.buttons["math.solve"].firstMatch.tap()
        let solution = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "math.answer", "x = 2")).firstMatch
        XCTAssertTrue(solution.waitForExistence(timeout: 5), "no solution card")
        XCTAssertTrue(app.buttons["math.insertResult"].firstMatch.exists, "no Insert result")
    }

    /// Review 3: with the keyboard open the whole solution card comes up above it (it was half under it on an iPhone).
    @MainActor
    func testTheSolutionComesAboveTheKeyboard() throws {
        try solutionAboveTheKeyboard(language: "en")
    }

    @MainActor
    func testTheSolutionComesAboveTheKeyboardInArabic() throws {
        try solutionAboveTheKeyboard(language: "ar")
    }

    @MainActor
    private func solutionAboveTheKeyboard(language: String) throws {
        let app = try LumenMath.openFormula(language: language)
        let field = LumenMath.field(app)
        field.tap()
        field.typeText("3x-4=230")
        app.buttons["math.solve"].firstMatch.tap()
        let solution = app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "math.answer", "x = 78")).firstMatch
        XCTAssertTrue(solution.waitForExistence(timeout: 5), "no solution card")
        let keyboard = app.keyboards.firstMatch
        XCTAssertTrue(keyboard.waitForExistence(timeout: 3), "the keyboard went away")
        // The scroll runs after the card comes.
        let deadline = Date().addingTimeInterval(4)
        while solution.frame.maxY > keyboard.frame.minY + 1, Date() < deadline { Thread.sleep(forTimeInterval: 0.2) }
        XCTAssertLessThanOrEqual(solution.frame.maxY, keyboard.frame.minY + 1,
                                 "the solution card \(solution.frame) is under the keyboard \(keyboard.frame)")
        XCTAssertGreaterThanOrEqual(solution.frame.minY, app.navigationBars.firstMatch.frame.maxY - 1, "the card went under the title")
    }
}

enum LumenMath {
    /// A notebook, then More tools › Formula: the typed formula sheet.
    @MainActor
    static func openFormula(language: String = "en", extra: [String] = []) throws -> XCUIApplication {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        if pad { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.math"] + extra + UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, 1).tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            if allNotes.waitForExistence(timeout: 5) { allNotes.tap() }
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 30), "canvas not shown")
        var insert = app.buttons["insert.formula"].firstMatch
        if !insert.waitForExistence(timeout: 3) {
            let more = app.buttons["tool.more"].firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 5), "no More tools on the Lumen tray")
            more.tap()
            insert = MoreToolsPanel.tile(app, "insert.formula")
            XCTAssertTrue(insert.waitForExistence(timeout: 5), "no Formula in More tools")
        }
        insert.tap()
        XCTAssertTrue(app.buttons["math.symbol.π"].firstMatch.waitForExistence(timeout: 10), "the formula sheet did not open")
        return app
    }

    /// The sheet's formula field, a text field or a text view.
    @MainActor
    static func field(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND (elementType == %d OR elementType == %d)", "math.formula",
            XCUIElement.ElementType.textField.rawValue, XCUIElement.ElementType.textView.rawValue
        )).firstMatch
    }

    @MainActor
    static func replace(_ field: XCUIElement, with text: String) {
        // The formula is left-to-right in every locale. Tap beyond the final
        // digit because the simulator can ignore Command-A in this sheet.
        let previous = field.value as? String ?? ""
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + text)
        XCTAssertEqual(field.value as? String, text)
    }
}

/// Review pictures of Math in Lumen: the typed formula sheet with the answer, then with the solution. Runs only when
/// SCREENSHOT_DIR is set; SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose the look and name the files.
final class LumenMathShotsUITests: XCTestCase {
    private var outputDir: URL!
    private var theme = "light"
    private var language = "en"

    override func setUpWithError() throws {
        continueAfterFailure = false
        let environment = ProcessInfo.processInfo.environment
        guard let dir = environment["SCREENSHOT_DIR"], !dir.isEmpty else {
            throw XCTSkip("SCREENSHOT_DIR is not set: review pictures only")
        }
        outputDir = URL(fileURLWithPath: dir, isDirectory: true)
        try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
        theme = environment["SCREENSHOT_THEME"] ?? "light"
        language = environment["SCREENSHOT_LANGUAGE"] ?? "en"
    }

    @MainActor
    func testCaptureLiveAnswerAndCard() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.math", "-lumen.notebook", "-demo.liveMath", "-ui.theme", theme]
        app.launchArguments += UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            let all = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(all.waitForExistence(timeout: 5))
            all.tap()
        }
        let notebook = app.buttons.matching(identifier: "library.notebook")
            .matching(NSPredicate(format: "label CONTAINS %@", "Live math")).firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20))
        notebook.tap()
        XCTAssertTrue(app.descendants(matching: .any)["editor.mathMode"].firstMatch.waitForExistence(timeout: 20))
        // Arabic formatting isolates the inserted number with FSI and PDI.
        let numbers = ["11", "١١"]
        let suffixes = numbers.flatMap { [" " + $0, "\u{2068}" + $0 + "\u{2069}"] }
        let answer = app.descendants(matching: .any).matching(identifier: "livemath.answer")
            .matching(NSCompoundPredicate(orPredicateWithSubpredicates: suffixes.map {
                NSPredicate(format: "label ENDSWITH %@", $0)
            })).firstMatch
        XCTAssertTrue(answer.waitForExistence(timeout: 60), "Handwriting recognition did not solve the demo line")
        let dismiss = app.buttons["math.hint.dismiss"].firstMatch
        if dismiss.exists {
            try capture("live-hint", app)
            dismiss.tap()
            XCTAssertTrue(dismiss.waitForNonExistence(timeout: 5))
        }
        try capture("live", app)
        answer.tap()
        XCTAssertTrue(app.descendants(matching: .any)["livemath.card"].firstMatch.waitForExistence(timeout: 5))
        try capture("live-card", app)
        let formula = app.buttons["livemath.formula"].firstMatch
        XCTAssertTrue(formula.waitForExistence(timeout: 5))
        formula.tap()
        XCTAssertTrue(app.images["math.handwriting"].firstMatch.waitForExistence(timeout: 20))
        try capture("handwriting", app)
        let change = app.buttons["math.switchInput"].firstMatch
        if change.exists {
            change.tap()
            let typed = LumenMath.field(app)
            XCTAssertTrue(typed.waitForExistence(timeout: 5))
            typed.tap()
            typed.typeText("x+2")
            try capture("typed-instead", app)
            change.tap()
            XCTAssertTrue(app.buttons["math.correctReading"].firstMatch.waitForExistence(timeout: 5))
            app.buttons["math.correctReading"].firstMatch.tap()
            XCTAssertTrue(LumenMath.field(app).exists)
            try capture("correct-reading", app)
        } else {
            XCTAssertTrue(app.descendants(matching: .any)["math.readFailed"].firstMatch.exists)
        }
    }

    @MainActor
    func testCaptureMath() throws {
        let app = try LumenMath.openFormula(language: language, extra: ["-ui.theme", theme])
        let field = LumenMath.field(app)
        field.tap()
        field.typeText("2*3+1")
        app.buttons["math.evaluate"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["math.answer"].firstMatch.waitForExistence(timeout: 5))
        app.swipeDown(velocity: .slow)
        Thread.sleep(forTimeInterval: 1)
        try capture("answer", app)
        LumenMath.replace(field, with: "2x+1=5")
        app.buttons["math.solve"].firstMatch.tap()
        XCTAssertTrue(app.buttons["math.insertResult"].firstMatch.waitForExistence(timeout: 5))
        let solution = app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier == %@ AND label CONTAINS %@", "math.answer", "x = 2")).firstMatch
        XCTAssertTrue(solution.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        try capture("solve", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-math-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
