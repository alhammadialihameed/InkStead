// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Flow 1's places (Ali's decisions 2, 10 and 11, 2026-11-26). iPad: the sidebar's top row is the library switcher,
/// whose menu has Add library… and Manage libraries…; Tags and the tools sit under a "More" header, and Share
/// library… is no longer a row. iPhone: the Notes home has Tags with Recent, Pinned and All notes, and ends with
/// Trash and My library (the same switcher).
final class LibrarySidebarUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    @MainActor
    private func launch() -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        return app
    }

    /// Opens the switcher's menu and checks its library actions, then closes it.
    @MainActor
    private func checkSwitcherMenu(_ app: XCUIApplication, _ switcher: XCUIElement) {
        let add = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@", "libraries.add", "Add library")).firstMatch
        // After a swipe the list may still glide: a tap then only stops it. Tap once the row is still, and again
        // if the menu did not open.
        for _ in 0..<2 where !add.exists {
            var last = CGRect.null
            let deadline = Date().addingTimeInterval(5)
            while Date() < deadline {
                let now = switcher.frame
                if now == last, switcher.isHittable { break }
                last = now
                Thread.sleep(forTimeInterval: 0.25)
            }
            switcher.tap()
            _ = add.waitForExistence(timeout: 5)
        }
        XCTAssertTrue(add.exists, "the switcher's menu has no Add library…")
        let manage = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@", "libraries.manage", "Manage libraries")).firstMatch
        XCTAssertTrue(manage.exists, "the switcher's menu has no Manage libraries…")
        let mine = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "My library")).firstMatch
        XCTAssertTrue(mine.exists, "the switcher's menu does not list My library")
        // A tap outside the menu closes it.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 5), "the switcher's menu stayed open")
    }

    @MainActor
    func testTheSidebarHasTheSwitcherOnTopAndAMoreHeader() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "the iPad sidebar")
        let app = launch()
        let switcher = app.descendants(matching: .any).matching(identifier: "sidebar.libraries").firstMatch
        XCTAssertTrue(switcher.waitForExistence(timeout: 15), "no library switcher in the sidebar")
        let search = app.descendants(matching: .any).matching(identifier: "sidebar.search").firstMatch
        XCTAssertTrue(search.exists, "no search in the sidebar")
        XCTAssertLessThan(switcher.frame.minY, search.frame.minY, "the switcher is not the sidebar's top row")
        XCTAssertFalse(app.descendants(matching: .any).matching(identifier: "sidebar.share").firstMatch.exists,
                       "Share library… is still a sidebar row")
        let more = app.staticTexts["More"].firstMatch
        XCTAssertTrue(more.exists, "no More header in the sidebar")
        let tags = app.descendants(matching: .any).matching(identifier: "sidebar.tags").firstMatch
        if tags.exists { XCTAssertLessThan(more.frame.minY, tags.frame.minY, "More is not over Tags") }
        checkSwitcherMenu(app, switcher)
    }

    @MainActor
    func testTheNotesHomeEndsWithTrashAndMyLibrary() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "the iPhone's Notes home")
        let app = launch()
        // The open Duo has the iPad layout: its sidebar is checked by the test above.
        try XCTSkipIf(PhoneLibrary.usesTabletShell(app), "the open Duo has the sidebar, not the Notes home")
        PhoneLibrary.showNotes(app)
        let allNotes = app.buttons["notes.allNotes"].firstMatch
        let tags = app.buttons["notes.tags"].firstMatch
        XCTAssertTrue(tags.waitForExistence(timeout: 5), "no Tags on the Notes home")
        XCTAssertLessThan(allNotes.frame.minY, tags.frame.minY, "Tags is not under All notes")
        // The end of the list: scroll down to it.
        let trash = app.buttons["notes.trash"].firstMatch
        let switcher = app.descendants(matching: .any).matching(identifier: "sidebar.libraries").firstMatch
        // Up until the row is clear of the tab bar: under the Liquid Glass bar (and its dimming) a row still counts
        // as hittable, but a tap there reaches the bar, not the row (r1c).
        func clear() -> Bool {
            guard switcher.exists else { return false }
            let bar = app.tabBars.firstMatch
            let bottom = bar.exists && bar.frame.height > 0 ? bar.frame.minY : app.windows.firstMatch.frame.maxY
            return switcher.frame.maxY <= bottom - 4
        }
        for _ in 0..<6 where !clear() { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(clear(), "My library stays under the tab bar: \(switcher.frame)")
        XCTAssertTrue(trash.exists, "no Trash on the Notes home")
        XCTAssertTrue(switcher.exists, "no My library on the Notes home")
        XCTAssertLessThan(tags.frame.minY, trash.frame.minY, "Trash is not after Tags")
        XCTAssertLessThan(trash.frame.minY, switcher.frame.minY, "My library is not after Trash")
        if let folder = app.buttons.matching(identifier: "notes.folder").allElementsBoundByIndex.last, folder.exists {
            XCTAssertLessThan(folder.frame.minY, trash.frame.minY, "Trash and My library are not after the folders")
        }
        checkSwitcherMenu(app, switcher)
    }
}
