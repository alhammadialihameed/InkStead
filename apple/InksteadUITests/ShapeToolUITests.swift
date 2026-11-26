// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Shapes in the iPad editor (docs/spec/tools/shapes.md): a rectangle picked in the panel is
/// dragged corner to corner (T5), and Convert to shapes in the lasso menu turns a stroke into its
/// clean shape (T8). The simulator has no Apple Pencil, so fingers draw (PEN-04 "always").
final class ShapeToolUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func openNotebook() throws -> (XCUIApplication, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        // Portrait: the strokes below land on empty paper of the welcome page.
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-pen.fingerDrawing", "always"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        return (app, canvas)
    }

    @MainActor
    func testARectangleFromThePanelIsDraggedCornerToCorner() throws {
        let (app, canvas) = try openNotebook()
        let before = strokes(canvas)
        // Shapes is on the toolbar, or in More tools.
        if app.buttons["tool.shape"].firstMatch.exists {
            app.buttons["tool.shape"].firstMatch.tap()
        } else {
            app.buttons["tool.more"].firstMatch.tap()
            let tile = app.buttons["tool.shape"].firstMatch
            XCTAssertTrue(tile.waitForExistence(timeout: 5), "no Shapes in More tools")
            tile.tap()
            if !app.buttons["shape.rectangle"].firstMatch.waitForExistence(timeout: 3) {
                app.buttons["tool.shapePanel"].firstMatch.tap()
            }
        }
        let rectangle = app.buttons["shape.rectangle"].firstMatch
        XCTAssertTrue(rectangle.waitForExistence(timeout: 5), "the shape panel did not open")
        // e2-shapes: the six fills, Arrows as one control, and the new shapes ringed and said to be new.
        for fill in ["white", "yellow", "green", "pink", "blue", "orange"] {
            XCTAssertTrue(app.buttons["shape.fill.\(fill)"].firstMatch.exists, "no \(fill) fill")
        }
        XCTAssertTrue(app.descendants(matching: .any)["shape.arrows"].firstMatch.exists, "no Arrows control")
        let newShapes = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shape.' AND value == 'New'"))
        XCTAssertGreaterThan(newShapes.count, 0, "no shape is marked new")
        rectangle.tap()
        XCTAssertTrue(wait { !rectangle.exists }, "the panel stayed open")
        drag(canvas, from: CGVector(dx: 0.3, dy: 0.7), to: CGVector(dx: 0.6, dy: 0.8))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "no rectangle was drawn: \(strokes(canvas))")
    }

    @MainActor
    func testConvertToShapesInTheLassoMenu() throws {
        let (app, canvas) = try openNotebook()
        let before = strokes(canvas)
        drag(canvas, from: CGVector(dx: 0.3, dy: 0.75), to: CGVector(dx: 0.6, dy: 0.76))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the stroke was not kept")
        app.buttons["tool.lasso"].firstMatch.tap()
        canvas.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.755)).tap()
        let more = app.buttons["selection.more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5), "no menu after the lasso tap")
        more.tap()
        let convert = app.buttons["selection.more.square.on.circle"].firstMatch
        XCTAssertTrue(convert.waitForExistence(timeout: 5), "no Convert to shapes in More")
        convert.tap()
        XCTAssertTrue(app.staticTexts["Converted to clean shapes"].firstMatch.waitForExistence(timeout: 5), "the stroke was not converted")
        XCTAssertEqual(strokes(canvas), before + 1, "the shape did not replace the stroke")
    }

    private func drag(_ canvas: XCUIElement, from: CGVector, to: CGVector) {
        canvas.coordinate(withNormalizedOffset: from).press(forDuration: 0.05, thenDragTo: canvas.coordinate(withNormalizedOffset: to))
    }

    private func wait(_ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }

    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        return Int(value.split(separator: " ").first ?? "") ?? -1
    }
}
