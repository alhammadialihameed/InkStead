// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The performance baseline against the budgets in `docs/perf/budgets.md`,
/// on the performance notebook (`-demo.perf`: 50 pages of handwriting, made
/// by the core). Each test repeats a scripted gesture and reports XCTest's
/// metrics: the app's own signpost intervals (open notebook, back, go to
/// page), and UIKit's scrolling signposts, which give the hitch time ratio.
/// The frame counter (`-perf.frames`) logs hitches and the ink latency
/// under the `perf` log category while the tests run.
///
/// Simulator numbers are a baseline to compare against, not device
/// numbers: the simulator renders on the Mac's GPU and has no Apple Pencil.
/// Run on a device for the budgets themselves (docs/perf/measuring.md).
final class PerfUITests: XCTestCase {
    private static let subsystem = "org.inkstead.app"

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    private func interval(_ name: String) -> XCTOSSignpostMetric {
        XCTOSSignpostMetric(subsystem: Self.subsystem, category: "PointsOfInterest", name: name)
    }

    private var options: XCTMeasureOptions {
        let options = XCTMeasureOptions()
        options.iterationCount = 5
        options.invocationOptions = [.manuallyStop]
        return options
    }

    @MainActor
    func testScrollingLibraryPreviews() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "The measured route uses the landscape tablet library.")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh().filter { $0 != "-perf.noWarmEditor" }
            + ["-lumen.all", "-demo.perfLibrary", "-perf.frames"]
        app.launch()
        XCTAssertTrue(app.buttons["library.note"].firstMatch.waitForExistence(timeout: 60))
        let window = app.windows.firstMatch
        let top = window.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.23))
        let bottom = window.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.78))
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            bottom.press(forDuration: 0.02, thenDragTo: top)
            top.press(forDuration: 0.02, thenDragTo: bottom)
            stopMeasuring()
        }
        XCTAssertTrue(app.buttons["library.note"].firstMatch.exists)
    }

    @MainActor
    func testSwitchingDocumentTabs() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "The measured route uses the landscape tablet library.")
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh().filter { $0 != "-perf.noWarmEditor" }
            + ["-lumen.all", "-demo.liveMath", "-perf.frames"]
        app.launch()
        _ = PhoneLibrary.openNotebook(app, titled: "Live math")
        app.buttons["editor.more"].firstMatch.tap()
        app.buttons["editor.library"].firstMatch.tap()
        XCTAssertTrue(app.buttons["workspace.pill"].firstMatch.waitForExistence(timeout: 10))
        LibraryTestSteps.newItem(app, "new.note").tap()
        XCTAssertTrue(app.descendants(matching: .any)["markdown.title"].firstMatch.waitForExistence(timeout: 10))
        let tabs = app.buttons.matching(identifier: "workspace.tab")
        XCTAssertEqual(tabs.count, 2)
        // XCTest discards its warm-up. Keep the first round trip separately
        // as a driver timing, never as the frame duration of either tap.
        var roundTrips: [Duration] = []
        let metrics = [interval("switch document tab"), interval("switch to notebook"), interval("switch to note")]
        measure(metrics: metrics, options: options) {
            let start = ContinuousClock.now
            tabs.element(boundBy: 0).tap()
            tabs.element(boundBy: 1).tap()
            stopMeasuring()
            roundTrips.append(ContinuousClock.now - start)
        }
        let timing = XCTAttachment(string: roundTrips.map { String(describing: $0) }.joined(separator: "\n"))
        timing.name = "Tab round trips including driver overhead, warm-up first"
        timing.lifetime = .keepAlways
        add(timing)
        XCTAssertTrue(app.descendants(matching: .any)["markdown.title"].firstMatch.exists)
    }

    /// Scrolling down through the notebook and back up, with one finger.
    @MainActor
    func testScrollingTheNotebook() throws {
        let (app, canvas) = try openPerfNotebook(warmEditor: true)
        let top = onWindow(app, canvas, CGVector(dx: 0.5, dy: 0.15))
        let bottom = onWindow(app, canvas, CGVector(dx: 0.5, dy: 0.85))
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            for _ in 0..<4 { bottom.press(forDuration: 0.02, thenDragTo: top) }
            for _ in 0..<4 { top.press(forDuration: 0.02, thenDragTo: bottom) }
            stopMeasuring()
        }
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "scrolling changed a page")
    }

    /// Pinch zoom in and out on a full page.
    @MainActor
    func testZoomingAPage() throws {
        let (app, _) = try openPerfNotebook()
        // On the window, which is found at once (see onWindow); its middle is on the page.
        let window = app.windows.firstMatch
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric], options: options) {
            window.pinch(withScale: 2.5, velocity: 2)
            window.pinch(withScale: 0.4, velocity: -2)
            stopMeasuring()
        }
        XCTAssertFalse(app.buttons["editor.undo"].firstMatch.isEnabled, "zooming changed a page")
    }

    /// Opening the notebook, then Back to the library.
    @MainActor
    func testOpeningTheNotebookAndGoingBack() throws {
        let (app, _) = try openPerfNotebook()
        let back = app.buttons["editor.back"].firstMatch
        measure(metrics: [interval("open notebook"), interval("back"), XCTClockMetric()], options: options) {
            back.tap()
            let notebook = perfNotebook(in: app)
            XCTAssertTrue(notebook.waitForExistence(timeout: 10), "Back did not reach the library")
            notebook.tap()
            XCTAssertTrue(back.waitForExistence(timeout: 10), "the notebook did not open again")
            stopMeasuring()
        }
    }

    /// Going to a page far away from the page panel's thumbnails is the
    /// "open a page" budget; the page number field is the shortest path.
    @MainActor
    func testGoingToAnotherPage() throws {
        let (app, canvas) = try openPerfNotebook()
        let number = app.staticTexts["editor.pageNumber"].firstMatch
        let top = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        let bottom = canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9))
        measure(metrics: [interval("go to page")], options: options) {
            // A long flick lands on another page, which becomes the page
            // being edited: the same path as opening a page.
            let before = number.label
            bottom.press(forDuration: 0.02, thenDragTo: top, withVelocity: 3000, thenHoldForDuration: 0)
            _ = waitFor { number.label != before }
            stopMeasuring()
        }
    }

    /// Writing lines of ink with a finger (the simulator has no Apple
    /// Pencil): the ink latency and hitches go to the `perf` log.
    @MainActor
    func testWritingWithAFinger() throws {
        let (app, canvas) = try openPerfNotebook(fingerDrawing: "always")
        // Keep accessibility tree walks out of the measured strokes, as in the scroll test.
        let lines = (0..<6).map { line in
            let y = 0.3 + Double(line) * 0.05
            return (onWindow(app, canvas, CGVector(dx: 0.15, dy: y)),
                    onWindow(app, canvas, CGVector(dx: 0.85, dy: y + 0.01)))
        }
        measure(metrics: [XCTClockMetric()], options: options) {
            for (start, end) in lines {
                start.press(forDuration: 0.05, thenDragTo: end, withVelocity: 400, thenHoldForDuration: 0)
            }
            stopMeasuring()
        }
        XCTAssertTrue(app.buttons["editor.undo"].firstMatch.isEnabled, "the finger wrote nothing")
    }

    // MARK: Helpers

    /// A point of the canvas as a point of the window, the canvas's frame read once. A coordinate
    /// on the canvas finds the canvas again for every gesture: XCTest walks the element tree
    /// fetching each element's type, and logs from inside the app as it does, until the app was
    /// quarantined for its logging volume and crashed (the gate runs of #490 and #500). The window
    /// is the first element it meets.
    @MainActor
    private func onWindow(_ app: XCUIApplication, _ canvas: XCUIElement, _ offset: CGVector) -> XCUICoordinate {
        let window = app.windows.firstMatch
        let w = window.frame
        let f = canvas.frame
        return window.coordinate(withNormalizedOffset: CGVector(dx: (f.minX + f.width * offset.dx - w.minX) / w.width,
                                                               dy: (f.minY + f.height * offset.dy - w.minY) / w.height))
    }

    private func perfNotebook(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Performance notebook")).firstMatch
    }

    @MainActor
    private func openPerfNotebook(fingerDrawing: String = "never", warmEditor: Bool = false) throws -> (XCUIApplication, XCUIElement) {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", fingerDrawing, "-demo.perf", "-perf.frames"]
        app.launchArguments += UITestLaunch.fresh().filter { !warmEditor || $0 != "-perf.noWarmEditor" }
        app.launch()
        let notebook = perfNotebook(in: app)
        // A phone starts on the Notes home, where no notebook tile is shown: All notes first (an iPad starts there).
        if !notebook.waitForExistence(timeout: 10), !PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showAllNotes(app)
        }
        XCTAssertTrue(notebook.waitForExistence(timeout: 60), "no performance notebook in the library")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        return (app, canvas)
    }

    private func waitFor(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }
}
