// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The tool behaviours that need a curved pen stroke, a held end or pen taps, which XCUITest can't make (it drags in
/// straight lines with a finger): docs/spec/tools lasso.md T1 and T11 and shapes.md T1, T2, T10 and T11. The paths
/// are played as the pen by the DEBUG build (TestPenPath, `-test.penPaths`): each tap of `test.penPath` plays the next
/// one, and its value then reads "done <n>: <n> strokes; shapes: <types>; selected: <n>; boxes: <…>".
///
/// iPad, portrait, the welcome notebook: the paths keep to the page's empty lower part, as the other tool tests do.
final class PenPathUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    // MARK: Lasso

    /// Lasso T1: a freeform loop round a stroke selects it, and the box and the menu come.
    @MainActor
    func testAFreeformLoopSelectsTheStrokeInside() throws {
        let (app, _) = try openNotebook(paths: [
            "poly 0.35 0.75 0.55 0.76",
            "ellipse 0.45 0.755 0.16 0.05",
        ])
        let drawn = play(app, 1)
        app.buttons["tool.lasso"].firstMatch.tap()
        let looped = play(app, 2)
        XCTAssertEqual(count(looped), count(drawn), "the lasso loop left ink: \(looped)")
        XCTAssertEqual(field(looped, "selected"), "1", "the loop did not select the stroke: \(looped)")
        XCTAssertTrue(app.otherElements["selectionBar"].firstMatch.waitForExistence(timeout: 5), "no menu after the loop")
    }

    /// Lasso T11, circle to lasso: with the pen, a loop round ink that rests at its end selects the ink and leaves no
    /// stroke of its own.
    @MainActor
    func testAHeldPenLoopRoundInkSelectsItAndLeavesNoInk() throws {
        let (app, _) = try openNotebook(paths: [
            "poly 0.35 0.75 0.55 0.76",
            // Once round and back to its start: a loop closes within 8 mm of where it began (circle.rs CLOSE_PT); on
            // this wide ellipse 1.1 turns ended some 56 pt past its start, so hold to shape made it a polygon
            // (batch 15 iPad: "9 strokes; shapes: polygon; selected: 0").
            "ellipse 0.45 0.755 0.16 0.05 1.0 hold",
        ])
        let drawn = play(app, 1)
        let held = play(app, 2)
        XCTAssertEqual(count(held), count(drawn), "the held loop became ink: \(held)")
        XCTAssertEqual(field(held, "selected"), "1", "the held loop did not select the stroke: \(held)")
        XCTAssertTrue(app.otherElements["selectionBar"].firstMatch.waitForExistence(timeout: 5), "no menu after the held loop")
    }

    // MARK: Shapes

    /// Shapes T1: a round pen stroke that rests at its end on empty paper becomes a circle.
    @MainActor
    func testAHeldRoundPenStrokeBecomesACircle() throws {
        let (app, _) = try openNotebook(paths: [
            "none",
            "ellipse 0.45 0.74 0.1 0.071 1.0 hold",
        ])
        let before = play(app, 1)
        let after = play(app, 2)
        XCTAssertEqual(count(after), count(before) + 1, "not one new stroke: \(after)")
        let added = newShapes(before, after)
        XCTAssertEqual(added.count, 1, "the held stroke is no shape: \(after)")
        XCTAssertTrue(["circle", "ellipse"].contains(added.first ?? ""), "it became \(added)")
    }

    /// Shapes T2: the five basic shapes, each drawn with the pen and held, become their shapes.
    @MainActor
    func testTheFiveHeldPenShapesBecomeTheirShapes() throws {
        let five: [(spec: String, kinds: Set<String>)] = [
            ("poly 0.15 0.66 0.40 0.67 hold", ["line"]),
            ("ellipse 0.64 0.68 0.08 0.057 1.0 hold", ["circle", "ellipse"]),
            ("poly 0.15 0.75 0.40 0.75 0.40 0.83 0.15 0.83 0.15 0.75 hold", ["rectangle", "square"]),
            ("poly 0.64 0.75 0.74 0.87 0.54 0.87 0.64 0.75 hold", ["polygon", "triangle"]),
            ("poly 0.15 0.91 0.40 0.91 0.37 0.895 hold", ["arrow"]),
        ]
        let (app, _) = try openNotebook(paths: ["none"] + five.map { $0.spec })
        var last = play(app, 1)
        for (index, shape) in five.enumerated() {
            let next = play(app, index + 2)
            XCTAssertEqual(count(next), count(last) + 1, "\(shape.spec): not one new stroke: \(next)")
            let added = newShapes(last, next)
            XCTAssertEqual(added.count, 1, "\(shape.spec): no shape: \(next)")
            XCTAssertTrue(shape.kinds.contains(added.first ?? ""), "\(shape.spec) became \(added)")
            last = next
        }
    }

    /// Shapes T10: a polyline made tap by tap with the pen closes on its first point as a polygon.
    @MainActor
    func testAPolylineIsMadeTapByTapWithThePen() throws {
        let (app, _) = try openNotebook(paths: [
            "none",
            "taps 0.3 0.7 0.5 0.66 0.6 0.8 0.3 0.7",
        ])
        let before = play(app, 1)
        pickShape(app, "polyline")
        let after = play(app, 2)
        XCTAssertEqual(count(after), count(before) + 1, "not one new shape: \(after)")
        XCTAssertEqual(newShapes(before, after), ["polygon"], "the taps made \(after)")
    }

    /// Shapes T11: with the shape selected, the pen drags one of its point handles and the shape follows: still one
    /// polygon, in a new place.
    @MainActor
    func testAHandleDraggedWithThePenReshapesTheShape() throws {
        let (app, _) = try openNotebook(paths: [
            "none",
            "taps 0.3 0.7 0.5 0.66 0.6 0.8 0.3 0.7",
            "ellipse 0.45 0.73 0.22 0.12",
            "drag 0.6 0.8 0.68 0.88",
        ])
        let before = play(app, 1)
        pickShape(app, "polyline")
        let made = play(app, 2)
        XCTAssertEqual(newShapes(before, made), ["polygon"], "no polygon to reshape: \(made)")
        app.buttons["tool.lasso"].firstMatch.tap()
        let selected = play(app, 3)
        XCTAssertEqual(field(selected, "selected"), "1", "the loop did not select the polygon: \(selected)")
        let dragged = play(app, 4)
        XCTAssertEqual(count(dragged), count(made), "the drag added or removed strokes: \(dragged)")
        XCTAssertEqual(newShapes(before, dragged), ["polygon"], "the polygon is gone: \(dragged)")
        XCTAssertNotEqual(field(dragged, "boxes"), field(selected, "boxes"), "the handle drag changed nothing: \(dragged)")
    }

    // MARK: Steps

    @MainActor
    private func openNotebook(paths: [String]) throws -> (XCUIApplication, XCUIElement) {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad editor")
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchArguments += ["-test.penPaths", paths.joined(separator: "; "), "-canvas.lassoMode", "freeform"]
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 20), "no notebook in All notes")
        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 30), "canvas not shown")
        XCTAssertTrue(app.buttons["test.penPath"].firstMatch.waitForExistence(timeout: 5), "no test pen path button (a DEBUG build?)")
        return (app, canvas)
    }

    /// Plays path `number` and returns the page's summary after it.
    @MainActor
    private func play(_ app: XCUIApplication, _ number: Int, file: StaticString = #filePath, line: UInt = #line) -> String {
        let button = app.buttons["test.penPath"].firstMatch
        button.tap()
        let prefix = "done \(number): "
        let end = Date().addingTimeInterval(20)
        while Date() < end {
            if let value = button.value as? String, value.hasPrefix(prefix) { return String(value.dropFirst(prefix.count)) }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        XCTFail("path \(number) did not finish: \(button.value as? String ?? "")", file: file, line: line)
        return ""
    }

    /// The shape tool with `kind` picked in its panel.
    @MainActor
    private func pickShape(_ app: XCUIApplication, _ kind: String) {
        if app.buttons["tool.shape"].firstMatch.exists {
            app.buttons["tool.shape"].firstMatch.tap()
        } else {
            app.buttons["tool.more"].firstMatch.tap()
            let tile = app.buttons["tool.shape"].firstMatch
            XCTAssertTrue(tile.waitForExistence(timeout: 5), "no Shapes in More tools")
            tile.tap()
        }
        let shape = app.buttons["shape.\(kind)"].firstMatch
        if !shape.waitForExistence(timeout: 3) { app.buttons["tool.shapePanel"].firstMatch.tap() }
        XCTAssertTrue(shape.waitForExistence(timeout: 5), "no \(kind) in the shape panel")
        shape.tap()
        XCTAssertTrue(waitUntil { !shape.exists || !shape.isHittable }, "the panel stayed open")
    }

    /// "12 strokes; …" → 12.
    private func count(_ summary: String) -> Int {
        Int(summary.split(separator: " ").first ?? "") ?? -1
    }

    /// The value after "<name>: " up to the next ";".
    private func field(_ summary: String, _ name: String) -> String {
        for part in summary.components(separatedBy: "; ") where part.hasPrefix(name + ": ") {
            return String(part.dropFirst(name.count + 2))
        }
        return ""
    }

    /// The shape types in `after` that weren't in `before`.
    private func newShapes(_ before: String, _ after: String) -> [String] {
        var left = field(before, "shapes").split(separator: ",").map(String.init)
        var added: [String] = []
        for type in field(after, "shapes").split(separator: ",").map(String.init) {
            if let index = left.firstIndex(of: type) { left.remove(at: index) } else { added.append(type) }
        }
        return added
    }

    @MainActor
    private func waitUntil(timeout: TimeInterval = 5, _ condition: () -> Bool) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}
