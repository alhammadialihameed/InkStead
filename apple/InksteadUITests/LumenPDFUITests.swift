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
        // The reader's own Draw with finger (More), as the simulator has no Apple Pencil.
        app.buttons["pdf.more"].firstMatch.tap()
        let finger = app.buttons["Draw with finger"].firstMatch
        XCTAssertTrue(finger.waitForExistence(timeout: 5), "no Draw with finger in More")
        finger.tap()
        LumenPDF.annotate(app)
        let tray = app.otherElements["lumen.tray"].firstMatch
        XCTAssertTrue(tray.waitForExistence(timeout: 5), "no Lumen tray while annotating")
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
    static func annotate(_ app: XCUIApplication) {
        let annotate = app.buttons["pdf.annotate"].firstMatch
        XCTAssertTrue(annotate.waitForExistence(timeout: 5), "no Annotate")
        annotate.tap()
    }

    @MainActor
    static func isPhone(_ app: XCUIApplication) -> Bool { app.windows.firstMatch.frame.width < 560 }
}

/// Review pictures of the Lumen PDF reader: reading with the page pill, then annotating with the tray at the bottom,
/// on the left and floating. Runs only when SCREENSHOT_DIR is set; SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose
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
    func testCaptureLumenPDF() throws {
        let app = try LumenPDF.open(language: language, extra: ["-ui.theme", theme])
        // Portrait: a landscape iPad's screenshot comes out turned and cut (ScreenshotUITests).
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1.5)
        try capture("reading", app)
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
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-pdf-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
