// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The Lumen PDF reader (`-lumen.pdf`, Debug builds): Annotate brings the notebook's pen tray, which docks and floats
/// by its grip without taking ink from the page; the page pill shows while reading. iPad (landscape) and iPhone.
final class LumenPDFUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    /// With the tray floating in the middle of the PDF, a stroke on the page beside it is still ink: Undo comes on.
    @MainActor
    func testTheTrayFloatsAndDocksAndInkStillReachesThePage() throws {
        let app = try LumenPDF.open()
        LumenPDF.fingerDraws(app)
        LumenPDF.annotate(app)
        let tray = app.otherElements["lumen.tray"].firstMatch
        XCTAssertTrue(tray.waitForExistence(timeout: 5), "no Lumen tray while annotating")
        if LumenPDF.isPhone(app) {
            let colors = app.buttons.matching(identifier: "pdf.tool.quickColor")
            XCTAssertEqual(colors.count, 2)
            // 44 pt targets; the frame comes back as 43.99999 after the tray's layout rounding.
            for color in colors.allElementsBoundByIndex + [app.buttons["pdf.tool.current"].firstMatch] {
                XCTAssertTrue(color.isHittable)
                XCTAssertGreaterThanOrEqual(color.frame.width, 44 - 0.01)
                XCTAssertGreaterThanOrEqual(color.frame.height, 44 - 0.01)
            }
            app.buttons["pdf.tool.more"].firstMatch.tap()
            let excerpt = app.buttons["pdf.tool.excerpt"].firstMatch
            XCTAssertTrue(excerpt.waitForExistence(timeout: 5))
            excerpt.tap()
            let pen = app.buttons["pdf.tool.ballpoint"].firstMatch
            pen.tap()
            XCTAssertTrue(pen.isSelected)
        }
        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        let area = pages.frame.intersection(app.windows.firstMatch.frame)
        let origin = app.coordinate(withNormalizedOffset: .zero)
        LumenNotebook.drag(app, to: origin.withOffset(CGVector(dx: area.midX, dy: area.minY + 0.6 * area.height)))
        XCTAssertEqual(tray.value as? String, "Pen tray floating")

        let floating = tray.frame
        let y = floating.minY - 40
        origin.withOffset(CGVector(dx: floating.minX + 20, dy: y))
            .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: floating.maxX - 20, dy: y + 6)))
        if !LumenPDF.isPhone(app) {
            let undo = app.buttons["pdf.undo"].firstMatch
            XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo while annotating")
            XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 5), "the stroke beside the floating tray was lost")
        }
        XCTAssertEqual(tray.frame, floating, "the tray moved with the stroke")

        let window = app.windows.firstMatch.frame
        LumenNotebook.drag(app, to: origin.withOffset(CGVector(dx: window.minX + 8, dy: area.midY)))
        XCTAssertEqual(tray.value as? String, "Pen tray docked on the left")
        XCTAssertGreaterThan(tray.frame.height, tray.frame.width, "a side tray stands upright")
        XCTAssertTrue(app.buttons["pdf.tool.ballpoint"].firstMatch.exists, "no pens on the rail")
    }

    /// Write keeps the pens out and says the file stays a PDF; ink still reaches the page; Read puts the pens away.
    @MainActor
    func testWriteKeepsThePensOutAndReadPutsThemAway() throws {
        let app = try LumenPDF.open()
        LumenPDF.fingerDraws(app)
        LumenPDF.setMode(app, write: true)
        let tray = app.otherElements["lumen.tray"].firstMatch
        XCTAssertTrue(tray.waitForExistence(timeout: 5), "no tray in Write")
        let note = app.descendants(matching: .any)["pdf.writeNote"].firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 5), "no Write mode note in Write")
        app.buttons["pdf.writeNote.ok"].firstMatch.tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 5), "the note stays after OK")
        if !LumenPDF.isPhone(app) {
            XCTAssertFalse(app.buttons["pdf.annotate"].exists, "Annotate stays in the bar while writing")
            XCTAssertTrue(app.buttons["pdf.addPage"].exists, "no Add page while writing")
            // A stroke in the middle of the page is ink, as with Annotate.
            let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
            let area = pages.frame.intersection(app.windows.firstMatch.frame)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            origin.withOffset(CGVector(dx: area.midX - 60, dy: area.midY - 80))
                .press(forDuration: 0.1, thenDragTo: origin.withOffset(CGVector(dx: area.midX + 60, dy: area.midY - 70)))
            let undo = app.buttons["pdf.undo"].firstMatch
            XCTAssertTrue(undo.waitForExistence(timeout: 5), "no Undo while writing")
            XCTAssertTrue(undo.wait(for: \.isEnabled, toEqual: true, timeout: 5), "the stroke in Write was lost")
        }
        LumenPDF.setMode(app, write: false)
        XCTAssertTrue(tray.waitForNonExistence(timeout: 5), "the tray stays after Read")
        XCTAssertTrue(app.buttons["pdf.annotate"].firstMatch.waitForExistence(timeout: 5), "no Annotate after Read")
    }

    /// The inspector: Pen, Page and Info; on an iPad a panel at the right with a right-docked tray drawn clear of it,
    /// back in its place when the inspector closes; on an iPhone a large sheet with Done.
    @MainActor
    func testTheInspectorShowsPenPageAndInfo() throws {
        let app = try LumenPDF.open()
        LumenPDF.setMode(app, write: true)
        let tray = app.otherElements["lumen.tray"].firstMatch
        XCTAssertTrue(tray.waitForExistence(timeout: 5), "no tray in Write")
        let phone = LumenPDF.isPhone(app)
        var docked = CGRect.zero
        if !phone {
            let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
            let area = pages.frame.intersection(app.windows.firstMatch.frame)
            let window = app.windows.firstMatch.frame
            let origin = app.coordinate(withNormalizedOffset: .zero)
            LumenNotebook.drag(app, to: origin.withOffset(CGVector(dx: window.maxX - 8, dy: area.midY)))
            XCTAssertEqual(tray.value as? String, "Pen tray docked on the right")
            docked = tray.frame
            app.buttons["pdf.inspector"].firstMatch.tap()
        } else {
            app.buttons["pdf.more"].firstMatch.tap()
            let item = app.buttons["pdf.more.inspector"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no Pen, page and info in More")
            item.tap()
        }
        let inspector = app.descendants(matching: .any)["inspector"].firstMatch
        XCTAssertTrue(inspector.waitForExistence(timeout: 5), "no inspector")
        XCTAssertTrue(app.buttons["inspector.tool.ballpoint"].firstMatch.waitForExistence(timeout: 5), "no pens in the Pen tab")
        if !phone {
            let clear = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in tray.frame.maxX <= inspector.frame.minX + 1 },
                                                  object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [clear], timeout: 5), .completed, "the tray sits under the inspector")
            XCTAssertEqual(tray.value as? String, "Pen tray docked on the right", "the kept dock changed")
        }
        LumenPDF.tab(app, 1)
        XCTAssertTrue(app.buttons["inspector.addPage"].firstMatch.waitForExistence(timeout: 5), "no Add page in the Page tab")
        XCTAssertTrue(app.descendants(matching: .any)["inspector.pageBound"].firstMatch.exists, "no This page line")
        LumenPDF.tab(app, 2)
        XCTAssertTrue(app.descendants(matching: .any)["inspector.info.pages"].firstMatch.waitForExistence(timeout: 5),
                      "no Pages in the Info tab")
        let close = app.buttons[phone ? "inspector.done" : "inspector.close"].firstMatch
        XCTAssertTrue(close.exists, "no way to close the inspector")
        close.tap()
        XCTAssertTrue(inspector.waitForNonExistence(timeout: 5), "the inspector stays")
        if !phone {
            XCTAssertTrue(tray.wait(for: \.frame, toEqual: docked, timeout: 5), "the tray is not back at the right")
        }
    }

    @MainActor
    func testPortraitPDFTrayClearsInspector() throws {
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        let env = ProcessInfo.processInfo.environment
        let theme = env["SCREENSHOT_THEME"] ?? "light"
        let language = env["SCREENSHOT_LANGUAGE"] ?? "en"
        let app = try LumenPDF.open(language: language, extra: ["-ui.theme", theme])
        XCUIDevice.shared.orientation = .portrait
        LumenPDF.setMode(app, write: true)
        let tray = app.otherElements["lumen.tray"].firstMatch
        XCTAssertTrue(tray.waitForExistence(timeout: 5))
        let note = app.buttons["pdf.writeNote.ok"].firstMatch
        if note.waitForExistence(timeout: 3) { note.tap() }
        app.buttons["pdf.inspector"].firstMatch.tap()
        let panel = app.descendants(matching: .any)["inspector"].firstMatch
        XCTAssertTrue(panel.waitForExistence(timeout: 5))
        let clear = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            tray.frame.width > tray.frame.height && !tray.frame.intersects(panel.frame)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [clear], timeout: 5), .completed)
        if let dir = env["SCREENSHOT_DIR"], !dir.isEmpty {
            let file = URL(fileURLWithPath: dir).appendingPathComponent("ipad-\(theme)-\(language)-pdf-portrait-tray.png")
            try app.screenshot().pngRepresentation.write(to: file)
        }
    }

    @MainActor
    func testAnnotatedPageOverview() throws {
        let app = try LumenPDF.open()
        LumenPDF.showAnnotatedPages(app)
    }

    @MainActor
    func testThePagePillShowsWhileReading() throws {
        let app = try LumenPDF.open()
        XCTAssertTrue(app.buttons["pdf.pagePill"].firstMatch.waitForExistence(timeout: 5), "no page pill while reading")
    }
}

enum LumenPDF {
    @MainActor
    static func open(language: String = "en", extra: [String] = []) throws -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-lumen.fresh"]
        app.launchArguments += ["-demo.coreGaps", "-lumen.pdf", "-pen.fingerDrawing", "always"] + extra
        app.launchArguments += UITestLaunch.fresh(language: language)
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

    @MainActor
    static func showAnnotatedPages(_ app: XCUIApplication) {
        let pages = app.buttons["pdf.sidebar.pages"].firstMatch
        if !pages.exists { app.buttons["pdf.sidebar"].firstMatch.tap() }
        XCTAssertTrue(pages.waitForExistence(timeout: 5))
        pages.tap()
        let filter = app.descendants(matching: .any)["pdf.pages.filter"].firstMatch
        XCTAssertTrue(filter.waitForExistence(timeout: 5))
        filter.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.annotated.results"].firstMatch.waitForExistence(timeout: 10))
    }

    @MainActor
    static func annotate(_ app: XCUIApplication) {
        let annotate = app.buttons["pdf.annotate"].firstMatch
        XCTAssertTrue(annotate.waitForExistence(timeout: 5), "no Annotate")
        annotate.tap()
    }

    @MainActor
    static func isPhone(_ app: XCUIApplication) -> Bool { app.windows.firstMatch.frame.width < 560 }

    /// The reader's own Draw with finger (More), as the simulator has no Apple Pencil.
    @MainActor
    static func fingerDraws(_ app: XCUIApplication) {
        app.buttons["pdf.more"].firstMatch.tap()
        let finger = app.buttons["Draw with finger"].firstMatch
        XCTAssertTrue(finger.waitForExistence(timeout: 5), "no Draw with finger in More")
        finger.tap()
    }

    /// Read or Write: the switch in the title bar on an iPad, More on an iPhone.
    @MainActor
    static func setMode(_ app: XCUIApplication, write: Bool) {
        if isPhone(app) {
            app.buttons["pdf.more"].firstMatch.tap()
            let item = app.buttons["pdf.more.mode"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no Read or Write in More")
            item.tap()
        } else {
            // By place, so it works in every language: Read, then Write.
            let switcher = app.descendants(matching: .any)["pdf.mode"].firstMatch
            XCTAssertTrue(switcher.waitForExistence(timeout: 5), "no Read or Write in the title bar")
            switcher.buttons.element(boundBy: write ? 1 : 0).tap()
        }
    }

    /// An inspector tab by place (Pen, Page, Info), in any language.
    @MainActor
    static func tab(_ app: XCUIApplication, _ index: Int) {
        let tabs = app.descendants(matching: .any)["inspector.tabs"].firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 5), "no inspector tabs")
        tabs.buttons.element(boundBy: index).tap()
    }
}

/// Review pictures of the Lumen PDF reader: reading with the page pill, then annotating with the tray at the bottom,
/// on the left and floating, then Write and the inspector's three tabs. Runs only when SCREENSHOT_DIR is set; SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose
/// the look and name the files.
final class LumenPDFShotsUITests: XCTestCase {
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

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testCaptureAnnotatedPages() throws {
        let app = try LumenPDF.open(language: language, extra: ["-ui.theme", theme, "-demo.annotatedPage"])
        XCUIDevice.shared.orientation = .portrait
        LumenPDF.showAnnotatedPages(app)
        XCTAssertTrue(app.buttons["pdf.thumbnail.0"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["pdf.thumbnail.1"].firstMatch.exists)
        try capture("annotated-pages", app)
    }

    @MainActor
    func testCaptureLumenPDF() throws {
        let app = try LumenPDF.open(language: language, extra: ["-ui.theme", theme])
        // Portrait: a landscape iPad's screenshot comes out turned and cut (ScreenshotUITests).
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1.5)
        try capture("reading", app)
        if !LumenPDF.isPhone(app) {
            let filters = app.descendants(matching: .any)["pdf.pageFilter"].firstMatch
            XCTAssertTrue(filters.waitForExistence(timeout: 5))
            let choices = filters.buttons
            XCTAssertEqual(choices.count, 3)
            choices.element(boundBy: 1).tap()
            XCTAssertTrue(app.descendants(matching: .any)["pdf.annotated.results"].firstMatch.waitForExistence(timeout: 10))
            try capture("annotated", app)
            choices.element(boundBy: 2).tap()
            try capture("bookmarked", app)
            choices.element(boundBy: 0).tap()
        }
        LumenPDF.annotate(app)
        Thread.sleep(forTimeInterval: 1)
        try capture("annotate-bottom", app)
        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        let area = pages.frame.intersection(app.windows.firstMatch.frame)
        let window = app.windows.firstMatch.frame
        let origin = app.coordinate(withNormalizedOffset: .zero)
        LumenNotebook.drag(app, to: origin.withOffset(CGVector(dx: window.minX + 8, dy: area.midY)))
        try capture("annotate-left", app)
        LumenNotebook.drag(app, to: origin.withOffset(CGVector(dx: area.midX, dy: area.minY + 0.6 * area.height)))
        try capture("annotate-floating", app)
        // Write, with its note; then the inspector beside a tray on the right (iPad) or as a sheet (iPhone).
        LumenPDF.annotate(app)
        LumenPDF.setMode(app, write: true)
        Thread.sleep(forTimeInterval: 1)
        try capture("write", app)
        app.buttons["pdf.writeNote.ok"].firstMatch.tap()
        if LumenPDF.isPhone(app) {
            app.buttons["pdf.more"].firstMatch.tap()
            app.buttons["pdf.more.inspector"].firstMatch.tap()
        } else {
            LumenNotebook.drag(app, to: origin.withOffset(CGVector(dx: window.maxX - 8, dy: area.midY)))
            app.buttons["pdf.inspector"].firstMatch.tap()
        }
        Thread.sleep(forTimeInterval: 1.2)
        try capture("inspector-pen", app)
        LumenPDF.tab(app, 1)
        Thread.sleep(forTimeInterval: 0.5)
        try capture("inspector-page", app)
        LumenPDF.tab(app, 2)
        Thread.sleep(forTimeInterval: 0.5)
        try capture("inspector-info", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-pdf-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
