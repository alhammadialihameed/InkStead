// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest

/// The Lumen iPad sidebar's foot (`-lumen.all`, Debug builds): the list of places ends above the sync row, so its
/// last rows (Tasks, Trash) never show through "On this iPad", and scrolled to the end they sit wholly above it.
final class LumenSidebarFooterUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    @MainActor
    func testExtraPlacesKeepTaskFilesInTasksAndTodayInTheFirstGroup() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad, "The sidebar belongs to the tablet shell")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let app = XCUIApplication()
        app.launchArguments = UITestLaunch.fresh() + ["-lumen.all", "-lumen.extraPlaces", "-demo.seed"]
        UITestLaunch.silenceLogs(app)
        app.launch()
        LibraryTestSteps.showSidebar(app)
        XCTAssertTrue(SidebarList.row(app, "sidebar.today").isHittable)
        XCTAssertTrue(SidebarList.row(app, "sidebar.knowledge.hub").isHittable)
        let any = app.descendants(matching: .any)
        for id in ["sidebar.knowledge.today", "sidebar.knowledge.todo", "sidebar.knowledge.calendar"] {
            XCTAssertFalse(any[id].firstMatch.exists, id)
        }
        SidebarList.row(app, "sidebar.tasks").tap()
        XCTAssertTrue(any["tasks.list.all"].firstMatch.waitForExistence(timeout: 10))
        for file in ["todo.txt", "calendar.txt"] {
            XCTAssertTrue(app.buttons[file].firstMatch.waitForExistence(timeout: 5), file)
        }
    }

    @MainActor
    func testTheSidebarListEndsAboveTheFooter() throws {
        // The sidebar can stay collapsed across launches, even in landscape.
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        for language in ["en", "ar"] {
            let app = XCUIApplication()
            app.launchArguments += UITestLaunch.fresh(language: language) + ["-lumen.all", "-demo.seed"]
            UITestLaunch.silenceLogs(app)
            app.launch()
            guard PhoneLibrary.usesTabletShell(app) else {
                app.terminate()
                throw XCTSkip("The sidebar and its footer are the iPad shell's; a phone has the tab bar.")
            }
            LibraryTestSteps.showSidebar(app)
            // The list is the collection that holds the places; the footer is the sync row with Settings, the
            // sidebar's last controls. Found by what they hold, so the test reads any layout of the sidebar.
            let allNotes = app.descendants(matching: .any)["sidebar.allNotes"].firstMatch
            XCTAssertTrue(allNotes.waitForExistence(timeout: 20), "no All notes in the sidebar (\(language))")
            let place = CGPoint(x: allNotes.frame.midX, y: allNotes.frame.midY)
            let lists = app.collectionViews.allElementsBoundByIndex
            guard let list = lists.first(where: { $0.frame.contains(place) }) else {
                XCTFail("no list holds All notes (\(language)): \(allNotes.frame); lists \(lists.map(\.frame))")
                return
            }
            let footer = app.descendants(matching: .any)["settings.open"].firstMatch
            XCTAssertTrue(footer.waitForExistence(timeout: 10), "no Settings at the sidebar's foot (\(language))")
            let listFrame = list.frame, footerTop = footer.frame.minY
            XCTAssertLessThanOrEqual(listFrame.maxY, footerTop + 0.5,
                                     "the list runs under the footer (\(language)): \(listFrame) \(footer.frame)")

            // Scrolled to the end, the last place is wholly above the footer. Swiped where the list was: once its
            // top places scroll away, the list is no longer found by them.
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let from = origin.withOffset(CGVector(dx: listFrame.midX, dy: listFrame.minY + listFrame.height * 0.75))
            let to = origin.withOffset(CGVector(dx: listFrame.midX, dy: listFrame.minY + listFrame.height * 0.15))
            for _ in 0..<5 { from.press(forDuration: 0.05, thenDragTo: to) }
            let trash = app.descendants(matching: .any)["sidebar.trash"].firstMatch
            XCTAssertTrue(trash.waitForExistence(timeout: 5), "no Trash in the sidebar (\(language))")
            XCTAssertLessThanOrEqual(trash.frame.maxY, footerTop + 0.5,
                                     "Trash sits under the footer (\(language)): \(trash.frame) footer top \(footerTop)")
            app.terminate()
        }
    }
}
