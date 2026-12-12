// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The Lumen flags: one per area, off until turned on, kept on this device, and never set by a launch argument.
final class LumenFlagsTests: XCTestCase {
    private var suite: UserDefaults!
    private let suiteName = "LumenFlagsTests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suiteName)
        suite = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    func testEveryAreaHasItsOwnFlagAndAllAreOff() {
        XCTAssertEqual(LumenArea.allCases.map(\.rawValue),
                       ["shell", "firstRun", "library", "today", "search", "markdown", "settings", "notebook", "pdf", "sync", "share", "tasks", "study", "scan", "knowledge", "math", "ai", "whiteboard", "importer", "slides", "epub", "voice", "extras", "extraPlaces"])
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        for area in LumenArea.allCases {
            XCTAssertFalse(flags.isOn(area), area.rawValue)
        }
        XCTAssertTrue(flags.showsExtraPlaces, "without the Lumen shell every place shows")
    }

    /// UserDefaults reads names starting test., debug. or demo. from launch arguments too, and the release check fails on them.
    func testTheKeysAreOrdinarySettings() {
        let keys = LumenArea.allCases.map(\.key)
        XCTAssertEqual(Set(keys).count, keys.count)
        for key in keys {
            XCTAssertTrue(key.hasPrefix("lumen."), key)
            for prefix in ["test.", "debug.", "demo.", "perf.", "stub.", "fake."] {
                XCTAssertFalse(key.hasPrefix(prefix), key)
            }
        }
    }

    func testAFlagIsSavedOnThisDevice() {
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        flags.set(.library, true)
        XCTAssertTrue(flags.library)
        XCTAssertTrue(suite.bool(forKey: LumenFlagKey.library))
        let again = LumenFlags(defaults: suite, allOn: false)
        XCTAssertTrue(again.library)
        XCTAssertFalse(again.today)
        again.set(.library, false)
        XCTAssertFalse(LumenFlags(defaults: suite, allOn: false).library)
    }

    func testSavedValuesReadAsUserDefaultsWould() {
        let flags = LumenFlags(defaults: suite, savedValues: [
            LumenFlagKey.shell: true, LumenFlagKey.today: "YES", LumenFlagKey.pdf: 0, LumenFlagKey.search: "maybe",
        ], allOn: false)
        XCTAssertTrue(flags.shell)
        XCTAssertTrue(flags.today)
        XCTAssertFalse(flags.pdf)
        XCTAssertFalse(flags.search)
    }

    /// A launch argument lands in UserDefaults' argument domain, which the flags never read: only what was saved counts.
    func testALaunchArgumentDoesNotTurnAFlagOn() {
        let flags = LumenFlags(defaults: .standard, savedValues: [:], allOn: false)
        XCTAssertFalse(flags.shell)
    }

    func testAllOnForcesEveryPlaceForOneLaunchOnly() {
        let saved = [LumenFlagKey.shell: true, LumenFlagKey.extraPlaces: false]
        let flags = LumenFlags(defaults: suite, savedValues: saved, allOn: true, launched: [])
        for area in LumenArea.allCases {
            XCTAssertTrue(flags.isOn(area), area.rawValue)
            XCTAssertTrue(flags.isForced(area), area.rawValue)
        }
        XCTAssertEqual(LumenFlags.allArgument, "-lumen.all")
        XCTAssertTrue(flags.showsExtraPlaces)
        XCTAssertEqual(LumenShellPlaces.phoneTabs(showsExtraPlaces: flags.showsExtraPlaces),
                       [.today, .notes, .study, .tasks, .voice])
        XCTAssertTrue(LumenShellPlaces.showsTags(showsExtraPlaces: flags.showsExtraPlaces))
        XCTAssertTrue(flags.knowledge)
        XCTAssertFalse(flags.saved.contains(.extraPlaces))
        XCTAssertNil(suite.object(forKey: LumenFlagKey.extraPlaces))
        let next = LumenFlags(defaults: suite, savedValues: saved, allOn: false, launched: [])
        XCTAssertFalse(next.showsExtraPlaces)
        XCTAssertFalse(next.isForced(.extraPlaces))
    }

    func testExtraPlacesHideOnlyUnderTheLumenShell() {
        XCTAssertTrue(LumenFlags.showsExtraPlaces(shell: false, extraPlaces: false))
        XCTAssertFalse(LumenFlags.showsExtraPlaces(shell: true, extraPlaces: false))
        XCTAssertTrue(LumenFlags.showsExtraPlaces(shell: true, extraPlaces: true))
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: false)
        flags.set(.shell, true)
        XCTAssertFalse(flags.showsExtraPlaces)
        flags.set(.extraPlaces, true)
        XCTAssertTrue(flags.showsExtraPlaces)
    }

    func testEveryFlagHasATitle() {
        for area in LumenArea.allCases {
            XCTAssertFalse(area.title.isEmpty, area.rawValue)
        }
    }
}
