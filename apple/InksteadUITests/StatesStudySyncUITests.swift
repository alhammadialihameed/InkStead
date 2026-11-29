// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest

/// The empty, error and offline states of flows 6 to 8 on Apple (docs/release/states.md): study, sync and settings.
/// Each test opens the state and checks its words or its id. States a simulator can't reach (an expired pairing
/// code, a cancelled provider sign-in, a failed backup) are forced with `-test.state <name>`, which only debug builds
/// read (SSSTestState in the app); the app then takes its own path for that state.
///
/// English, every device: the tablet layout through the sidebar, the iPhone through its tabs.
final class StatesStudySyncUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    override func tearDown() {
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
        super.tearDown()
    }

    // MARK: Flow 6, Study

    /// All done for today, and when the next card comes back.
    @MainActor
    func testAllDoneForTodaySaysSo() throws {
        let app = launch(["-demo.seed", "-test.state", "studyAllDone"])
        openStudy(app)
        assertShows(app, "All done for today.")
    }

    /// `stats-empty`: statistics of decks without reviews show dashes, faded charts and Add cards.
    @MainActor
    func testStatisticsBeforeTheFirstReviewOfferAddCards() throws {
        let app = launch(["-demo.seed"])
        openStudy(app)
        tap(app.buttons["study.tab.statistics"], "no Statistics tab")
        XCTAssertTrue(element(app, "stats.empty").waitForExistence(timeout: 10), "no line saying there are no reviews yet")
        assertShows(app, "No reviews yet")
        tap(app.buttons["stats.addCards"], "no Add cards")
        XCTAssertTrue(app.buttons["Cancel"].firstMatch.waitForExistence(timeout: 5)
                      || app.buttons["Close"].firstMatch.waitForExistence(timeout: 2), "Add cards did not open the card form")
    }

    /// `quiz-setup-few`: a deck with fewer than 4 cards says why two kinds are off.
    @MainActor
    func testAQuizFromAFewCardsSaysWhyTwoKindsAreOff() throws {
        let app = launch()
        LibraryTestSteps.showAllNotes(app)
        LibraryTestSteps.newItem(app, "new.note").tap()
        let text = app.textViews["markdown.text"].firstMatch
        XCTAssertTrue(text.waitForExistence(timeout: 10), "the editor did not open")
        text.tap()
        text.typeText("Two cards #flashcards\n\nCapital of France::Paris\nCapital of Spain::Madrid\n")
        tap(app.buttons["markdown.back"], "no Back in the note")
        openStudy(app)
        tap(app.buttons["study.menu"], "no More in Study")
        tap(app.buttons["study.quiz"], "no Quiz in More")
        let warning = element(app, "quiz.fewCards")
        XCTAssertTrue(warning.waitForExistence(timeout: 10), "no line saying the deck has too few cards")
        XCTAssertFalse(app.switches["Multiple choice"].firstMatch.isEnabled, "Multiple choice is on for 2 cards")
    }

    // MARK: Flow 7, Sync

    /// `own-server-error`: a server that can't be reached says so in the form, and the button says Try again.
    @MainActor
    func testAServerThatCantBeReachedSaysSo() throws {
        let app = launch()
        openSetting(app, "Sync and devices", group: "settings.group.sync")
        tap(scrolledTo(app.buttons["sync.choose.server"], in: app), "no Your own server")
        let server = app.textFields["sync.server"].firstMatch
        XCTAssertTrue(server.waitForExistence(timeout: 5), "no server address field")
        server.tap()
        server.typeText("https://127.0.0.1:9")
        let name = app.textFields["sync.deviceName"].firstMatch
        if name.exists, (name.value as? String ?? "").isEmpty {
            name.tap()
            name.typeText("Test iPad")
        }
        tap(app.buttons["sync.connect"], "no Turn on sync")
        XCTAssertTrue(element(app, "sync.inlineError").waitForExistence(timeout: 40), "no line saying the server can't be reached")
        assertShows(app, "Your server can't be reached.")
    }

    /// `webdav-error`: a WebDAV server that doesn't answer says why, in the form.
    @MainActor
    func testAWebDAVServerThatDoesNotAnswerSaysWhy() throws {
        let app = launch()
        openSetting(app, "Sync and devices", group: "settings.group.sync")
        tap(scrolledTo(app.buttons["sync.choose.server"], in: app), "no Your own server")
        tap(scrolledTo(app.buttons["sync.server.webdav"], in: app), "no WebDAV or Nextcloud")
        let server = app.textFields["webdav.server"].firstMatch
        XCTAssertTrue(server.waitForExistence(timeout: 5), "no WebDAV address field")
        server.tap()
        server.typeText("https://127.0.0.1:9")
        tap(app.buttons["webdav.nextcloud"], "no Sign in with Nextcloud")
        XCTAssertTrue(element(app, "webdav.error").waitForExistence(timeout: 40), "no line saying why the server refused")
    }

    /// `own-cloud-error`: a provider's sign-in that came back without access says nothing changed, and Try again.
    @MainActor
    func testACancelledCloudSignInSaysNothingChanged() throws {
        let app = launch(["-test.state", "cloudSignInCancelled"])
        openSetting(app, "Sync and devices", group: "settings.group.sync")
        tap(scrolledTo(app.descendants(matching: .any)["sync.choose.cloud"], in: app), "no Your own cloud")
        tap(scrolledTo(app.buttons["sync.choose.googleDrive"], in: app), "no Google Drive")
        let name = app.textFields["sync.cloud.deviceName"].firstMatch
        if name.waitForExistence(timeout: 3), (name.value as? String ?? "").isEmpty {
            name.tap()
            name.typeText("Test iPad")
        }
        let signIn = app.buttons["sync.cloud.signIn"].firstMatch
        tap(scrolledTo(signIn, in: app), "no Sign in")
        XCTAssertTrue(element(app, "sync.cloud.cancelled").waitForExistence(timeout: 10), "no line saying nothing changed")
        assertShows(app, "Sign-in didn't finish. Nothing changed.")
        XCTAssertTrue(signIn.label.contains("Try again"), signIn.label)
    }

    /// `add-device-expired`: a code nobody scanned in time says so, and a new code is one tap away.
    @MainActor
    func testAnExpiredPairingCodeOffersANewOne() throws {
        addUIInterruptionMonitor(withDescription: "Local network") { alert in
            let buttons = alert.buttons
            guard buttons.count > 0 else { return false }
            buttons.element(boundBy: buttons.count - 1).tap()
            return true
        }
        let app = launch(["-test.state", "pairingExpired"])
        openSetting(app, "Sync and devices", group: "settings.group.sync")
        tap(scrolledTo(app.buttons["sync.choose.lan"], in: app), "no Same Wi-Fi only: is sync off?")
        tap(app.buttons["sync.lan.start"], "the Same Wi-Fi page did not open")
        let add = app.descendants(matching: .any)["sync.addDevice"].firstMatch
        tap(scrolledTo(add, in: app), "no Add a device once sync is on")
        XCTAssertTrue(element(app, "sync.codeExpired").waitForExistence(timeout: 15), "no line saying the code ran out")
        XCTAssertTrue(app.buttons["sync.newCode"].firstMatch.exists, "no Show a new code")
        tap(app.buttons["sync.addDevice.close"], "no Close")

        // Off again, so the next test starts with sync off.
        let turnOff = app.descendants(matching: .any)["sync.turnOff"].firstMatch
        tap(scrolledTo(turnOff, in: app), "no Turn off sync")
        let confirm = app.buttons["Turn off sync"].firstMatch
        if confirm.waitForExistence(timeout: 5) { confirm.tap() }
    }

    // MARK: Flow 8, Settings

    /// Backup before it is set up: none yet, and why sync is not a backup.
    @MainActor
    func testBackupBeforeItIsSetUpSaysSo() throws {
        let app = launch()
        openSetting(app, "Backup", group: "settings.group.backup")
        XCTAssertTrue(element(app, "backup.none").waitForExistence(timeout: 5), "no line saying there is no backup yet")
    }

    /// `set-backup-error`: the last backup failed, why, that the notes are fine, and Try again.
    @MainActor
    func testAFailedBackupSaysWhyAndOffersTryAgain() throws {
        let app = launch(["-test.state", "backupFailed"])
        openSetting(app, "Backup", group: "settings.group.backup")
        XCTAssertTrue(element(app, "backup.failed").waitForExistence(timeout: 5), "no banner about the failed backup")
        assertShows(app, "The last backup didn't work")
        assertShows(app, "Your notes on this device are fine.")
        XCTAssertTrue(element(app, "backup.tryAgain").exists, "no Try again")
    }

    /// `library-location`: a folder Inkstead may not open says how to choose it again.
    @MainActor
    func testALibraryFolderThatCantBeOpenedSaysHowToChooseItAgain() throws {
        let app = launch(["-test.state", "folderDenied"])
        openSetting(app, "Library location", group: nil)
        XCTAssertTrue(element(app, "location.denied").waitForExistence(timeout: 5), "no card about the folder")
        XCTAssertTrue(element(app, "location.pickAgain").exists, "no Choose the folder again")
    }

    /// `crash-reports-empty`: no saved crash reports.
    @MainActor
    func testCrashReportsWithoutReportsSaySo() throws {
        let app = launch()
        openSetting(app, "Crash reports", group: nil)
        assertShows(app, "No crash reports on this")
    }

    /// `app-locked-failed`: a try that did not unlock says what to do.
    @MainActor
    func testAnAppLockThatDidNotUnlockSaysWhatToDo() throws {
        let app = XCUIApplication()
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launchArguments += ["-test.state", "appLockFails"] + UITestLaunch.fresh()
        app.launchArguments += ["-privacy.appLock", #""{\"after\":0,\"on\":true,\"quickCapture\":false}""#]
        UITestLaunch.silenceLogs(app)
        app.launch()
        XCTAssertTrue(app.buttons["applock.unlock"].firstMatch.waitForExistence(timeout: 15), "the lock screen did not show")
        XCTAssertTrue(element(app, "applock.failed").waitForExistence(timeout: 10), "no line saying it did not unlock")
        assertShows(app, "Didn't unlock. Try again, or use your passcode.")
    }

    /// Check your pen without a pen: what a finger can show.
    @MainActor
    func testCheckYourPenWithoutAPenSaysWhatAFingerShows() throws {
        let app = launch()
        openSetting(app, "Check your pen", group: nil)
        XCTAssertTrue(element(app, "penTest.pad").waitForExistence(timeout: 5), "no pad to write on")
        let words = UIDevice.current.userInterfaceIdiom == .pad ? "Pressure and tilt need Apple Pencil." : "No pen on iPhone"
        assertShows(app, words)
    }

    /// The study reminder with notifications off says how to turn them on.
    @MainActor
    func testTheStudyReminderWithNotificationsOffSaysHowToTurnThemOn() throws {
        let app = launch(["-test.state", "notificationsOff"])
        openSetting(app, "Daily reminder", group: "settings.group.study")
        let toggle = element(app, "settings.studyReminder")
        XCTAssertTrue(toggle.waitForExistence(timeout: 5), "no Daily reminder")
        let inner = toggle.switches.firstMatch
        if inner.exists && inner.isHittable { inner.tap() } else { toggle.tap() }
        XCTAssertTrue(element(app, "settings.studyReminder.denied").waitForExistence(timeout: 5),
                      "no line saying notifications are off")
    }

    // MARK: Steps

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        if UIDevice.current.userInterfaceIdiom == .pad { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication()
        app.launchArguments += extra + UITestLaunch.fresh()
        UITestLaunch.silenceLogs(app)
        app.launch()
        let settings = app.buttons["settings.open"].firstMatch
        if !settings.waitForExistence(timeout: 15) { LibraryTestSteps.showSidebar(app) }
        XCTAssertTrue(settings.waitForExistence(timeout: 5), "the library did not show")
        return app
    }

    @MainActor
    private func openStudy(_ app: XCUIApplication) {
        if PhoneLibrary.usesTabletShell(app) {
            LibraryTestSteps.showSidebar(app)
            tap(SidebarList.row(app, "sidebar.study"), "no Study in the sidebar")
        } else {
            PhoneTabs.tab(app, "Study").tap()
        }
    }

    /// Settings, then the setting `title` through Settings search; its group's row when search has no hit.
    @MainActor
    private func openSetting(_ app: XCUIApplication, _ title: String, group: String?) {
        tap(app.buttons["settings.open"], "no Settings")
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5), "no settings search field")
        field.tap()
        field.typeText(title)
        let hit = app.descendants(matching: .any).matching(identifier: "settings.search.hit")
            .matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch
        if hit.waitForExistence(timeout: 5) {
            hit.tap()
            return
        }
        guard let group else { return XCTFail("‘\(title)’ is not in Settings search") }
        app.buttons["Cancel"].firstMatch.tap()
        tap(scrolledTo(app.buttons[group], in: app), "no \(group)")
    }

    /// Scrolls the list until `element` can be tapped, and returns it.
    @MainActor
    private func scrolledTo(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            app.swipeUp(velocity: .slow)
            _ = element.waitForExistence(timeout: 1)
        }
        return element
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @MainActor
    private func tap(_ element: XCUIElement, _ message: String, file: StaticString = #filePath, line: UInt = #line) {
        let target = element.firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 10), message, file: file, line: line)
        target.tap()
    }

    /// Some element on screen reads `words` (a state's title or line, in any element type).
    @MainActor
    private func assertShows(_ app: XCUIApplication, _ words: String, timeout: TimeInterval = 10,
                             file: StaticString = #filePath, line: UInt = #line) {
        let element = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "‘\(words)’ is not shown", file: file, line: line)
    }
}
