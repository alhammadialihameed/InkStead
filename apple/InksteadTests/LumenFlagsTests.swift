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

    /// `-lumen.all` turns the design areas on and leaves the extra places hidden, as testers will see the app.
    func testAllOnTurnsEveryDesignAreaOnButNotTheExtraPlaces() {
        let flags = LumenFlags(defaults: suite, savedValues: [:], allOn: true)
        for area in LumenArea.allCases where area.isDesignArea {
            XCTAssertTrue(flags.isOn(area), area.rawValue)
        }
        XCTAssertFalse(LumenArea.extraPlaces.isDesignArea)
        XCTAssertFalse(flags.isOn(.extraPlaces))
        XCTAssertFalse(flags.showsExtraPlaces, "the Lumen shell is on and the extra places stay hidden")
        // Settings › Developer: the design areas are held on, Extra places keeps a working switch.
        XCTAssertTrue(flags.isForced(.shell))
        XCTAssertFalse(flags.isForced(.extraPlaces))
        flags.set(.extraPlaces, true)
        XCTAssertTrue(flags.showsExtraPlaces, "the Extra places switch still works under -lumen.all")
        let withExtra = LumenFlags(defaults: suite, savedValues: [LumenFlagKey.extraPlaces: true], allOn: true)
        XCTAssertTrue(withExtra.showsExtraPlaces, "a saved extraPlaces still counts")
        XCTAssertEqual(LumenFlags.allArgument, "-lumen.all")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:]).allOn, "the tests start without -lumen.all")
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
