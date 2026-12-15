// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The way from launch to a notebook on an iPhone: the Notes tab, All notes, the notebook. Each step waits for
/// what it taps and for the screen the tap leads to, and taps again when that screen did not come. The fixed waits
/// this replaces lost under load (15 and over): tabs that open over the library at launch came after the test's 3 s
/// look for them and covered All notes, and a tap sent while a screen was still sliding in was dropped by UIKit
/// ("no notebook in All notes", "canvas not shown").
/// The phone's tabs, found wherever the system draws them. In a tab bar they are `app.tabBars.buttons`; where the
/// window is wider than a phone's (the iPhone Duo open), iOS draws the same tabs as a column at the side, and there
/// is no TabBar element. Each tab button carries its symbol as its identifier, so the tab is found by that.
@MainActor
enum PhoneTabs {
    /// The tabs in order, as PhoneRootView makes them: Today, Notes, Study, Tasks, Voice. Their symbols come from
    /// the app (PhoneRootView, LibrarySection.systemImage, #772); change them together.
    static let symbols = ["calendar", "text.book.closed", "graduationcap", "checklist", "mic"]
    static let names = ["Today", "Notes", "Study", "Tasks", "Voice"]

    /// The tab at `index` (0 is Today), by its symbol: the same in a tab bar and in the side column, in every language.
    static func tab(_ app: XCUIApplication, _ index: Int) -> XCUIElement {
        let bar = app.tabBars.firstMatch
        // Scrolled down, the bar folds to the current tab alone (iOS 26, value "Collapsed"; M12e: All notes scrolled
        // after Back, no Study tab): its one button unfolds it.
        let place = "lumen.tab." + names[index].lowercased()
        let lumen = bar.buttons[place].firstMatch
        if lumen.exists { return lumen }
        // Native tabs can expose just their localized label when the icon is drawn.
        let labels = [names[index], ["اليوم", "الملاحظات", "الدراسة", "المهام", "الصوت"][index],
                      ["Vandaag", "Notities", "Leren", "Taken", "Spraak"][index]]
        let labeled = bar.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
        if labeled.exists { return labeled }
        let shown = bar.exists ? bar.buttons.count : 0
        if shown == 1 {
            bar.buttons.firstMatch.tap()
            _ = bar.buttons.element(boundBy: 1).waitForExistence(timeout: 2)
            if lumen.exists { return lumen }
            if labeled.exists { return labeled }
        }
        let scope = bar.exists ? bar.buttons : app.buttons
        let symbol = symbols[index]
        let byIdentifier = scope.matching(identifier: symbol).firstMatch
        // At the largest text sizes the button has no identifier and the symbol is on its image ("text.book.closed.fill").
        // Rows can show the same symbol (All notes): the tab is the smallest such button. Right after launch the
        // tabs may not be there yet, so this looks for either for up to 10 s.
        let withImage = scope.containing(NSPredicate(format: "identifier BEGINSWITH %@", symbol))
        for _ in 0..<10 {
            if byIdentifier.exists { return byIdentifier }
            if labeled.exists { return labeled }
            let candidates = withImage.allElementsBoundByIndex.filter { $0.exists && $0.frame.width > 0 }
            if let tab = candidates.min(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }) { return tab }
            _ = byIdentifier.waitForExistence(timeout: 1)
        }
        return byIdentifier
    }

    /// The tab named `name` in English ("Notes"), found by its symbol so it works in Arabic and Dutch too.
    static func tab(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        guard let index = names.firstIndex(of: name) else { return app.buttons[name] }
        return tab(app, index)
    }
}

@MainActor
enum PhoneLibrary {
    /// Whether the app shows the iPad layout (sidebar and content) rather than the tab bar: on an iPad, and on the
    /// open iPhone Duo, whose inner screen is 951 pt wide (FoldLayout in the app; its cover, 466 × 678, has the tab
    /// bar). The width, as the app decides it (FoldLayout.tabletShellMinWidth): a plain iPhone is 874 pt tall but
    /// only 402 wide, and the open Duo's window is 951 wide. Ask after launch.
    ///
    /// What is on screen decides: the sidebar's All notes (the iPad shell) or the phone's Today tab. The window's
    /// width alone could be read just after launch, before the open Duo's window has its wide size, and sent a
    /// test down the phone path there (run 1 on the open Duo: "no All notes", "Pinned is not on the Notes tab").
    static func usesTabletShell(_ app: XCUIApplication) -> Bool {
        if UIDevice.current.userInterfaceIdiom == .pad {
            // An iPad window narrowed for a test (`-ui.windowWidth`, IPadSizesUITests) has the tab bar when compact.
            guard let width = testWindowWidth(app) else { return true }
            return width >= 640
        }
        let sidebar = app.descendants(matching: .any).matching(identifier: "sidebar.allNotes").firstMatch
        let today = app.buttons.matching(identifier: PhoneTabs.symbols[0]).firstMatch
        for _ in 0..<20 {
            if sidebar.exists { return true }
            if app.tabBars.firstMatch.exists || today.exists { return false }
            _ = sidebar.waitForExistence(timeout: 0.5)
        }
        return isWideWindow(app)
    }

    /// The width an iPad test window was narrowed to with `-ui.windowWidth`, if any.
    static func testWindowWidth(_ app: XCUIApplication) -> Double? {
        guard let index = app.launchArguments.firstIndex(of: "-ui.windowWidth"), index + 1 < app.launchArguments.count else {
            return nil
        }
        return Double(app.launchArguments[index + 1])
    }

    /// Whether the window is as wide as the open Duo's (700 pt and more): for a test that is already past the
    /// library, when the window has its size.
    static func isWideWindow(_ app: XCUIApplication) -> Bool {
        let window = app.windows.firstMatch
        return window.exists && window.frame.width >= 700
    }

    /// Back, in the navigation stack. UIKit's back button is `BackButton`; on the Duo's cover (iOS 27.1) it sits in
    /// the trailing column beside the tab bar, outside the navigation bar, so the bar's first button is not it
    /// (run 2: "No matches found for Descendants matching type Button" in NavigationBar 'Pinned').
    static func back(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let back = app.buttons["BackButton"].firstMatch
        if back.waitForExistence(timeout: 2) {
            back.tap()
            return
        }
        let first = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(first.waitForExistence(timeout: 3), "no back button", file: file, line: line)
        first.tap()
    }

    /// A button of the bar over the keyboard, by its label: in the toolbar, or, where the system moves bar items out
    /// of it (the Duo's cover), anywhere in the app.
    static func keyboardBarButton(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        let inBar = app.toolbars.buttons[label].firstMatch
        return inBar.exists ? inBar : app.buttons[label].firstMatch
    }

    /// Taps `element` until `next` is there, up to four times. Unless `keepTabs`, tabs over the library are put
    /// away first (Library in the tab strip).
    private static func tap(_ element: XCUIElement, until next: XCUIElement, in app: XCUIApplication,
                            wait: TimeInterval = 10, keepTabs: Bool = false) -> Bool {
        for _ in 0..<4 {
            if next.exists { return true }
            let library = app.buttons["workspace.library"]
            if !keepTabs, library.exists, library.isHittable { library.tap() }
            if element.waitForExistence(timeout: 15), element.isHittable { element.tap() }
            if next.waitForExistence(timeout: wait) { return true }
        }
        return next.exists
    }

    /// The Notes tab of the library, past any tabs over it, with All notes on screen. At the largest text sizes
    /// on a short screen (the iPhone Duo open) All notes sits below the fold, and a List row off screen is not in
    /// the tree at all, so the list is dragged up until it shows. The tab is not tapped again for that: a tap on
    /// the tab that is already shown scrolls its list back to the top.
    static func showNotes(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        // In the iPad layout All notes is the sidebar's place at launch.
        if usesTabletShell(app) { return }
        let allNotes = app.buttons["notes.allNotes"].firstMatch
        let anyRow = NSPredicate(format: "identifier BEGINSWITH 'notes.'")
        let home = app.buttons.matching(anyRow).firstMatch
        XCTAssertTrue(tap(PhoneTabs.tab(app, "Notes"), until: home, in: app),
                      "no Notes list on the Notes tab", file: file, line: line)
        let list = app.collectionViews.containing(anyRow).firstMatch
        for _ in 0..<8 where !(allNotes.exists && allNotes.isHittable) {
            guard list.exists else { break }
            // A press, then a drag: no fling, so All notes is not carried past the top.
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            let to = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            from.press(forDuration: 0.1, thenDragTo: to)
            _ = allNotes.waitForExistence(timeout: 1)
        }
        XCTAssertTrue(allNotes.exists, "no All notes on the Notes tab", file: file, line: line)
    }

    /// Opens the sample notebook, or the one whose title contains `titled`, and returns its canvas.
    @discardableResult
    static func openNotebook(_ app: XCUIApplication, titled: String? = nil,
                             file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        var notebooks = app.buttons.matching(identifier: "library.notebook")
        // All notes lists every note, newest first (decision 4): the first screen may hold only notes and files, so
        // "All notes is shown" is any tile, and the notebook is scrolled to below.
        let anyTile = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["library.notebook", "library.note", "library.file"])).firstMatch
        if usesTabletShell(app) {
            // The iPad layout (the open Duo) opens on All notes.
            let library = app.buttons["workspace.library"]
            if library.waitForExistence(timeout: 3), library.isHittable { library.tap() }
        } else {
            showNotes(app, file: file, line: line)
            let allNotes = app.buttons["notes.allNotes"].firstMatch
            XCTAssertTrue(tap(allNotes, until: anyTile, in: app, wait: 15),
                          "All notes did not open", file: file, line: line)
        }
        if let titled { notebooks = notebooks.matching(NSPredicate(format: "label CONTAINS %@", titled)) }
        let notebook = notebooks.firstMatch
        // Until it can be tapped, not only until it exists: on the open Duo the content column's tiles are 284 pt
        // tall and the notebooks come after the folders, in the tree but below the screen (run 5c: "canvas not
        // shown", the tile never hittable). The column with the tiles is swiped, not the window's middle (the hinge).
        let grid = app.scrollViews.containing(NSPredicate(format: "identifier IN %@", ["library.notebook", "library.note", "library.file"])).firstMatch
        // At the largest text size a tile fills the screen's width and the notes come first: more swipes there
        // (M12f iPhone, largest size: no notebook after six).
        for attempt in 0..<14 where !(notebook.waitForExistence(timeout: attempt == 0 ? 3 : 1) && notebook.isHittable) {
            if grid.exists { grid.swipeUp() } else { app.swipeUp() }
        }
        XCTAssertTrue(notebook.exists, "no notebook \(titled ?? "") in All notes", file: file, line: line)
        // Once the editor opens the notebook is no longer on screen, so no second tap goes out.
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(tap(notebook, until: canvas, in: app, wait: 15, keepTabs: true),
                      "canvas not shown", file: file, line: line)
        return canvas
    }
}

@MainActor
enum SidebarList {
    /// The iPad sidebar's row `id`, scrolled into view. The system sidebar list (List(.sidebar), #778) makes only the
    /// rows on screen, so a row below the fold is not in the tree until the list itself scrolls; `app.swipeUp()`
    /// scrolls the content beside it (run 4: "Tasks not in the sidebar" with the demo library's folders).
    static func row(_ app: XCUIApplication, _ id: String) -> XCUIElement {
        // A button or a pop-up button: a row with a menu reads as a pop-up button (b11c iPad: "sidebar.study" not
        // among the buttons, "computed Button from legacy attributes vs PopUpButton").
        let rowTypes = [XCUIElement.ElementType.button, .popUpButton].map { NSNumber(value: $0.rawValue) }
        let row = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == %@ AND elementType IN %@", id, rowTypes)).firstMatch
        let list = app.collectionViews.containing(NSPredicate(format: "identifier BEGINSWITH 'sidebar.'")).firstMatch
        // Clear of the sync card pinned at the sidebar's foot too: a row scrolled under it counts as hittable, but a
        // tap there opens Sync and devices (run 6: Study and Tasks never opened, Settings did).
        let card = app.buttons["sidebar.sync"].firstMatch
        // Below the sidebar's own top bar too: a row half under it counts as hittable, but its activation point is not
        // (b11f iPad, Arabic, largest text: "sidebar.allNotes" from y -49 to 144 under the bar, "Activation point
        // invalid").
        let bar = LibraryTestSteps.sidebarToggle(app)
        let window = app.windows.firstMatch
        func barFoot() -> CGFloat { bar.exists && bar.frame.height > 0 ? bar.frame.maxY : 0 }
        func windowFoot() -> CGFloat { window.exists && window.frame.height > 0 ? window.frame.maxY : .greatestFiniteMagnitude }
        func whole(_ element: XCUIElement) -> Bool {
            guard element.exists else { return false }
            let f = element.frame
            guard !f.isEmpty, f.minY >= barFoot() - 1, f.maxY <= windowFoot() + 1 else { return false }
            return element.isHittable
        }
        func clear() -> Bool {
            guard whole(row) else { return false }
            // Settings is on the card itself, beside Sync (M12f iPad, largest size: never clear of it, so the list
            // was dragged away from it).
            guard id != "settings.open", card.exists, card.frame.height > 0 else { return true }
            return row.frame.maxY <= card.frame.minY - 4
        }
        // Settings sits on the sync card, the list's last section at the accessibility sizes: always down the list, and
        // farther (M12g iPad, Arabic, largest text: four drags down did not reach it, then four back up undid them).
        let atFoot = id == "settings.open"
        // The rows on screen, to tell when a drag moved nothing: the list is at that end, so the row is the other way.
        // Checked by frame rather than isHittable: a row half-clipped under the top bar throws "Activation point invalid"
        // when isHittable is queried (iPad, Arabic, largest text).
        let rows = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'sidebar.' AND elementType IN %@", rowTypes))
        func onScreen() -> [String] {
            let top = barFoot(), foot = windowFoot()
            return rows.allElementsBoundByIndex.compactMap { el in
                let f = el.frame
                guard !f.isEmpty, f.maxY > top, f.minY < foot else { return nil }
                return "\(el.identifier)@\(Int((f.minY / 8).rounded()))"
            }
        }
        // nil: not known yet; true: up the list (back), false: down.
        var goingUp: Bool? = nil
        // Drags in a row that moved nothing: one can be a drag that didn't take (b11c iPad, largest text: one still drag
        // turned the search up the list for good, and Study, farther down, was never reached), so the way turns at two.
        var still = 0
        // The list's first row whole on screen: the list is at its top, so a row not in the tree is down the list,
        // whatever the drags so far said (b11f iPad, largest text: the scroll bar stayed at 0 % for sixteen drags).
        let first = app.descendants(matching: .any)["sidebar.libraries"].firstMatch
        // Drags that moved nothing so far, to press somewhere else in the list next time: a drag that doesn't take at
        // one spot keeps not taking there.
        var misses = 0
        for _ in 0..<(atFoot ? 14 : 16) where !clear() {
            guard list.exists else { app.swipeUp(); continue }
            // A press, then a slow drag, inside the part of the list on screen: a swipe on the list's middle didn't
            // scroll it (run 4b: the scroll bar stayed at 0 %; the sidebar starts 100 pt left of the screen in
            // landscape, so its middle is near the edge).
            let frame = list.frame
            let visibleMinX = max(frame.minX, 0)
            let visibleMaxX = window.exists && window.frame.width > 0 ? min(frame.maxX, window.frame.maxX) : frame.maxX
            let visibleWidth = max(visibleMaxX - visibleMinX, 1)
            let inset = min([100, 200, 150][misses % 3], visibleWidth - 20)
            let dx = (visibleMinX + max(inset, 10) - frame.minX) / max(frame.width, 1)
            if !row.exists, whole(first) { goingUp = false; still = 0 }
            // Back up when the row is above the screen, or when a drag down moved nothing (the list is at its foot):
            // a list left scrolled to its foot hides the rows at its top (M12e iPad: "Study not in the sidebar";
            // M12h iPad, Arabic, largest text: four drags up after four down did not reach Study).
            let above = row.exists && row.frame.height > 0 && row.frame.maxY <= frame.minY + frame.height / 2
            // And down when it is in the lower half, cut off by the window's foot, whatever the way so far.
            let below = row.exists && row.frame.height > 0 && row.frame.minY >= frame.minY + frame.height / 2
            let back = !atFoot && (above || (goingUp == true && !below))
            let low = misses % 2 == 1
            let (start, end): (CGFloat, CGFloat) = back ? (low ? 0.4 : 0.3, low ? 0.85 : 0.75)
                : (low ? 0.85 : 0.75, low ? 0.4 : 0.3)
            let before = onScreen()
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: start))
            let to = list.coordinate(withNormalizedOffset: CGVector(dx: dx, dy: end))
            from.press(forDuration: 0.1, thenDragTo: to)
            _ = row.waitForExistence(timeout: 1)
            if !row.exists, onScreen() == before { misses += 1 }
            if !atFoot, !row.exists, onScreen() == before {
                still += 1
                if still >= 2 { goingUp = !back; still = 0 }
            } else {
                still = 0
            }
        }
        // Until the list has stopped: a tap on a list that is still gliding only stops it and opens nothing (run 5:
        // Study and Tasks were found, but their screens didn't open).
        var last = row.exists ? row.frame : .null
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.15)
            let now = row.exists ? row.frame : .null
            if now == last { break }
            last = now
        }
        return row
    }
}
