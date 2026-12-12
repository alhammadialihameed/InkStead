// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Scan in Lumen (`-lumen.scan`, Debug builds) with the sample pages (`-scan.samples`): Review scan with its page
/// tools, then the save sheet with its three choices, and the scan saved as a new PDF, as before.
final class LumenScanUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    func testReviewAndSaveAScanInLumen() throws {
        let app = LumenScan.open()
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        XCTAssertEqual(save.label, "Save 3 pages")
        XCTAssertTrue(app.buttons["scan.rotate"].firstMatch.exists, "no page tools")
        let corner = app.descendants(matching: .any)["scan.corner.0"].firstMatch
        XCTAssertTrue(corner.waitForExistence(timeout: 10), "crop handles must be present on entry")
        XCTAssertGreaterThanOrEqual(corner.frame.width, 44)
        let second = app.buttons["scan.thumb.2"].firstMatch
        XCTAssertTrue(second.isHittable)
        second.tap()
        XCTAssertTrue(second.isSelected)
        app.buttons["scan.rotate"].firstMatch.tap()
        app.buttons["scan.rotate.right"].firstMatch.tap()
        let gray = app.buttons["scan.filter.greyscale"].firstMatch
        XCTAssertTrue(gray.waitForExistence(timeout: 5))
        XCTAssertEqual(gray.label, "Grayscale")
        gray.tap()
        XCTAssertTrue(gray.isSelected)
        XCTAssertTrue(app.buttons["scan.filter.all"].firstMatch.isEnabled)
        XCTAssertTrue(app.buttons["scan.delete"].firstMatch.isHittable)
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 5) || app.state == .runningBackgroundSuspended)
        app.activate()
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        XCTAssertTrue(second.isSelected)
        XCTAssertTrue(gray.isSelected)
        save.tap()
        for choice in ["pdf", "notebook", "attachment"] {
            XCTAssertTrue(app.buttons["scan.save.\(choice)"].firstMatch.waitForExistence(timeout: 5), "no \(choice) choice")
        }
        let heights = ["pdf", "notebook", "attachment"].map { app.buttons["scan.save.\($0)"].firstMatch.frame.height }
        XCTAssertLessThan((heights.max() ?? 0) - (heights.min() ?? 0), 1, "the choices differ in height: \(heights)")
        app.buttons["scan.save.pdf"].firstMatch.tap()
        let go = app.buttons["scan.save.go"].firstMatch
        XCTAssertTrue(go.exists, "no Save")
        go.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "the PDF did not open")
    }
}

extension LumenScanUITests {
    /// Review 3: in Arabic the file name under the folder keeps its left-to-right part in order ("2026-12-11.pdf"):
    /// that part is held between left-to-right marks in the text shown.
    @MainActor
    func testTheFileNameReadsInOrderInArabic() throws {
        let app = LumenScan.open(language: "ar")
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        save.tap()
        let path = app.staticTexts["scan.save.path"].firstMatch
        XCTAssertTrue(path.waitForExistence(timeout: 5), "no file name line")
        let scalars = path.label.unicodeScalars.map { String(format: "%04X", $0.value) }.joined(separator: " ")
        XCTAssertTrue(path.label.contains("\u{200E}20"), "\(path.label) [\(scalars)]")
        XCTAssertTrue(path.label.hasSuffix(".pdf\u{200E}") && !path.label.contains("\u{2069}"), "\(path.label) [\(scalars)]")
    }
}

enum LumenScan {
    /// New › Scan document with the sample pages, Scan in Lumen.
    @MainActor
    static func open(language: String = "en", extra: [String] = [], landscape: Bool = true) -> XCUIApplication {
        if landscape, UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += ["-scan.samples", "-lumen.scan"] + extra + UITestLaunch.fresh(language: language)
        UITestLaunch.silenceLogs(app)
        app.launch()
        // Settings lives in the collapsible sidebar. New stays in the library toolbar.
        let ready = PhoneLibrary.usesTabletShell(app) ? "library.new" : "settings.open"
        XCTAssertTrue(app.buttons[ready].firstMatch.waitForExistence(timeout: 15), "app did not start")
        let new = app.buttons["library.new"].firstMatch
        if !PhoneLibrary.usesTabletShell(app), !new.waitForExistence(timeout: 2) {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
            XCTAssertTrue(new.waitForExistence(timeout: 10), "no New in All notes")
        }
        LibraryTestSteps.newItem(app, "new.scan").tap()
        return app
    }
}

/// Review pictures of Scan in Lumen: Review scan with the page tools, and the save sheet. Runs only when
/// SCREENSHOT_DIR is set; SCREENSHOT_THEME and SCREENSHOT_LANGUAGE choose the look and name the files.
final class LumenScanShotsUITests: XCTestCase {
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
    func testCaptureScan() throws {
        let app = LumenScan.open(language: language, extra: ["-ui.theme", theme])
        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20))
        let corner = app.descendants(matching: .any)["scan.corner.0"].firstMatch
        XCTAssertTrue(corner.waitForExistence(timeout: 10))
        if UIDevice.current.userInterfaceIdiom == .pad {
            try capture("review-landscape", app)
            XCUIDevice.shared.orientation = .portrait
            XCTAssertTrue(corner.waitForExistence(timeout: 10))
        }
        try capture("review", app)
        app.buttons["scan.filter.blackAndWhite"].firstMatch.tap()
        XCTAssertTrue(app.descendants(matching: .any)["scan.page.blackAndWhite"].firstMatch.waitForExistence(timeout: 10))
        try capture("filtered", app)
        save.tap()
        XCTAssertTrue(app.buttons["scan.save.pdf"].firstMatch.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        try capture("save", app)
    }

    @MainActor
    private func capture(_ name: String, _ app: XCUIApplication) throws {
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let file = outputDir.appendingPathComponent("\(device)-\(theme)-\(language)-scan-\(name).png")
        try app.screenshot().pngRepresentation.write(to: file)
    }
}
