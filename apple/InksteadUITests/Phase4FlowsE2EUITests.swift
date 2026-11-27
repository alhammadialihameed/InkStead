// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The Phase 4 gate's end-to-end walks: one test per Apple flow whose main path has no single test on main yet, each
/// from launch to the end of the path, on an iPad (landscape) and on an iPhone (the open iPhone Duo takes the iPad
/// path, `PhoneLibrary.usesTabletShell`). Flows walked elsewhere are listed in the Phase 4 e2e table: 3 Markdown
/// Simple, 6 Flashcards Simple and 11 First run have their tests in MarkdownModesUITests, StudyNewCardUITests and
/// FirstRunUITests.
///
/// The simulator has no Apple Pencil (finger drawing is forced with `-pen.fingerDrawing always`), no document camera
/// (`-scan.samples`), a microphone that records silence, no Face ID or passcode, and no AI engine: where a step needs
/// one of those, the test says so and stops there with XCTSkip.
final class Phase4FlowsE2EUITests: XCTestCase {
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    // MARK: Flow 1, Library

    /// Library → New › Notebook → the new notebook opens → Back → All notes lists it beside the sample.
    @MainActor
    func testFlow1LibraryNewNotebookOpensAndIsListed() {
        let app = launch()
        showAllNotes(app)
        let notebooks = app.buttons.matching(identifier: "library.notebook")
        XCTAssertTrue(notebooks.firstMatch.waitForExistence(timeout: 15), "the new library has no sample notebook")
        let before = notebooks.count

        EditorPage.openNewNotebook(app)
        XCTAssertTrue(app.staticTexts["editor.pageNumber"].firstMatch.waitForExistence(timeout: 15), "the new notebook did not open")
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 10), "no page in the new notebook")

        app.buttons["editor.back"].firstMatch.tap()
        XCTAssertTrue(notebooks.firstMatch.waitForExistence(timeout: 10), "Back did not reach All notes")
        XCTAssertTrue(wait { notebooks.count == before + 1 }, "All notes lists \(notebooks.count) notebooks, not \(before + 1)")
    }

    // MARK: Flow 2, Editor

    /// Library → open the sample → write a stroke → Back (saved) → quit → launch again → the stroke is still there.
    @MainActor
    func testFlow2EditorWriteIsSavedAcrossALaunch() {
        let app = launch(["-pen.fingerDrawing", "always"])
        var canvas = PhoneLibrary.openNotebook(app)
        let before = strokes(canvas)
        XCTAssertGreaterThanOrEqual(before, 0, "the canvas tells no stroke count")

        EditorPage.point(app, canvas, 0.3, 0.2).press(forDuration: 0.1, thenDragTo: EditorPage.point(app, canvas, 0.7, 0.25))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the stroke was not added: \(strokes(canvas))")
        XCTAssertTrue(app.buttons["editor.undo"].firstMatch.isEnabled, "the stroke is not on the undo stack")

        // Back saves the notebook and closes it.
        app.buttons["editor.back"].firstMatch.tap()
        XCTAssertTrue(app.buttons["library.notebook"].firstMatch.waitForExistence(timeout: 10), "Back did not reach the library")

        // The same library again: no reset this time.
        app.terminate()
        app.launchArguments.removeAll { $0 == "-library.reset" }
        app.launch()
        canvas = app.otherElements["editor.canvas"].firstMatch
        if !canvas.waitForExistence(timeout: 5) { canvas = PhoneLibrary.openNotebook(app) }
        XCTAssertTrue(wait(timeout: 10) { self.strokes(canvas) == before + 1 },
                      "the stroke was not saved: \(strokes(canvas)) strokes, \(before + 1) expected")
    }

    // MARK: Flow 4, PDF and ePub

    /// Library → the PDF → a long press selects a line → a highlight color → Back → open it again → the highlight is
    /// still on the line, as a highlight.
    @MainActor
    func testFlow4PDFHighlightIsKeptAfterClosing() {
        let app = launch(["-demo.coreGaps"])
        showAllNotes(app)
        let pdf = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Mechanics")).firstMatch
        reveal(pdf, in: app)
        XCTAssertTrue(pdf.waitForExistence(timeout: 15), "the PDF is not in the library")
        pdf.tap()
        waitForPDF(app)

        let pages = app.descendants(matching: .any)["pdf.pages"].firstMatch
        let line = pages.coordinate(withNormalizedOffset: CGVector(dx: 0.45, dy: 0.2))
        line.press(forDuration: 1.0)
        let bar = app.descendants(matching: .any)["pdf.selectionBar"].firstMatch
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "a long press on a line shows no selection bar")
        let color = bar.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "pdf.highlight.")).firstMatch
        XCTAssertTrue(color.exists, "no highlight colors in the selection bar")
        color.tap()
        XCTAssertTrue(bar.waitForNonExistence(timeout: 5), "the selection bar stayed after highlighting")

        // Closed and opened again: the mark is kept.
        app.buttons["pdf.back"].firstMatch.tap()
        XCTAssertTrue(pdf.waitForExistence(timeout: 10), "Back did not reach the library")
        pdf.tap()
        waitForPDF(app)
        line.tap()
        let kind = app.otherElements["pdf.highlight.kind"].firstMatch
        XCTAssertTrue(kind.waitForExistence(timeout: 5), "the highlight is gone after the PDF closed")
        XCTAssertTrue(kind.buttons["Highlight"].isSelected, "the mark is not a highlight")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(kind.waitForNonExistence(timeout: 5), "the mark's menu stayed open")
    }

    // MARK: Flow 5, Recording and transcript

    /// A notebook → Record → write while it records → Stop → the player → the transcript beside the page.
    /// The words of a transcript are not checked: the simulator's microphone records silence, and the speech model
    /// is a download.
    @MainActor
    func testFlow5RecordThenOpenTheTranscript() throws {
        // The system's microphone alert is in the simulator's language: Allow is its last button.
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        // The first-recording notice has its own test.
        let app = launch(["-pen.fingerDrawing", "always", "-audio.noticeShown", "YES"])
        let canvas = PhoneLibrary.openNotebook(app)

        // On a phone Record is in More (M9).
        if !isPad { app.buttons["editor.more"].firstMatch.tap() }
        let record = app.buttons["editor.record"].firstMatch
        XCTAssertTrue(record.waitForExistence(timeout: 5), "no Record")
        record.tap()
        let capsule = app.buttons["audio.capsule"].firstMatch
        if !capsule.waitForExistence(timeout: 3) {
            // The permission alert is handled on the next interaction.
            app.swipeUp(velocity: .slow)
        }
        XCTAssertTrue(capsule.waitForExistence(timeout: 10), "recording did not start (microphone permission?)")

        EditorPage.point(app, canvas, 0.3, 0.3).press(forDuration: 0.1, thenDragTo: EditorPage.point(app, canvas, 0.6, 0.32))
        // A recording of a moment, not of nothing: the elapsed time passes one second.
        let elapsed = app.descendants(matching: .any)["audio.elapsed"].firstMatch
        _ = wait(timeout: 3) { (elapsed.label + (elapsed.value as? String ?? "")).contains("0:01") }

        capsule.tap()
        let stop = app.buttons["audio.stop"].firstMatch
        XCTAssertTrue(stop.waitForExistence(timeout: 5), "recording card not shown")
        stop.tap()
        let show = app.buttons["audio.showPlayer"].firstMatch
        XCTAssertTrue(show.waitForExistence(timeout: 10), "no player after stopping")
        XCTAssertFalse(capsule.exists, "still recording after Stop")
        show.tap()
        XCTAssertTrue(app.buttons["audio.play"].firstMatch.waitForExistence(timeout: 5), "the player did not open")

        // The transcript: in the title bar on an iPad, in More on a phone.
        var transcript = app.buttons["editor.transcript"].firstMatch
        if !transcript.waitForExistence(timeout: 3) {
            app.buttons["editor.more"].firstMatch.tap()
            transcript = app.buttons["editor.more.transcript"].firstMatch
        }
        guard transcript.waitForExistence(timeout: 5) else {
            throw XCTSkip("this build has no speech library, so there is no transcript to open")
        }
        transcript.tap()
        XCTAssertTrue(app.buttons["transcript.close"].firstMatch.waitForExistence(timeout: 5), "the transcript did not open")
    }

    // MARK: Flow 7, Sync

    /// Settings › Sync and devices → Same Wi-Fi only → Turn on → sync is on (status and Turn off) → Turn off again,
    /// so the next test starts with sync off. Own server, own cloud and pairing need a server or an account.
    @MainActor
    func testFlow7TurnSyncOnOverTheSameWiFi() {
        // The local network alert, if the system asks: Allow is its last button.
        addUIInterruptionMonitor(withDescription: "Local network") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        let app = launch()
        openSettingsGroup(app, "settings.group.sync")

        let lan = app.buttons["sync.choose.lan"].firstMatch
        scrollTo(lan, in: app, anchor: "sync.")
        XCTAssertTrue(lan.waitForExistence(timeout: 5), "no Same Wi-Fi only: is sync off?")
        lan.tap()
        let start = app.buttons["sync.lan.start"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 5), "the Same Wi-Fi page did not open")
        XCTAssertTrue(start.isEnabled, "Turn on waits for a device name")
        start.tap()

        let headline = app.staticTexts["sync.status.headline"].firstMatch
        XCTAssertTrue(headline.waitForExistence(timeout: 20), "sync did not turn on")
        XCTAssertFalse(headline.label.isEmpty)
        let turnOff = app.descendants(matching: .any)["sync.turnOff"].firstMatch
        scrollTo(turnOff, in: app, anchor: "sync.")
        XCTAssertTrue(turnOff.exists, "no Turn off sync on the sync page")

        // Off again: it asks first.
        turnOff.tap()
        let confirm = app.buttons["Turn off sync"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Turn off did not ask first")
        confirm.tap()
        XCTAssertTrue(headline.waitForNonExistence(timeout: 15), "sync stayed on")
    }

    // MARK: Flow 8, Settings and app lock

    /// Settings › Privacy → App lock is there → Preview lock screen and back → launched with the lock on, the lock
    /// screen covers the library. Turning the lock on and unlocking need a passcode or Face ID, which the simulator
    /// does not have.
    @MainActor
    func testFlow8SettingsAppLockPreviewAndLockScreen() {
        let app = launch()
        openSettingsGroup(app, "settings.group.privacy")

        let toggle = app.descendants(matching: .any)["applock.toggle"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "no Lock Inkstead in Privacy")
        let preview = app.buttons["settings.lockPreview"].firstMatch
        scrollTo(preview, in: app, anchor: "applock.")
        XCTAssertTrue(preview.exists, "no Preview lock screen")
        preview.tap()
        let back = app.descendants(matching: .any)["lockPreview.back"].firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "the lock screen preview did not open")
        back.tap()
        XCTAssertTrue(back.waitForNonExistence(timeout: 5), "the preview stayed")
        app.buttons["settings.done"].firstMatch.tap()

        // The lock on (as the switch would leave it): the lock screen at launch, and nothing behind it reachable.
        app.terminate()
        app.launchArguments += ["-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":false}""#]
        app.launch()
        let unlock = app.buttons["applock.unlock"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 15), "the lock screen did not show")
        XCTAssertFalse(unlock.label.isEmpty, "Unlock has no label")
        // Unlock itself asks for the passcode or Face ID: not on the simulator.
    }

    // MARK: Flow 9, Tasks

    /// Tasks → New task → a name, due today → Add task → the task is listed → its box ticks it off.
    @MainActor
    func testFlow9NewTaskIsListedAndTicked() {
        let app = launch()
        if PhoneLibrary.usesTabletShell(app) {
            let tasks = app.buttons["sidebar.tasks"].firstMatch
            for _ in 0..<4 where !(tasks.exists && tasks.isHittable) { app.swipeUp() }
            XCTAssertTrue(tasks.waitForExistence(timeout: 5), "Tasks not in the sidebar")
            tasks.tap()
        } else {
            PhoneTabs.tab(app, "Tasks").tap()
        }

        let new = app.buttons["tasks.new"].firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10), "no New task on Tasks")
        new.tap()
        let field = app.descendants(matching: .any)["tasks.new.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "New task did not open")
        field.tap()
        let name = "Buy graph paper"
        app.typeText(name)
        let add = app.buttons["tasks.new.add"].firstMatch
        XCTAssertTrue(add.isEnabled, "Add task stays off with a name")
        add.tap()

        let rows = app.descendants(matching: .any).matching(identifier: "tasks.row")
        let row = rows.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "the new task is not listed")
        let open = row.label
        // The box at the row's leading edge: the row is one accessibility element, so the box is tapped by place.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: 26, dy: 0)).tap()
        let unchanged = rows.matching(NSPredicate(format: "label == %@", open)).firstMatch
        XCTAssertTrue(unchanged.waitForNonExistence(timeout: 5), "the task was not ticked off")
    }

    // MARK: Flow 10, Scan and OCR

    /// New › Scan (sample pages; the simulator has no document camera) → Save as a PDF with Recognize text → the PDF
    /// opens → its search finds a word read from the scan.
    @MainActor
    func testFlow10ScanSaveAndFindTheRecognizedText() {
        let app = launch(["-scan.samples"])
        showAllNotes(app)
        let new = app.descendants(matching: .any).matching(identifier: "library.new").firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10), "no New in the library")
        new.tap()
        let scan = app.buttons["new.scan"].firstMatch
        // Under New › More once the New menu is the decided one (#771); at the top before that.
        let more = app.buttons["new.more"].firstMatch
        if !scan.waitForExistence(timeout: 3), more.exists { more.tap() }
        XCTAssertTrue(scan.waitForExistence(timeout: 5), "Scan not in the New menu")
        scan.tap()

        let save = app.buttons["scan.save"].firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 20), "Review scan not shown")
        save.tap()
        let go = app.buttons["scan.save.go"].firstMatch
        XCTAssertTrue(go.waitForExistence(timeout: 5), "the save sheet did not open")
        go.tap()
        XCTAssertTrue(app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20), "the PDF did not open")

        // Search: in the title bar on an iPad, in More on a phone.
        let search = app.buttons["pdf.search"].firstMatch
        if search.waitForExistence(timeout: 3) {
            search.tap()
        } else {
            app.buttons["pdf.more"].firstMatch.tap()
            let item = app.buttons["pdf.more.search"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "no Search in the reader")
            item.tap()
        }
        let field = app.searchFields["pdf.search.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no search field")
        field.tap()
        field.typeText("Results")
        // The count fills in as the pages are read.
        let found = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[1-9][0-9]* results?$")).firstMatch
        XCTAssertTrue(found.waitForExistence(timeout: 150), "the scan's words are not found: text not recognized")
    }

    // MARK: Flow 12, Ink tools

    /// A new notebook → the pen writes a stroke → the eraser cuts it in two → Undo puts it back whole.
    @MainActor
    func testFlow12PenEraserAndUndo() {
        let app = launch(["-pen.fingerDrawing", "always"])
        showAllNotes(app)
        EditorPage.openNewNotebook(app)
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 15), "the new notebook did not open")
        let before = strokes(canvas)
        XCTAssertGreaterThanOrEqual(before, 0, "the canvas tells no stroke count")

        drag(app, canvas, from: CGVector(dx: 0.2, dy: 0.4), to: CGVector(dx: 0.7, dy: 0.4))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "the pen kept no stroke: \(strokes(canvas))")

        // The precise eraser, down through the middle: two pieces.
        pick(app, "tool.eraser")
        drag(app, canvas, from: CGVector(dx: 0.45, dy: 0.3), to: CGVector(dx: 0.45, dy: 0.5))
        XCTAssertTrue(wait { self.strokes(canvas) == before + 2 }, "the eraser did not cut the stroke: \(strokes(canvas))")
        Thread.sleep(forTimeInterval: 0.5)
        app.buttons["editor.undo"].firstMatch.tap()
        XCTAssertTrue(wait { self.strokes(canvas) == before + 1 }, "Undo did not bring the stroke back whole: \(strokes(canvas))")
    }

    // MARK: Flow 13, Trash

    /// All notes → an item's menu → Delete → Trash lists it → Restore → back in All notes.
    @MainActor
    func testFlow13DeleteThenRestoreFromTrash() {
        let app = launch()
        showAllNotes(app)
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 15), "no notebook in All notes")
        let name = String(notebook.label.prefix(while: { $0 != "," }))
        notebook.press(forDuration: 1.2)
        // `item.trash` once the library's item menu says Move to trash (#771); Delete before that.
        let delete = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@",
                                                      "item.trash", ["Delete", "Move to trash"])).firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 5), "no Delete in the item menu")
        delete.tap()
        let same = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label BEGINSWITH %@", "library.notebook", name)).firstMatch
        XCTAssertTrue(same.waitForNonExistence(timeout: 5), "\(name) stayed in All notes")

        openTrash(app)
        let item = app.descendants(matching: .any).matching(identifier: "trash.item").firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10), "the Trash does not list \(name)")
        item.press(forDuration: 1.2)
        let restore = app.buttons["trash.restore"].firstMatch
        XCTAssertTrue(restore.waitForExistence(timeout: 5), "no Restore in the item's menu")
        restore.tap()
        XCTAssertTrue(item.waitForNonExistence(timeout: 5), "the item stayed in the Trash")

        showAllNotes(app)
        XCTAssertTrue(same.waitForExistence(timeout: 10), "\(name) is not back in All notes")
    }

    // MARK: Flow 14, Smart notes (Ask)

    /// Settings › Audio and AI › AI → an engine on this device → Ask about your notes → a question → an answer.
    /// The simulator has no on-device model (a download) and no server or API key here, so the test stops at the
    /// engine list when no engine can be chosen. The library card and Views panel are in SmartNotesUITests
    /// (apple/p4-smart-notes).
    @MainActor
    func testFlow14AskAboutYourNotes() throws {
        let app = launch()
        openSettingsGroup(app, "settings.group.audio")
        let ai = app.buttons["settings.ai"].firstMatch
        scrollTo(ai, in: app, anchor: "settings.")
        XCTAssertTrue(ai.exists, "no AI in Audio and AI")
        ai.tap()
        let local = app.descendants(matching: .any)["ai.engine.local"].firstMatch
        XCTAssertTrue(local.waitForExistence(timeout: 5), "the AI page lists no engines")
        guard local.isEnabled else {
            throw XCTSkip("no on-device model on the simulator; Ask needs a downloaded model, a server or an API key")
        }
        local.tap()
        app.buttons["settings.done"].firstMatch.tap()

        showAllNotes(app)
        let ask = app.buttons["library.ask"].firstMatch
        XCTAssertTrue(ask.waitForExistence(timeout: 10), "no Ask about your notes with AI on")
        ask.tap()
        let field = app.descendants(matching: .any)["ai.ask.field"].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "the Ask sheet did not open")
        field.tap()
        app.typeText("What is in the welcome notebook?\n")
        // While it answers there is Stop; the answer is there when Stop has gone.
        let stop = app.buttons["Stop"].firstMatch
        _ = stop.waitForExistence(timeout: 10)
        XCTAssertTrue(stop.waitForNonExistence(timeout: 120), "no answer in two minutes")
    }

    // MARK: Steps

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if isPad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["settings.open"].firstMatch.waitForExistence(timeout: 15), "app did not start")
        return app
    }

    /// All notes: the sidebar's place in the iPad layout, the Notes tab's row on a phone.
    @MainActor
    private func showAllNotes(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            let library = app.buttons["workspace.library"]
            if library.exists, library.isHittable { library.tap() }
            let allNotes = app.buttons["sidebar.allNotes"].firstMatch
            // At the top of the sidebar: swiped back to after a trip to its end (Trash).
            for _ in 0..<4 where (allNotes.exists && !allNotes.isHittable) || (!allNotes.exists && app.buttons["sidebar.trash"].exists) {
                let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "sidebar.")).firstMatch
                if anchor.exists { anchor.swipeDown(velocity: .slow) } else { break }
            }
            if allNotes.waitForExistence(timeout: 3), allNotes.isHittable { allNotes.tap() }
            return
        }
        let allNotes = app.buttons["notes.allNotes"].firstMatch
        if !allNotes.exists {
            // Somewhere down the Notes stack: back to its home.
            for _ in 0..<3 where !allNotes.exists && app.buttons["BackButton"].firstMatch.exists {
                PhoneLibrary.back(app)
            }
        }
        PhoneLibrary.showNotes(app)
        allNotes.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "library.new").firstMatch.waitForExistence(timeout: 10),
                      "All notes did not open")
    }

    @MainActor
    private func openTrash(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            let trash = app.buttons["sidebar.trash"].firstMatch
            for _ in 0..<4 where !(trash.exists && trash.isHittable) {
                let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "sidebar.")).firstMatch
                if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp() }
            }
            XCTAssertTrue(trash.waitForExistence(timeout: 5), "no Trash in the sidebar")
            trash.tap()
            return
        }
        // The Notes home ends with Trash.
        PhoneLibrary.back(app)
        let trash = app.buttons["notes.trash"].firstMatch
        let bar = app.tabBars.firstMatch
        func clear() -> Bool {
            guard trash.exists else { return false }
            let bottom = bar.exists && bar.frame.height > 0 ? bar.frame.minY : app.windows.firstMatch.frame.maxY
            return trash.frame.maxY <= bottom - 4
        }
        for _ in 0..<6 where !clear() { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(trash.exists, "no Trash on the Notes home")
        trash.tap()
    }

    /// Opens Settings and the group `id`: beside the list on an iPad, pushed on a phone.
    @MainActor
    private func openSettingsGroup(_ app: XCUIApplication, _ id: String) {
        app.buttons["settings.open"].firstMatch.tap()
        let group = app.buttons[id].firstMatch
        // The groups are a List: rows past the bottom are made only once scrolled to. Swipe the list itself.
        for _ in 0..<6 where !(group.exists && group.isHittable) {
            let anchor = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if anchor.exists { anchor.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = group.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(group.waitForExistence(timeout: 5), "\(id) is not in Settings")
        group.tap()
    }

    /// Scrolls the page holding an element whose identifier starts with `anchor` until `element` is hittable.
    @MainActor
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, anchor: String) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            let near = app.descendants(matching: .any)
                .matching(NSPredicate(format: "identifier BEGINSWITH %@ AND NOT (identifier BEGINSWITH %@)", anchor, "settings.group."))
                .firstMatch
            if near.exists { near.swipeUp(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
            _ = element.waitForExistence(timeout: 1)
        }
    }

    /// Swipes the library until `element` shows (a long list or grid makes only what is in view).
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<4 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    @MainActor
    private func waitForPDF(_ app: XCUIApplication) {
        let opened = app.descendants(matching: .any)["pdf.title"].firstMatch.waitForExistence(timeout: 20)
        if !opened, app.staticTexts["This file can't be opened"].exists {
            XCTFail("PDFium missing: this build has no PDF engine (apple/scripts/fetch-pdfium.sh, then generate.sh)")
        }
        XCTAssertTrue(opened, "the PDF did not open")
        XCTAssertTrue(app.descendants(matching: .any)["pdf.pages"].firstMatch.waitForExistence(timeout: 10), "no pages in the reader")
    }

    /// A tool from the tray on an iPad, from the fan the pen button opens on a phone.
    @MainActor
    private func pick(_ app: XCUIApplication, _ id: String) {
        let fan = app.buttons["tool.fan"].firstMatch
        if fan.exists, fan.isHittable { fan.tap() }
        let tool = app.buttons[id].firstMatch
        XCTAssertTrue(tool.waitForExistence(timeout: 5), "\(id) is not in the tools")
        tool.tap()
    }

    @MainActor
    private func drag(_ app: XCUIApplication, _ canvas: XCUIElement, from: CGVector, to: CGVector) {
        EditorPage.point(app, canvas, from.dx, from.dy).press(forDuration: 0.05, thenDragTo: EditorPage.point(app, canvas, to.dx, to.dy))
    }

    /// The page's stroke count, as the canvas tells VoiceOver ("N strokes…", or "Empty page" in any language).
    private func strokes(_ canvas: XCUIElement) -> Int {
        let value = canvas.value as? String ?? ""
        if let count = Int(value.split(separator: " ").first ?? "") { return count }
        return value.isEmpty ? -1 : 0
    }

    private func wait(timeout: TimeInterval = 5, _ condition: @escaping () -> Bool) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
