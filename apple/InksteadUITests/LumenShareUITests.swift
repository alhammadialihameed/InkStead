// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Share and export in Lumen (`-lumen.share`, Debug builds): the notebook's and the PDF's export sheets pick the
/// format on tiles, and a finished notebook export shows its file and opens the system share sheet.
final class LumenShareUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSharingHomeOffersCopiesAndOpensSyncSetup() throws {
        let env = ProcessInfo.processInfo.environment
        let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
        let theme = env["SCREENSHOT_THEME"] ?? "light"
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh(language: language) + [
            "-lumen.share", "-lumen.sync", "-demo.seed", "-ui.theme", theme
        ]
        UITestLaunch.silenceLogs(app)
        app.launch()
        let switcher = app.descendants(matching: .any)["sidebar.libraries"].firstMatch
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
        } else {
            PhoneLibrary.showNotes(app)
            LumenShare.scroll(app, to: switcher)
        }
        XCTAssertTrue(switcher.waitForExistence(timeout: 10))
        let manage = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@",
                                                      "libraries.manage", "Manage libraries")).firstMatch
        for _ in 0..<2 where !manage.exists {
            switcher.tap()
            _ = manage.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(manage.exists)
        manage.tap()
        let elements = app.descendants(matching: .any)
        XCTAssertTrue(elements["collab.ownLibrary"].firstMatch.waitForExistence(timeout: 5))
        let setup = elements["sharing.sync"].firstMatch
        XCTAssertTrue(setup.waitForExistence(timeout: 5))
        XCTAssertFalse(elements["sharing.folder"].firstMatch.exists)
        let copy = elements["sharing.copy"].firstMatch
        LumenShare.scroll(app, to: copy)
        XCTAssertTrue(copy.exists)
        XCTAssertTrue(elements["collab.joinWithLink"].firstMatch.exists)
        for _ in 0..<3 where !setup.isHittable { app.swipeDown(velocity: .slow) }
        if let dir = env["SCREENSHOT_DIR"], !dir.isEmpty {
            let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(device)-\(theme)-\(language)-sharing-home.png")
            try app.screenshot().pngRepresentation.write(to: url)
        }
        setup.tap()
        XCTAssertTrue(elements["sync.off"].firstMatch.waitForExistence(timeout: 10))
    }

    /// Notebook › Export…: the tiles choose the format (the line under them follows), Export makes the file, Share
    /// opens the system share sheet with it.
    @MainActor
    func testTheNotebookExportPicksOnTilesAndSharesTheFile() throws {
        let app = LumenShare.openNotebook()
        LumenShare.openNotebookExport(app)
        let pdf = app.descendants(matching: .any)["export.format.pdf"].firstMatch
        XCTAssertTrue(pdf.waitForExistence(timeout: 5), "no PDF tile")
        XCTAssertTrue(pdf.isSelected, "PDF is not the first choice")
        let line = app.descendants(matching: .any)["export.formatLine"].firstMatch
        let pdfLine = line.label
        app.descendants(matching: .any)["export.format.images"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["export.format.images"].firstMatch.isSelected, "Images was not chosen")
        XCTAssertNotEqual(line.label, pdfLine, "the line did not follow the format")
        app.descendants(matching: .any)["export.format.pdf"].firstMatch.tap()

        // Design review 2, share must-fix 1: Export is in view without a scroll (the bar pinned under the options).
        let export = app.buttons["export.action"].firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 5), "no Export")
        XCTAssertTrue(export.isHittable, "Export is below the fold")
        XCTAssertTrue(app.staticTexts["export.sizeEstimate"].firstMatch.exists, "no estimate before the export")
        export.tap()
        let result = app.descendants(matching: .any)["export.result"].firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 20), "no finished file")
        XCTAssertTrue(result.isHittable, "the finished file is out of view")
        // Must-fix 3: no estimate once the file exists, only its real size.
        XCTAssertFalse(app.staticTexts["export.sizeEstimate"].firstMatch.exists, "a stale estimate under the finished file")
        let share = app.buttons["export.share"].firstMatch
        LumenShare.scroll(app, to: share)
        XCTAssertTrue(share.exists, "no Share")
        share.tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: 10), "the share sheet did not open")
    }

    /// PDF › Export as PDF…: the three kinds on tiles, the chosen one's line under them; the choice is the sheet's
    /// own Type, kept for the next export.
    @MainActor
    func testThePDFExportPicksTheKindOnTiles() throws {
        let app = try LumenShare.openPDF()
        LumenShare.openPDFExport(app)
        let flattened = app.descendants(matching: .any)["export.format.flattened"].firstMatch
        XCTAssertTrue(flattened.waitForExistence(timeout: 5), "no Flattened tile")
        XCTAssertTrue(app.descendants(matching: .any)["export.format.layers"].firstMatch.exists, "no layers tile")
        let original = app.descendants(matching: .any)["export.format.original"].firstMatch
        XCTAssertTrue(original.exists, "no Original tile")
        let line = app.descendants(matching: .any)["export.formatLine"].firstMatch
        XCTAssertTrue(line.exists, "no line under the tiles")
        let before = line.label
        original.tap()
        XCTAssertTrue(original.isSelected, "Original was not chosen")
        XCTAssertNotEqual(line.label, before, "the line did not follow the kind")
        flattened.tap()
        XCTAssertTrue(flattened.isSelected, "Flattened was not chosen back")
        XCTAssertEqual(line.label, before, "the line did not come back")
    }
}

enum LumenShare {
    /// The first notebook, with the Lumen share look on.
    @MainActor
    static func openNotebook(language: String = "en", extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.share"] + extra + UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        if !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 5), "All notes row not found")
            allNotes.tap()
        }
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        notebook.tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 10), "canvas not shown")
        return app
    }

    /// Narrow editors place Export in More, including on portrait iPads.
    @MainActor
    static func openNotebookExport(_ app: XCUIApplication) {
        let share = app.buttons["editor.share"].firstMatch
        let more = app.buttons["editor.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "the editor toolbar did not appear")
        if share.exists && share.isHittable {
            share.tap()
            let item = app.buttons["editor.share.export"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no Export… under Share")
            item.tap()
        } else {
            more.tap()
            let item = app.buttons["editor.exportPDF"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no Export… in More")
            item.tap()
        }
    }

    /// Scrolls the sheet up until `element` is on the screen: a form makes its rows only as they come into view.
    @MainActor
    static func scroll(_ app: XCUIApplication, to element: XCUIElement, timeout: TimeInterval = 5) {
        // On the screen and clear of its bottom edge (the home indicator takes a tap there).
        func inView() -> Bool {
            element.isHittable && element.frame.maxY < app.windows.firstMatch.frame.maxY - 60
        }
        if element.waitForExistence(timeout: timeout), inView() { return }
        for _ in 0..<6 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
            // Let the scroll settle, so the next tap lands on the button and not on a moving list.
            Thread.sleep(forTimeInterval: 0.6)
            if element.waitForExistence(timeout: 1), inView() { return }
        }
    }

    /// The demo PDF "Mechanics", with the Lumen share look on.
    @MainActor
    static func openPDF(language: String = "en", extra: [String] = []) throws -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-demo.coreGaps", "-lumen.share"] + extra + UITestLaunch.fresh(language: language)
        app.launchArguments += ["-pdf.readerHint.shown", "YES"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(LibraryTestSteps.openFile(app, named: "Mechanics"), "the PDF is not in the library")
        let opened = app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20)
        if !opened, app.descendants(matching: .any)["pdf.damaged"].exists {
            throw XCTSkip("this build has no PDF engine (apple/scripts/fetch-pdfium.sh, then generate.sh)")
        }
        XCTAssertTrue(opened, "PDF not opened")
        return app
    }

    /// More › Export as PDF…
    @MainActor
    static func openPDFExport(_ app: XCUIApplication) {
        app.buttons["pdf.more"].firstMatch.tap()
        let item = app.buttons["pdf.more.export"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "no Export as PDF… in More")
        item.tap()
    }
}

/// Review pictures of Share and export in Lumen: the notebook's export sheet, its finished file, and the PDF's export
/// sheet. Runs only when SCREENSHOT_DIR is set; SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose the look and name the
/// files.
final class LumenShareShotsUITests: XCTestCase {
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
        // Portrait: a landscape iPad's screenshot comes out turned and cut (ScreenshotUITests).
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }

    @MainActor
    func testCaptureNotebookExport() throws {
        let app = LumenShare.openNotebook(language: language, extra: ["-ui.theme", theme])
        LumenShare.openNotebookExport(app)
        XCTAssertTrue(app.descendants(matching: .any)["export.format.pdf"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        try capture("notebook-export", app)
        let export = app.buttons["export.action"].firstMatch
        LumenShare.scroll(app, to: export)
        export.tap()
        let result = app.descendants(matching: .any)["export.result"].firstMatch
        LumenShare.scroll(app, to: result, timeout: 20)
        XCTAssertTrue(result.exists)
        Thread.sleep(forTimeInterval: 0.5)
        try capture("notebook-exported", app)
    }

    @MainActor
    func testCapturePDFExport() throws {
        let app = try LumenShare.openPDF(language: language, extra: ["-ui.theme", theme])
        LumenShare.openPDFExport(app)
        XCTAssertTrue(app.descendants(matching: .any)["export.format.flattened"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        try capture("pdf-export", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-share-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
