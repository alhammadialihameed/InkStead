// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// Phone layouts (M9) on the sample library, on an iPhone: the Notes tab lists
/// Pinned and the folders with their menu, and the notebook editor keeps the
/// pen button with this device's tools and More tools, the bookmark in More.
final class PhoneUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .phone, "the phone layout is checked on an iPhone")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    @MainActor
    func testNotesTabPinsAFolderAndTheEditorFits() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-demo.seed"]
        // UI-15: past the first run, in a new library.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        try XCTSkipIf(PhoneLibrary.usesTabletShell(app), "the Notes tab; the open iPhone Duo has the iPad layout")

        // Tabs from an earlier run come back over the library.
        PhoneLibrary.showNotes(app)
        XCTAssertTrue(app.buttons["notes.pinned"].waitForExistence(timeout: 10), "Pinned is not on the Notes tab")

        // Pin a folder from its row's menu; the row shows the pin and Pinned lists it.
        let folder = app.buttons.matching(identifier: "notes.folder").firstMatch
        XCTAssertTrue(folder.waitForExistence(timeout: 10), "no folder rows")
        // The library stays between runs, so the folder may be pinned already.
        if !folder.label.contains("Pinned") {
            folder.press(forDuration: 1.2)
            let pin = app.buttons["item.pin"].firstMatch
            XCTAssertTrue(pin.waitForExistence(timeout: 5), "Pin is not in the folder's menu")
            pin.tap()
        }
        let pinnedRow = app.buttons.matching(NSPredicate(format: "identifier == 'notes.folder' AND label CONTAINS 'Pinned'")).firstMatch
        XCTAssertTrue(pinnedRow.waitForExistence(timeout: 5), "the row shows no pin")
        attach(app, "notes-home")
        app.buttons["notes.pinned"].tap()
        XCTAssertTrue(app.buttons["pinned.item"].firstMatch.waitForExistence(timeout: 10), "Pinned is empty")
        PhoneLibrary.back(app)

        // A notebook: the pen button fans out the toolbar with More tools last.
        // Tapped again if the tap came while Back was still sliding the home in (run 4, the Duo's cover).
        let allNotes = app.buttons["notes.allNotes"].firstMatch
        let notebook = app.buttons.matching(identifier: "library.notebook").firstMatch
        let allNotesBar = app.navigationBars["All notes"].firstMatch
        for _ in 0..<3 where !allNotesBar.exists {
            if allNotes.waitForExistence(timeout: 5), allNotes.isHittable { allNotes.tap() }
            _ = allNotesBar.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(allNotesBar.exists, "All notes did not open")
        // On the Duo's cover the tiles are 251 pt tall and the notebooks come after the folders, below the fold, where
        // the grid hasn't made them yet (run 5c): up until one shows.
        for _ in 0..<6 where !notebook.waitForExistence(timeout: 2) { app.swipeUp() }
        XCTAssertTrue(notebook.exists, "no notebook in All notes")
        notebook.tap()
        let fan = app.buttons["tool.fan"]
        XCTAssertTrue(fan.waitForExistence(timeout: 10), "no pen button")
        XCTAssertFalse(app.buttons["toolTray"].exists, "a docked tray on a phone")
        XCTAssertFalse(app.buttons["editor.bookmark"].exists, "the bookmark is still in the title bar")
        fan.tap()
        XCTAssertTrue(app.buttons["tool.ballpoint"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tool.more"].exists, "More tools is missing")
        attach(app, "notebook-fan")
        fan.tap()

        app.buttons["editor.more"].tap()
        XCTAssertTrue(app.buttons["editor.bookmark"].waitForExistence(timeout: 5), "the bookmark is not in More")
        // More is a sheet of cards (#174, e2-phone-more): 44 pt rows, Delete page last, Done closes it.
        for id in ["editor.find", "editor.bookmark", "editor.addPage", "editor.overview", "editor.changePaper", "editor.more.info"] {
            let row = app.buttons[id].firstMatch
            XCTAssertTrue(row.exists, "\(id) is not in More")
            // 0.01 pt for the screen's rounding (43.99999999999997 on iOS 26).
            XCTAssertGreaterThanOrEqual(row.frame.height, 44 - 0.01, "\(id) is \(row.frame.height) pt high")
        }
        XCTAssertFalse(app.buttons["editor.focus"].exists, "Focus mode needs the iPad")
        let delete = app.buttons["editor.deletePage"].firstMatch
        XCTAssertTrue(delete.exists, "no Delete page")
        XCTAssertGreaterThan(delete.frame.minY, app.buttons["editor.more.info"].firstMatch.frame.minY, "Delete page is not last")
        app.buttons["editor.more.done"].firstMatch.tap()
        XCTAssertTrue(app.buttons["editor.more"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["editor.more.done"].waitForExistence(timeout: 2), "Done did not close More")
    }

    /// #175, `e2-phone-write` and `e2-phone-fan`: the floating tray has the pen, three colors, the
    /// wheel, the width, More tools and Draw with finger, each 44 pt; the pen fans the tools out on
    /// an arc above it, by a tap or by holding and sliding to one.
    @MainActor
    func testTheTrayAndFanFollowThePhoneDesign() {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        PhoneLibrary.openNotebook(app)

        let fan = app.buttons["tool.fan"]
        XCTAssertTrue(fan.waitForExistence(timeout: 10), "no pen button")
        for id in ["tool.fan", "tool.penBox", "tool.width", "tool.moreTools", "editor.fingerDrawing"] {
            // A narrow tray (the iPhone SE, the Duo's cover) drops the width first (PhoneToolBar's ViewThatFits).
            if id == "tool.width", !app.buttons[id].firstMatch.exists {
                let tray = app.descendants(matching: .any)["phoneTray"].firstMatch.frame
                XCTAssertLessThan(tray.width, 420, "no width button on a tray \(tray.width) pt wide")
                continue
            }
            let frame = app.buttons[id].firstMatch.frame
            XCTAssertGreaterThanOrEqual(min(frame.width, frame.height), 44 - 0.01, "\(id) is \(frame.size)")
        }
        attach(app, "phone-tray")

        fan.tap()
        let eraser = app.buttons["tool.eraser"].firstMatch
        XCTAssertTrue(eraser.waitForExistence(timeout: 5), "the fan did not open")
        XCTAssertTrue(app.buttons["tool.more"].exists, "no More in the fan")
        XCTAssertLessThan(eraser.frame.maxY, fan.frame.minY, "the fan is not above the tray")
        XCTAssertGreaterThanOrEqual(eraser.frame.width, 44, "fan items are under 44 pt")
        // A fixed point on screen: the eraser itself is gone once the fan closes.
        let spot = eraser.frame
        let eraserAt = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: spot.midX, dy: spot.midY))
        attach(app, "phone-fan")
        eraser.tap()
        XCTAssertFalse(app.buttons["tool.eraser"].waitForExistence(timeout: 2), "picking a tool did not close the fan")

        // Hold the pen and slide to the eraser's spot, then lift.
        fan.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.6, thenDragTo: eraserAt)
        XCTAssertFalse(app.buttons["tool.lasso"].waitForExistence(timeout: 2), "the fan stayed open after the slide")
        fan.tap()
        XCTAssertTrue(app.buttons["tool.eraser"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["tool.eraser"].firstMatch.isSelected, "the eraser is not the tool in hand")
        fan.tap()
    }

    /// The selection bar on a phone: the mode above the actions, and every action on screen,
    /// Delete and More too, at the default and at the largest standard text size.
    @MainActor
    func testTheSelectionBarFitsThePhone() {
        for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryXXXL"] {
            let app = XCUIApplication()
            app.launchArguments += ["-pen.fingerDrawing", "always", "-canvas.lassoMode", "rectangle",
                                    "-UIPreferredContentSizeCategoryName", size]
            app.launchArguments += UITestLaunch.fresh()
            UITestLaunch.silenceLogs(app)
            app.launch()
            let canvas = PhoneLibrary.openNotebook(app)
            app.buttons["tool.fan"].tap()
            app.buttons["tool.lasso"].firstMatch.tap()
            // The rectangle around the welcome page's title.
            let from = EditorPage.point(canvas, 0.04, 0.02)
            from.press(forDuration: 0.05, thenDragTo: EditorPage.point(canvas, 0.96, 0.14))
            let bar = app.otherElements["selectionBar"].firstMatch
            XCTAssertTrue(bar.waitForExistence(timeout: 5), "no selection bar at \(size)")
            // The selection bar takes the tray's place (e2-phone-lasso).
            XCTAssertFalse(app.descendants(matching: .any)["phoneTray"].firstMatch.exists, "the tray stayed under the selection bar")
            let window = app.windows.firstMatch.frame
            for id in ["selection.cut", "selection.copy", "selection.duplicate", "selection.color", "selection.delete", "selection.more"] {
                let button = app.buttons[id].firstMatch
                XCTAssertTrue(button.exists, "\(id) is missing at \(size)")
                XCTAssertTrue(window.contains(button.frame), "\(id) runs off the screen at \(size): \(button.frame)")
            }
            for mode in app.buttons.matching(identifier: "lasso.mode").allElementsBoundByIndex {
                XCTAssertTrue(window.contains(mode.frame), "\(mode.label) runs off the screen at \(size): \(mode.frame)")
            }
            attach(app, "phone-selection-bar-\(size)")
            app.terminate()
        }
    }

    /// Pen T8 (docs/spec/tools/pen.md, `f12-fan-phone`): the fan holds the six tools of the
    /// toolbar and More, each a round button with its tool's name; picking a pen puts it in
    /// hand. The glyph of each item is checked by `PenToolTests.testTheFanShowsEachToolsOwnGlyph`.
    @MainActor
    func testTheFanHoldsEachToolWithItsName() {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        PhoneLibrary.openNotebook(app)

        let fan = app.buttons["tool.fan"]
        XCTAssertTrue(fan.waitForExistence(timeout: 10), "no pen button")
        // The pen button names the tool in hand (e2-phone-write).
        XCTAssertEqual(fan.label, "Ballpoint", "the pen button doesn't name the pen in hand")
        // The ballpoint is in hand at the start, and picking the pen in hand opens its settings
        // (flow 2, Writing A2), so it comes last, when another tool is in hand.
        let tools = [("tool.fountain", "Fountain pen"), ("tool.pencil", "Pencil"), ("tool.highlighter", "Highlighter"),
                     ("tool.eraser", "Eraser"), ("tool.lasso", "Lasso"), ("tool.ballpoint", "Ballpoint")]
        for (id, name) in tools {
            fan.tap()
            let item = app.buttons[id].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "\(id) is not in the fan")
            XCTAssertEqual(item.label, name)
            XCTAssertGreaterThanOrEqual(min(item.frame.width, item.frame.height), 44 - 0.01, "\(id) is \(item.frame.size)")
            XCTAssertTrue(app.buttons["tool.more"].exists, "no More in the fan")
            if id == "tool.pencil" { attach(app, "phone-fan-pencil") }
            item.tap()
            XCTAssertFalse(app.buttons[id].waitForExistence(timeout: 2), "picking \(name) did not close the fan")
            fan.tap()
            XCTAssertTrue(app.buttons[id].firstMatch.waitForExistence(timeout: 5))
            XCTAssertTrue(app.buttons[id].firstMatch.isSelected, "\(name) is not the tool in hand")
            fan.tap()
            XCTAssertFalse(app.buttons[id].waitForExistence(timeout: 2), "the fan stayed open")
        }
    }

    /// #256: Settings › Audio and AI as `set-phone-audio` draws it. Quality, Resume after a call
    /// and Skip step as segments, Long recordings as a switch, and Speech reachable from there.
    @MainActor
    func testAudioAndAISettingsFollowTheDesign() {
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let library = app.buttons["workspace.library"]
        if library.waitForExistence(timeout: 3) { library.tap() }
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 15), "no Settings")
        settings.tap()
        let audio = app.buttons["settings.group.audio"].firstMatch
        XCTAssertTrue(audio.waitForExistence(timeout: 5), "no Audio and AI")
        audio.tap()
        // Done on a group's page as on the list, the Duo's cover too (r23: only Back showed there).
        XCTAssertTrue(app.buttons["settings.done"].firstMatch.waitForExistence(timeout: 5), "no Done on a Settings group page")

        for segment in ["Standard", "High", "Ask", "Always", "Never"] {
            XCTAssertTrue(app.buttons[segment].firstMatch.waitForExistence(timeout: 5), "no \(segment) segment")
        }
        XCTAssertTrue(app.switches["audio.settings.long"].firstMatch.exists, "no Long recordings switch")
        // Rows the design leaves out of Settings.
        XCTAssertFalse(app.staticTexts["After stop"].exists, "After stop is still in Settings")
        XCTAssertFalse(app.staticTexts["Lead-in when you tap a stroke"].exists, "Lead-in is still in Settings")
        app.buttons["Always"].firstMatch.tap()
        attach(app, "settings-audio-phone")

        app.swipeUp()
        XCTAssertTrue(app.buttons["30 s"].firstMatch.waitForExistence(timeout: 5), "no Skip step segments")
        let speech = app.buttons["settings.speech"].firstMatch
        XCTAssertTrue(speech.waitForExistence(timeout: 5), "no Speech row")
        XCTAssertTrue(app.descendants(matching: .any)["audio.settings.storage"].firstMatch.exists, "no Storage row")
        attach(app, "settings-audio-phone-2")
        speech.tap()
        XCTAssertTrue(app.navigationBars.staticTexts["Speech"].firstMatch.waitForExistence(timeout: 5)
            || app.staticTexts["Speech"].firstMatch.waitForExistence(timeout: 1), "Speech did not open")
    }
}
