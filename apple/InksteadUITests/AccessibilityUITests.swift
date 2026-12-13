// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// Runs the system accessibility audit on the main screens: the library,
/// the notebook editor, a Markdown note, the graph, Settings and the lock
/// screen. At the default text size it checks labels, traits, hit regions,
/// element detection and contrast (UI-22); the text size checks run at the
/// largest size. design/accessibility.md has the rules these checks stand for.
final class AccessibilityUITests: XCTestCase {
    /// The iPad audits run in portrait with the sidebar shown. On Xcode 27.2 with the iOS 26.5 iPad simulator a
    /// landscape run is not measurable: the screen buffer stays portrait while the app lays out in landscape, so the
    /// audit's screenshot comes back turned a quarter and cut off (a black band on one side), and it reads contrast
    /// and clipping from the wrong pixels (Contrast failed on every sidebar row, left or right landscape alike).
    static let padOrientation: UIDeviceOrientation = .portrait

    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated {
            XCUIDevice.shared.orientation = .portrait
        }
        super.tearDown()
    }

    @MainActor
    func testLibraryEditorAndSettings() throws {
        let app = launch()
        var issues: [String] = []

        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10), "no notebook in All notes")
        // The sidebar's rows are audited too: in portrait the iPad keeps it hidden until shown.
        if PhoneLibrary.usesTabletShell(app) { LibraryTestSteps.showSidebar(app) }
        // Text still fading in reads as low contrast; the sidebar just shown settles its glass for longer (iPad portrait:
        // after 1 s its section headers read as low contrast, measured 18.8:1 in the same screenshot).
        Thread.sleep(forTimeInterval: PhoneLibrary.usesTabletShell(app) ? 3 : 1)
        // The sidebar's section headers and its empty Folders line, as shown in portrait: the audit sometimes reads
        // them as low contrast while the sidebar's glass settles. Measured on the audit's screenshot (iPad portrait,
        // light, 2026-12-11): 'Folders' and 'More' #0B0B0F on #FAFAFA, 18.8:1; 'No folders yet' #5B5B5F, 6.5:1.
        audit(app, "library", contrastMeasured: ["Folders", "More", "No folders yet"], into: &issues)
        // The portrait sidebar lies over the notes; a tap beside it puts it away.
        if PhoneLibrary.usesTabletShell(app), app.buttons["sidebar.allNotes"].firstMatch.isHittable {
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6)).tap()
        }

        notebook.tap()
        let canvas = app.otherElements["editor.canvas"].firstMatch
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "canvas not shown")
        // The page tells VoiceOver where it is, not just "Page".
        XCTAssertTrue(canvas.label.contains("1"), "the page has no number: \(canvas.label)")
        // Each text box on the page is read with its text (AccessibilityTests
        // checks how). The audit can't reach the boxes below the visible part
        // of the page and calls them elements without a description.
        let boxes = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Text box: '"))
        XCTAssertGreaterThan(boxes.count, 0, "the sample's text boxes are not read")
        // The page strip's numbers are one muted color: '4' measured #5B5B5F on white, 6.8:1 (#545458 since main's
        // eye comfort change, darker still), the same as '2' and '3'; the audit flags whichever thumbnail is still
        // loading (train 6 part 5, iPad: '2', "nearly passed").
        audit(app, "notebook editor", describingElementsOffScreen: false, contrastMeasured: ["2", "3", "4"], into: &issues)

        app.buttons["editor.back"].firstMatch.tap()
        // On the iPhone Settings is on each tab's first screen, not on All notes pushed over Notes (HIG: Tab bars).
        if !PhoneLibrary.usesTabletShell(app) { PhoneTabs.tab(app, "Today").tap() } else { LibraryTestSteps.showSidebar(app) }
        let settings = app.buttons["settings.open"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 10), "settings button not found")
        settings.tap()
        // Any group row: About is the list's last row, off screen, and Theme is a level down (r6c, iPhone and iPad).
        let group = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'settings.group.' OR identifier == 'settings.about'")).firstMatch
        XCTAssertTrue(group.waitForExistence(timeout: 5), "Settings did not open")
        // Wait for the Settings sheet slide-in animation to finish before measuring contrast.
        var lastGroupFrame = group.frame
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.2)
            if group.frame == lastGroupFrame { break }
            lastGroupFrame = group.frame
        }
        Thread.sleep(forTimeInterval: 0.5)
        // The library shows beside the settings sheet but is out of reach
        // while the sheet is up; the audit reads its text as text without an
        // element, with no element to point at.
        // 'Appearance' sits under the white General card's shadow, and the library's 'Pinned' row lies right under it
        // behind the sheet; the audit reports low contrast. Measured on the r8 iPad screenshot: dark text on
        // (233, 238, 238), about 15:1 (ipad-settings-appearance-2026-11-28). Only that label, only here.
        audit(app, "settings", detectingTextOutsideElements: false, contrastMeasured: ["Appearance"], into: &issues)

        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    @MainActor
    func testMarkdownNoteAndGraph() throws {
        let app = launch()
        var issues: [String] = []

        // The new library is ready once the sample shows.
        XCTAssertTrue(app.buttons["library.notebook"].firstMatch.waitForExistence(timeout: 10), "no notebook in All notes")
        let new = app.descendants(matching: .any).matching(identifier: "library.new").firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 10), "New menu not found")
        new.tap()
        app.buttons["new.note"].firstMatch.tap()
        let title = app.descendants(matching: .any).matching(identifier: "markdown.title").firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 10), "Markdown editor not shown")
        audit(app, "markdown editor", into: &issues)

        let graph = app.descendants(matching: .any).matching(identifier: "markdown.graph").firstMatch
        if graph.waitForExistence(timeout: 3) {
            graph.tap()
            XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "graph.panel").firstMatch.waitForExistence(timeout: 5))
            audit(app, "graph", into: &issues)
        }

        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    @MainActor
    func testLockScreen() throws {
        // App lock on, and no passcode on the simulator: the lock screen stays.
        // Quoted: a launch argument is read as a property list, and the setting is a JSON string.
        // Not on to All notes: the lock screen covers the tabs (b5c iPhone: "notes.allNotes not hittable").
        let app = launch(["-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":false}""#], toAllNotes: false)
        let unlock = app.buttons["applock.unlock"].firstMatch
        XCTAssertTrue(unlock.waitForExistence(timeout: 10), "lock screen not shown")
        // The checks the audit makes, by hand: the lock window sits above the
        // app, where the audit sometimes can't reach it.
        XCTAssertFalse(unlock.label.isEmpty, "Unlock has no label")
        XCTAssertGreaterThanOrEqual(unlock.frame.height, 44)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label != ''")).count >= 2, "title or message missing")
        XCTAssertFalse(app.images["applock.screen"].exists, "the lock symbol should be hidden")
        var issues: [String] = []
        app.activate()
        audit(app, "lock screen", into: &issues)
        // "Invalid target app": the audit can't reach the lock window.
        issues.removeAll { $0.contains("Invalid target app") }
        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    @MainActor
    func testLargestTextSize() throws {
        // The largest accessibility size: nothing important may be cut off.
        let app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        let notebook = app.buttons["library.notebook"].firstMatch
        XCTAssertTrue(notebook.waitForExistence(timeout: 10))
        // Let the first screen settle before the text is measured.
        Thread.sleep(forTimeInterval: 1)
        var issues: [String] = []
        // The search field's placeholder wraps to two lines and shows whole
        // (checked on screen); the audit still calls it clipped.
        // So does the sample's title in its Recent card, on two lines.
        // The sidebar's Search row in the tablet shell; the iPhone's All notes has no search field of its own.
        let search = app.buttons["sidebar.search"].firstMatch
        Self.allowedTruncation = Set((search.exists ? [search.staticTexts.firstMatch.label] : []) + ["Welcome to Inkstead"])
        audit(app, "library at the largest text size", types: [.dynamicType, .textClipped], into: &issues)
        // On screen, but the tall tile can still read as not hittable.
        notebook.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertTrue(app.otherElements["editor.canvas"].firstMatch.waitForExistence(timeout: 10))
        Self.allowedTruncation = [app.staticTexts["editor.title"].firstMatch.label]
        // The page line stays inside the 60 pt bar, capped at the largest standard size (Large Content Viewer
        // beyond): it was clipped at the bar's bottom on the iPhone.
        let pageNumber = app.staticTexts["editor.pageNumber"].firstMatch
        let bar = app.otherElements["editor.titleBar"].firstMatch
        if pageNumber.exists, bar.exists {
            XCTAssertLessThanOrEqual(pageNumber.frame.maxY, bar.frame.maxY + 0.5, "the page line runs past the title bar")
            XCTAssertGreaterThanOrEqual(pageNumber.frame.minY, bar.frame.minY - 0.5, "the page line runs past the title bar")
        }
        defer { Self.allowedTruncation = [] }
        audit(app, "notebook editor at the largest text size", types: [.dynamicType, .textClipped], into: &issues)
        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    // MARK: Helpers

    @MainActor
    private func launch(_ arguments: [String] = [], toAllNotes: Bool = true) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCUIDevice.shared.orientation = Self.padOrientation
        }
        let app = XCUIApplication()
        app.launchArguments += arguments
        // UI-15: past the first run, in a new library with only the sample:
        // no notes or open tabs an earlier test left behind.
        app.launchArguments += UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        if toAllNotes, !PhoneLibrary.usesTabletShell(app) {
            PhoneTabs.tab(app, "Notes").tap()
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
        return app
    }

    /// Collects every issue instead of stopping at the first, so one run
    /// shows the whole list.
    @MainActor
    private func audit(
        _ app: XCUIApplication, _ screen: String,
        types: XCUIAccessibilityAuditType = AccessibilityUITests.defaultSize,
        detectingTextOutsideElements: Bool = true, describingElementsOffScreen: Bool = true,
        contrastMeasured: Set<String> = [], barsCapText: Bool = false, into issues: inout [String]
    ) {
        var found: [String] = []
        let areas = Self.visibleAreas(app)
        let bars = barsCapText ? app.navigationBars.allElementsBoundByIndex.map(\.frame).filter { $0.height > 0 } : []
        // The keyboard's suggestion bar (iPhone: three 134 x 44 cells, iPad: 166 x 42) is the system's, unlabeled
        // while it has no suggestions (b11, Ask during the recording).
        // With a hardware keyboard the iPad shows only that bar, at the window's foot, and no keyboard (b11c iPad,
        // Arabic: three 166 x 42 cells at y 751 in an 820 pt window): the foot, while a field has the keyboard.
        let keyboard = app.keyboards.firstMatch
        let window = app.windows.firstMatch.frame
        let typing = app.descendants(matching: .any).matching(NSPredicate(format: "hasKeyboardFocus == true")).firstMatch.exists
        let keyboardArea: CGRect? = keyboard.exists ? keyboard.frame.insetBy(dx: 0, dy: -60)
            : typing ? CGRect(x: window.minX, y: window.maxY - 100, width: window.width, height: 100) : nil
        do {
            try app.performAccessibilityAudit(for: types) { issue in
                // Read the element once: a second read can come back empty.
                let element = issue.element.map { (type: $0.elementType, id: $0.identifier, label: $0.label, frame: $0.frame) }
                if Self.ignored(issue.auditType, element.map { (type: $0.type, id: $0.id, label: $0.label) }) { return true }
                // Beside a sheet the dimmed screen under it is out of reach: its text has no element, and dimmed it
                // reads as low contrast (iPad portrait, Make cards from a note: "Contrast failed for
                // SwiftUI.AccessibilityNode" with no element). Only issues without an element.
                if !detectingTextOutsideElements, issue.auditType == .elementDetection || issue.auditType == .contrast,
                   element == nil { return true }
                // A sheet's navigation bar doesn't grow: its title and buttons stop growing and end in "…", and a
                // long press shows a button whole in the Large Content Viewer (design/accessibility.md, HIG: Toolbars).
                if issue.auditType == .dynamicType || issue.auditType == .textClipped, let frame = element?.frame,
                   bars.contains(where: { $0.contains(CGPoint(x: frame.midX, y: frame.midY)) }) {
                    print("[\(screen)] \(issue.auditType) skipped, in a navigation bar: '\(element?.label ?? "")' \(frame)")
                    return true
                }
                if !describingElementsOffScreen, issue.auditType == .sufficientElementDescription, element == nil { return true }
                // Texts the audit calls clipped that are whole on screen at the audit, checked by hand (b11c iPhone,
                // largest text: screenshots at audit time in b11c-fails/iPhone-largest). Each wraps with fixedSize;
                // only these ids, and only when the frame is inside the window.
                if issue.auditType == .textClipped, let element, Self.wholeByHand.contains(element.id),
                   window.contains(element.frame) {
                    print("[\(screen)] text clipped skipped, whole on screen (checked by hand): '\(element.id)' \(element.frame)")
                    return true
                }
                // Text the keyboard covers or touches is measured against the keyboard's translucent backdrop (train 6
                // part 5, iPhone, Save this web page in Arabic: Remember my choice and the privacy line, both legible
                // above the keyboard and passing on the iPad and at the largest size, where the keyboard leaves them).
                if issue.auditType == .contrast, let element, let keyboardArea, keyboardArea.intersects(element.frame) {
                    print("[\(screen)] contrast skipped, under the keyboard: '\(element.label)' \(element.frame)")
                    return true
                }
                if issue.auditType == .sufficientElementDescription, let element, element.id.isEmpty, element.label.isEmpty,
                   let keyboardArea, keyboardArea.intersects(element.frame) {
                    print("[\(screen)] description skipped, the keyboard's bar: \(element.frame)")
                    return true
                }
                // Contrast is measured on what is on screen: text cut off by
                // the edge of a list, or under a bar's scroll edge effect,
                // reads as low contrast. Scrolled into view it passes.
                if issue.auditType == .contrast, let label = element?.label, contrastMeasured.contains(label) {
                    print("[\(screen)] contrast skipped, measured by hand: '\(label)'")
                    return true
                }
                // The note's text is attributed text the Markdown styler sets in a UITextView, at the reader's text
                // size: it grows with Dynamic Type (the audit's screenshot at the largest size, iPad portrait,
                // 2026-12-11: title, headings and tasks about three times their default size). The audit can't
                // follow text restyled that way and calls it unsupported or partly supported from run to run. Only
                // that text view, only Dynamic Type.
                if issue.auditType == .dynamicType, element?.id == "markdown.text" {
                    print("[\(screen)] dynamic type skipped, the Markdown text grows through its styler: 'markdown.text'")
                    return true
                }
                if issue.auditType == .contrast, let frame = element?.frame, Self.partlyHidden(frame, in: areas) {
                    print("[\(screen)] contrast skipped, not fully in view: '\(element?.label ?? "")' \(frame)")
                    return true
                }
                // Without an element, the long description is all there is to go on.
                let what = element.map { "\($0.type.rawValue) '\($0.id)' '\($0.label)' \($0.frame)" } ?? issue.detailedDescription
                found.append("[\(screen)] \(issue.auditType): \(issue.compactDescription) — \(what)")
                return true
            }
        } catch {
            found.append("[\(screen)] audit failed: \(error)")
        }
        issues += found
    }

    /// Texts that wrap whole but that the audit reads as clipped (b11c iPhone, largest text, en and ar).
    private static let wholeByHand: Set<String> = [
        "listen.title", "listen.conversation.title", "listen.conversation.detail", "views.empty", "askRec.footer",
    ]

    /// Everything but the text size checks, which belong to the largest size.
    private static let defaultSize: XCUIAccessibilityAuditType =
        XCUIAccessibilityAuditType.all.subtracting([.dynamicType, .textClipped])

    /// System parts the app doesn't own (the status bar, the keyboard), and
    /// what design/accessibility.md allows: titles in bars that don't grow
    /// end in "…" (VoiceOver reads them whole), and the wordmark in the
    /// navigation bar stops growing at the first accessibility size.
    /// Titles of bars that don't grow, read from the screen before the audit.
    private static var allowedTruncation: Set<String> = []

    /// The part of each list and scroll view that no bar covers.
    @MainActor
    private static func visibleAreas(_ app: XCUIApplication) -> [CGRect] {
        let bars = app.navigationBars.allElementsBoundByIndex.map(\.frame)
        let lists = app.collectionViews.allElementsBoundByIndex + app.scrollViews.allElementsBoundByIndex
        // The sync card pinned at the sidebar's foot: the list scrolls on under it (r7 iPad: 'Trash' below the card).
        let card = app.buttons["sidebar.sync"].firstMatch
        let foot: CGRect? = card.exists && card.frame.height > 0 ? card.frame : nil
        return lists.map(\.frame).map { list -> CGRect in
            var area = list
            if let bar = bars.filter({ $0.intersects(list) }).map(\.maxY).max(), bar > list.minY {
                // The scroll edge effect reaches a little below the bar.
                let top = bar + 16
                area = CGRect(x: list.minX, y: top, width: list.width, height: max(0, list.maxY - top))
            }
            if let foot, foot.intersects(area), foot.minY > area.minY {
                area.size.height = max(0, foot.minY - area.minY)
            }
            return area
        }
    }

    /// Text in a list or scroll view but not wholly in its visible part.
    private static func partlyHidden(_ frame: CGRect, in areas: [CGRect]) -> Bool {
        let center = CGPoint(x: frame.midX, y: frame.midY)
        // The innermost list the text sits in, if any.
        guard let list = areas.filter({ $0.insetBy(dx: 0, dy: -200).contains(center) && $0.minX <= frame.minX && $0.maxX >= frame.maxX })
            .min(by: { $0.width * $0.height < $1.width * $1.height }) else { return false }
        return !list.contains(frame)
    }

    private static func ignored(
        _ type: XCUIAccessibilityAuditType, _ element: (type: XCUIElement.ElementType, id: String, label: String)?
    ) -> Bool {
        guard let element else { return false }
        if type == .textClipped, allowedTruncation.contains(element.label) { return true }
        if type == .dynamicType, element.label == "Inkstead" { return true }
        // The kind on a sample tile's cover grows, but not all the way.
        if type == .dynamicType, element.label == "Sample" { return true }
        // Single-line bar titles that stop growing at the largest standard size (HIG: Toolbars) and show whole in
        // the Large Content Viewer; when a side panel narrows the bar they end in "…" while VoiceOver reads them whole.
        let cappedBarIDs: Set<String> = [
            "editor.pageNumber", "editor.title", "markdown.context", "markdown.titleText", "workspace.tabTitle",
        ]
        if type == .dynamicType, cappedBarIDs.contains(element.id) { return true }
        if type == .textClipped, ["editor.title", "markdown.titleText", "workspace.tabTitle"].contains(element.id) { return true }
        return element.id.hasPrefix("UIStatusBar") || element.type == .key || element.type == .keyboard
    }
}

// MARK: - Phase 5: the M12 sheets and panels

/// The M12 sheets and panels (#866 to #873) through the same audit: English at the largest text size, Arabic at the
/// default size, and Arabic at the largest size. At the largest size every text grows and none is clipped; every
/// control has a VoiceOver label and can be reached. Making views, cards or answers needs a model, which the simulator
/// doesn't have: each panel is audited as it opens.
extension AccessibilityUITests {
    private static let largestArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    @MainActor
    func testM12SheetsAtTheLargestTextSize() throws {
        try walkM12(language: "en", largest: true)
    }

    @MainActor
    func testM12SheetsInArabic() throws {
        try walkM12(language: "ar", largest: false)
    }

    @MainActor
    func testM12SheetsInArabicAtTheLargestTextSize() throws {
        try walkM12(language: "ar", largest: true)
    }

    @MainActor
    private func walkM12(language: String, largest: Bool) throws {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = Self.padOrientation }
        let app = XCUIApplication()
        app.launchArguments += ["-demo.seed", "-audio.noticeShown", "YES"] + (largest ? Self.largestArguments : [])
        app.launchArguments += UITestLaunch.fresh(language: language)
        addUIInterruptionMonitor(withDescription: "Microphone") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(m12Settings(app).waitForExistence(timeout: 5), "app did not start (no Settings)")
        let types: XCUIAccessibilityAuditType = largest ? Self.defaultSize.union([.dynamicType, .textClipped]) : Self.defaultSize
        let size = (largest ? "largest text, " : "") + language
        var issues: [String] = []
        func check(_ screen: String, settling sheet: XCUIElement? = nil) {
            Thread.sleep(forTimeInterval: 0.5)
            // Until the sheet has stopped: mid-slide its text reads as clipped (b11 iPhone: Listen and Views at the
            // largest text, though each text wraps whole), as Sources' row read as low contrast (M12f).
            if let sheet {
                // Still for three reads in a row: one equal read can come before the slide has started.
                var last = sheet.frame
                var still = 0
                for _ in 0..<20 where still < 3 {
                    Thread.sleep(forTimeInterval: 0.2)
                    let frame = sheet.frame
                    still = frame == last ? still + 1 : 0
                    last = frame
                }
            }
            // On an iPad in portrait a form sheet leaves the dimmed library or note beside it, out of reach while the
            // sheet is up, and the audit reads its text as text without an element, as in Settings above.
            let besideSheet = PhoneLibrary.usesTabletShell(app) && Self.padOrientation.isPortrait
            audit(app, "\(screen) (\(size))", types: types, detectingTextOutsideElements: !besideSheet, barsCapText: true,
                  into: &issues)
        }
        m12TurnOnAI(app)

        // Save this web page (DOC-16).
        m12AllNotes(app)
        LibraryTestSteps.newItem(app, "new.webPage").tap()
        if app.buttons["web.save"].firstMatch.waitForExistence(timeout: 5) {
            check("Save this web page")
            m12Close(app, ["Cancel", "إلغاء", "Annuleren"])
        }

        // A notebook: Listen and Cards from this note in the side panel, Views and Sources, Ask during a recording.
        // Straight from All notes: back from Study the iPad still found no notebook (M12d, M12e), so Study comes last.
        PhoneLibrary.openNotebook(app)
        let more = app.descendants(matching: .any).matching(identifier: "editor.more").firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "no More in the notebook")
        more.tap()
        if app.buttons["editor.listen"].firstMatch.waitForExistence(timeout: 5) {
            app.buttons["editor.listen"].firstMatch.tap()
            let panel = app.descendants(matching: .any)["listen.panel"].firstMatch
            if panel.waitForExistence(timeout: 5) {
                check("Listen", settling: panel)
                app.buttons["listen.close"].firstMatch.tap()
            }
        } else {
            app.swipeDown(velocity: .fast)
        }
        more.tap()
        if app.buttons["editor.cardsFromNote"].firstMatch.waitForExistence(timeout: 5) {
            app.buttons["editor.cardsFromNote"].firstMatch.tap()
            if app.descendants(matching: .any)["cards.fromNote"].firstMatch.waitForExistence(timeout: 10) {
                check("Cards from this note")
                app.buttons["cards.close"].firstMatch.tap()
            }
        } else {
            app.swipeDown(velocity: .fast)
        }
        let views = app.buttons["editor.views"].firstMatch
        if views.waitForExistence(timeout: 5) {
            views.tap()
            let panel = app.descendants(matching: .any)["views.panel"].firstMatch
            if panel.waitForExistence(timeout: 5) {
                check("Views", settling: panel)
                let sources = app.buttons["views.sourcesButton"].firstMatch
                if sources.exists {
                    sources.tap()
                    let sheet = app.descendants(matching: .any)["views.sources"].firstMatch
                    if sheet.waitForExistence(timeout: 5) {
                        // Sources opens at half height, Add at its foot under the sheet's bottom edge, which reads
                        // as low contrast (M12e iPhone: 'إضافة' at y 739). Raised to full height, Add is in the open.
                        sheet.swipeUp(velocity: .slow)
                        // Until the sheet has stopped: the audit read the row mid-slide (M12f iPhone, Arabic: 'إضافة'
                        // low contrast; the screenshot a moment later is clean).
                        var last = sheet.frame
                        for _ in 0..<10 {
                            Thread.sleep(forTimeInterval: 0.2)
                            if sheet.frame == last { break }
                            last = sheet.frame
                        }
                        check("Sources")
                        app.buttons["views.sources.done"].firstMatch.tap()
                    }
                }
                app.buttons["views.close"].firstMatch.tap()
            }
        }
        // Ask during a recording (AUD-25).
        let record = app.buttons["editor.record"].firstMatch
        if !record.waitForExistence(timeout: 3) { more.tap() }
        if record.waitForExistence(timeout: 5) {
            record.tap()
            let capsule = app.buttons["audio.capsule"].firstMatch
            if !capsule.waitForExistence(timeout: 3) { app.swipeUp(velocity: .slow) }
            if capsule.waitForExistence(timeout: 10) {
                capsule.tap()
                let ask = app.buttons["audio.ask"].firstMatch
                if ask.waitForExistence(timeout: 5) {
                    ask.tap()
                    if app.descendants(matching: .any)["askRec.panel"].firstMatch.waitForExistence(timeout: 5) {
                        check("Ask during the recording")
                        app.buttons["askRec.close"].firstMatch.tap()
                    }
                    capsule.tap()
                }
                let stop = app.buttons["audio.stop"].firstMatch
                if stop.waitForExistence(timeout: 5) { stop.tap() }
            }
        }
        app.buttons["editor.back"].firstMatch.tap()

        // A Markdown note's views (AUD-23).
        m12AllNotes(app)
        let note = app.buttons["library.note"].firstMatch
        if note.waitForExistence(timeout: 10) {
            note.tap()
            let mdViews = app.buttons["markdown.views"].firstMatch
            if mdViews.waitForExistence(timeout: 10) {
                mdViews.tap()
                let panel = app.descendants(matching: .any)["views.panel"].firstMatch
                if panel.waitForExistence(timeout: 5) {
                    check("Markdown views", settling: panel)
                    app.buttons["views.close"].firstMatch.tap()
                }
            }
        }
        // Make cards from a note (LRN-16), from Study, once the note is closed (its editor covers the tabs).
        let mdBack = app.buttons["markdown.back"].firstMatch
        if mdBack.exists && mdBack.isHittable { mdBack.tap() }
        m12OpenStudy(app)
        let make = app.buttons["study.makeCards"].firstMatch
        if make.waitForExistence(timeout: 10) {
            make.tap()
            let fromNote = app.buttons["study.cardsFromNote"].firstMatch
            if fromNote.waitForExistence(timeout: 5) {
                fromNote.tap()
                let sheet = app.descendants(matching: .any)["cards.fromNote"].firstMatch
                if sheet.waitForExistence(timeout: 5) {
                    check("Make cards from a note", settling: sheet)
                    app.buttons["cards.close"].firstMatch.tap()
                }
            }
        }

        XCTAssertTrue(issues.isEmpty, "accessibility audit:\n" + issues.joined(separator: "\n"))
    }

    @MainActor
    private func m12AllNotes(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showAllNotes(app)
        } else {
            PhoneLibrary.showNotes(app)
            app.buttons["notes.allNotes"].firstMatch.tap()
        }
    }

    @MainActor
    private func m12OpenStudy(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            SidebarList.row(app, "sidebar.study").tap()
        } else {
            PhoneTabs.tab(app, 2).tap()
        }
    }

    /// A sheet's Cancel by its label in the three languages (the system's own bar item has no identifier).
    @MainActor
    private func m12Close(_ app: XCUIApplication, _ labels: [String]) {
        for label in labels where app.buttons[label].firstMatch.exists {
            app.buttons[label].firstMatch.tap()
            return
        }
        app.swipeDown(velocity: .fast)
    }

    /// Settings. On an iPad it sits on the sidebar's sync card, which at the accessibility sizes is the list's last
    /// section: in the tree only once the list is scrolled to it (M12d iPad: "app did not start" at the largest size).
    @MainActor
    private func m12Settings(_ app: XCUIApplication) -> XCUIElement {
        let settings = app.buttons["settings.open"].firstMatch
        if !(settings.waitForExistence(timeout: 15) && settings.isHittable) { LibraryTestSteps.showSidebar(app) }
        if !(settings.exists && settings.isHittable), PhoneLibrary.usesTabletShell(app) {
            _ = SidebarList.row(app, "settings.open")
        }
        return settings
    }

    /// Settings › Speech and AI › AI › AI features on, then Done; by identifiers, so in every language.
    @MainActor
    private func m12TurnOnAI(_ app: XCUIApplication) {
        let settings = m12Settings(app)
        let group = app.buttons["settings.group.audio"].firstMatch
        let groups = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group."))
        // A tap while the sidebar still glides after its scroll only stops the glide (M12e iPad, largest size:
        // Settings in view, nothing opened): once more when no group shows.
        // Only while the sheet is not up: a second tap at Settings' place lands on the open sheet, on the group row
        // under it (M12g iPad, largest text: the sheet showed PDF and ePub, so no Audio and AI).
        let done = app.buttons["settings.done"].firstMatch
        for _ in 0..<3 where !groups.firstMatch.exists && !done.exists {
            settings.tap()
            _ = groups.firstMatch.waitForExistence(timeout: 5)
        }
        // The sheet's own bar (the library's bars under the sheet are in the tree too): its first button is Back.
        func backToGroups() {
            let back = app.navigationBars.containing(.button, identifier: "settings.done").firstMatch.buttons.element(boundBy: 0)
            if back.exists, back.isHittable, back.identifier != "settings.done" { back.tap() }
            _ = groups.firstMatch.waitForExistence(timeout: 5)
        }
        // A group page open instead of the list (the sheet turned to one column at this size): back to the list.
        if !groups.firstMatch.waitForExistence(timeout: 5), done.exists { backToGroups() }
        for _ in 0..<12 where !(group.exists && group.isHittable) {
            // A group page opened by the last drag (it began on a row): back to the list.
            if !groups.firstMatch.exists, done.exists { backToGroups() }
            // A press, then a slow drag, on the list that holds the groups, not a swipe on a row: on the iPad at the
            // largest text a slow swipe on the last row on screen (PDF and ePub) opened that group, and the list was
            // gone (M12h iPad: "settings.group.audio" never reached). A row on screen still marks where the list is
            // (M12d iPhone: the list's first match had scrolled off).
            let list = app.collectionViews.containing(NSPredicate(format: "identifier BEGINSWITH %@", "settings.group.")).firstMatch
            if list.exists, list.frame.height > 0 {
                let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
                from.press(forDuration: 0.1, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)))
            } else if let anchor = groups.allElementsBoundByIndex.last(where: { $0.isHittable }) {
                anchor.swipeUp(velocity: .slow)
            } else {
                app.swipeUp(velocity: .slow)
            }
            _ = group.waitForExistence(timeout: 1)
        }
        if !groups.firstMatch.exists, done.exists { backToGroups() }
        group.tap()
        let ai = app.buttons["settings.ai"].firstMatch
        // Scroll the Audio and AI detail list itself (not by swiping on settings.speech, which is a NavigationLink
        // button that opens SpeechSettingsView on a slow drag).
        let audioList = app.collectionViews.containing(NSPredicate(
            format: "identifier BEGINSWITH 'audio.settings.' OR identifier == 'settings.speech' OR identifier == 'settings.ai'"
        )).firstMatch
        _ = audioList.waitForExistence(timeout: 5)
        for _ in 0..<8 where !(ai.exists && ai.isHittable) {
            if audioList.exists, audioList.frame.height > 0 {
                let from = audioList.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
                from.press(forDuration: 0.1, thenDragTo: audioList.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)))
            } else {
                app.swipeUp(velocity: .slow)
            }
            _ = ai.waitForExistence(timeout: 1)
        }
        ai.tap()
        let toggle = app.descendants(matching: .any)["ai.settings.enabled"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "no AI features switch")
        let isOn = { (toggle.value as? String) == "1" || (toggle.value as? NSNumber) == 1 }
        if !isOn() {
            let inner = toggle.switches.firstMatch
            if inner.exists && inner.isHittable { inner.tap() } else { toggle.tap() }
            let end = Date().addingTimeInterval(2)
            while !isOn(), Date() < end { RunLoop.current.run(until: Date().addingTimeInterval(0.2)) }
            // The switch end of the row: trailing, so on the left in Arabic.
            if !isOn() {
                let rtl = app.launchArguments.contains("ar")
                toggle.coordinate(withNormalizedOffset: CGVector(dx: rtl ? 0.07 : 0.93, dy: 0.5)).tap()
            }
        }
        app.buttons["settings.done"].firstMatch.tap()
    }
}
