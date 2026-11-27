// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The settings flow 8 adds on the iPad: the startup choice, the settings
/// that follow you, restoring a group's defaults, lock after, the theme
/// choice and the pen test page's readings.
@MainActor
final class SettingsFlow8Tests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "flow8.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Open at startup

    func testStartupChoiceDecidesWhatTheFirstLoadOpens() {
        XCTAssertEqual(StartupRules.action(.lastNotebook, hasFrontTab: true, isMainWindow: true, firstLoad: true), .openFrontTab)
        XCTAssertEqual(StartupRules.action(.lastNotebook, hasFrontTab: false, isMainWindow: true, firstLoad: true), .stayInLibrary)
        XCTAssertEqual(StartupRules.action(.library, hasFrontTab: true, isMainWindow: true, firstLoad: true), .stayInLibrary)
        XCTAssertEqual(StartupRules.action(.newNote, hasFrontTab: true, isMainWindow: true, firstLoad: true), .newNote)
    }

    func testStartupChoiceAppliesOnlyOnceAndOnlyInTheMainWindow() {
        // A second load (another library) and other windows keep their tabs.
        XCTAssertEqual(StartupRules.action(.newNote, hasFrontTab: true, isMainWindow: true, firstLoad: false), .openFrontTab)
        XCTAssertEqual(StartupRules.action(.library, hasFrontTab: true, isMainWindow: false, firstLoad: true), .openFrontTab)
        XCTAssertEqual(StartupRules.action(.newNote, hasFrontTab: false, isMainWindow: false, firstLoad: true), .stayInLibrary)
    }

    func testStartupAndFlagsAreKeptAndReadBack() {
        let defaults = freshDefaults()
        let settings = AppSettings(defaults: defaults)
        XCTAssertEqual(settings.startup, .lastNotebook)
        XCTAssertTrue(settings.resume)
        XCTAssertTrue(settings.twoFingerTap)
        XCTAssertTrue(settings.threeFingerTap)
        XCTAssertFalse(settings.reduceMotion)
        XCTAssertTrue(settings.showStreak)

        settings.setStartup(.newNote)
        settings.setFlag(SyncedSetting.resume, false)
        settings.setFlag(SyncedSetting.twoFingerTap, false)
        settings.setFlag(SyncedSetting.reduceMotion, true)

        let again = AppSettings(defaults: defaults)
        XCTAssertEqual(again.startup, .newNote)
        XCTAssertFalse(again.resume)
        XCTAssertFalse(again.twoFingerTap)
        XCTAssertTrue(again.threeFingerTap)
        XCTAssertTrue(again.reduceMotion)
        XCTAssertEqual(defaults.string(forKey: "ui.startup"), "newNote")
    }

    func testThemeKeepsPaperAndReadsOldValues() {
        let defaults = freshDefaults()
        defaults.set("dark", forKey: "ui.theme")
        XCTAssertEqual(AppSettings(defaults: defaults).theme, .dark)
        let settings = AppSettings(defaults: defaults)
        settings.setTheme(.paper)
        XCTAssertEqual(AppSettings(defaults: defaults).theme, .paper)
        XCTAssertEqual(AppTheme.paper.colorScheme, .light)
        XCTAssertEqual(AppTheme.allCases, [.light, .paper, .dark, .system])
    }

    func testThemeTokensForPaperContrastAndEink() {
        XCTAssertEqual(Tokens.Theme.resolve(scheme: .light, paper: true, contrast: false, eink: false), .paper)
        XCTAssertEqual(Tokens.Theme.resolve(scheme: .dark, paper: true, contrast: false, eink: false), .dark)
        XCTAssertEqual(Tokens.Theme.resolve(scheme: .light, paper: false, contrast: true, eink: false), .hcLight)
        XCTAssertEqual(Tokens.Theme.resolve(scheme: .dark, paper: false, contrast: true, eink: false), .hcDark)
        XCTAssertEqual(Tokens.Theme.resolve(scheme: .light, paper: true, contrast: true, eink: false), .hcLight)
        XCTAssertEqual(Tokens.Theme.resolve(scheme: .dark, paper: true, contrast: true, eink: true), .eink)
        XCTAssertEqual(Tokens.Theme.resolve(scheme: .light, paper: false, contrast: false, eink: false), .light)
    }

    // MARK: Restore defaults

    func testRestoreAccessibilityPutsBackOnlyItsOwnSettings() {
        let settings = AppSettings.shared
        let display = DisplaySettings.shared
        let theme = settings.theme
        let streak = settings.showStreak
        defer {
            display.setIncreaseContrast(false)
            settings.setFlag(SyncedSetting.reduceMotion, false)
        }
        display.setIncreaseContrast(true)
        settings.setFlag(SyncedSetting.reduceMotion, true)
        SettingsRestore.restore(.accessibility)
        XCTAssertFalse(display.increaseContrast)
        XCTAssertFalse(settings.reduceMotion)
        // Other groups are left alone.
        XCTAssertEqual(settings.theme, theme)
        XCTAssertEqual(settings.showStreak, streak)
    }

    func testRestoreGeneralAndGestures() {
        let settings = AppSettings.shared
        let language = settings.language
        settings.setStartup(.library)
        settings.setFlag(SyncedSetting.resume, false)
        settings.setFlag(SyncedSetting.twoFingerTap, false)
        settings.setFlag(SyncedSetting.threeFingerTap, false)
        SettingsRestore.restore(.general)
        XCTAssertEqual(settings.startup, .lastNotebook)
        XCTAssertTrue(settings.resume)
        XCTAssertFalse(settings.twoFingerTap, "General does not touch the gestures")
        XCTAssertEqual(settings.language, language, "the language stays")
        SettingsRestore.restore(.gestures)
        XCTAssertTrue(settings.twoFingerTap)
        XCTAssertTrue(settings.threeFingerTap)
    }

    func testRestorePenPutsBackFingerPalmAndPencilGestures() {
        let canvas = CanvasSettings.shared
        PenInputSettings.fingerDrawing = "never"
        PenInputSettings.palmSize = .small
        canvas.doubleTapAction = "undo"
        SettingsRestore.restore(.pen)
        XCTAssertEqual(PenInputSettings.fingerDrawing, "automatic")
        XCTAssertEqual(PenInputSettings.palmSize, .medium)
        XCTAssertEqual(canvas.doubleTapAction, "system")
    }

    func testEveryGroupWithARestoreLinkHasSettings() {
        XCTAssertFalse(SettingsRestore.groups.contains(.about))
        XCTAssertTrue(SettingsRestore.groups.contains(.sync), "Sync and Backup restore their own options (app-only round)")
        XCTAssertTrue(SettingsRestore.groups.isSuperset(of: [.general, .appearance, .pen, .privacy, .accessibility]))
    }

    // MARK: Lock after

    /// Turning the lock off, a longer Lock after and quick capture while locked ask for the device lock first.
    func testWeakeningTheLockAsksFirst() {
        let on = AppLockValue(on: true, afterMinutes: 1, quickCapture: false)
        XCTAssertTrue(AppLockRules.weakens(from: on, to: AppLockValue(on: false, afterMinutes: 1, quickCapture: false)))
        XCTAssertTrue(AppLockRules.weakens(from: on, to: AppLockValue(on: true, afterMinutes: 5, quickCapture: false)))
        XCTAssertTrue(AppLockRules.weakens(from: on, to: AppLockValue(on: true, afterMinutes: 1, quickCapture: true)))
        XCTAssertFalse(AppLockRules.weakens(from: on, to: AppLockValue(on: true, afterMinutes: 0, quickCapture: false)))
        XCTAssertFalse(AppLockRules.weakens(from: AppLockValue(on: false, afterMinutes: 0), to: AppLockValue(on: false, afterMinutes: 15)))
    }

    func testLockAfterIsKeptAndLocksAfterThatTime() async {
        let defaults = freshDefaults()
        let lock = AppLockController(defaults: defaults)
        await lock.setAfter(.fiveMinutes)
        XCTAssertEqual(AppLockController(defaults: defaults).value.afterMinutes, 5)

        let on = AppLockValue(on: true, afterMinutes: 5, quickCapture: true)
        let left = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertFalse(AppLockRules.locksOnReturn(on, leftAt: left, now: left.addingTimeInterval(4 * 60)))
        XCTAssertTrue(AppLockRules.locksOnReturn(on, leftAt: left, now: left.addingTimeInterval(5 * 60)))
        XCTAssertFalse(AppLockRules.locksOnReturn(AppLockValue(on: false, afterMinutes: 5), leftAt: left, now: left.addingTimeInterval(3600)))
    }

    func testLockAfterRowsAreTheFourChoicesOfTheDesign() {
        XCTAssertEqual(AppLockAfter.allCases.map(\.rawValue), [0, 1, 5, 15])
        XCTAssertEqual(AppLockSettingsText.after(.oneMinute), "After 1 minute")
        XCTAssertEqual(AppLockSettingsText.after(.fifteenMinutes), "After 15 minutes")
    }

    // MARK: Settings search

    func testSearchFindsTheNewRowsWithTheirGroup() {
        let lock = SettingsSearch.hits("lock after")
        XCTAssertEqual(lock.first?.entry.title, "Lock after")
        XCTAssertEqual(lock.first?.entry.place, "Privacy")
        XCTAssertEqual(lock.first?.entry.target, .row("applock.after"))

        let startup = SettingsSearch.hits("startup")
        XCTAssertEqual(startup.first?.entry.title, "Open at startup")
        XCTAssertNotNil(startup.first?.mark, "the matched part is marked")

        XCTAssertTrue(SettingsSearch.hits("contrast").contains { $0.entry.title == "Increase contrast" && $0.entry.group == .accessibility })
        XCTAssertTrue(SettingsSearch.hits("palm").contains { $0.entry.target == .row("settings.palm") })
        XCTAssertTrue(SettingsSearch.hits("tilt").contains { $0.entry.title == "Test page and pressure" })
        XCTAssertTrue(SettingsSearch.hits("licenses").contains { $0.entry.group == .about })
    }

    func testRowTargetsAreUnique() {
        let rows = SettingsSearch.index.compactMap { entry -> String? in
            if case .row(let id) = entry.target { return id }
            return nil
        }
        XCTAssertEqual(rows.count, Set(rows).count, "two results lead to the same row")
    }

    // MARK: Pen

    func testPenMeterReadsPressureAndTilt() {
        let pencil = PenMeter.reading(force: 2, maximumForce: 4, altitude: .pi / 2, isPencil: true, speed: 100)
        XCTAssertEqual(pencil.pressure ?? -1, 0.5, accuracy: 0.001)
        XCTAssertEqual(pencil.tilt ?? -1, 0, accuracy: 0.001, "upright is 0°")
        XCTAssertTrue(pencil.pencil)
        let flat = PenMeter.reading(force: 9, maximumForce: 4, altitude: 0, isPencil: true, speed: 0)
        XCTAssertEqual(flat.pressure, 1, "pressure stops at 100 %")
        XCTAssertEqual(flat.tilt ?? -1, 90, accuracy: 0.001)
        let finger = PenMeter.reading(force: 0, maximumForce: 0, altitude: .pi / 2, isPencil: false, speed: 50)
        XCTAssertNil(finger.pressure)
        XCTAssertNil(finger.tilt)
        XCTAssertEqual(finger.speed, 50)
        XCTAssertFalse(finger.pencil)
    }

    func testPalmSizeMovesThePalmRadius() {
        XCTAssertGreaterThan(PalmSize.large.radius, PalmSize.medium.radius)
        XCTAssertGreaterThan(PalmSize.medium.radius, PalmSize.small.radius)
        // The simulator's synthesized touches (about 32 pt) still draw at Small.
        XCTAssertGreaterThan(PalmSize.small.radius, 32)
        XCTAssertEqual(PalmSize.medium.radius, 40)
        // Values stored as palm sensitivity read as palm sizes.
        XCTAssertEqual(PalmSize(stored: "high"), .small)
        XCTAssertEqual(PalmSize(stored: "normal"), .medium)
        XCTAssertEqual(PalmSize(stored: "low"), .large)
        XCTAssertEqual(PalmSize(stored: "large"), .large)
    }
}
