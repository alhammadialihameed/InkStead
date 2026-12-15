// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Fresh and upgraded installations use every area without launch overrides.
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

    func testEveryAreaIsOnByDefault() {
        XCTAssertEqual(LumenArea.allCases.map(\.rawValue),
                       ["shell", "firstRun", "library", "today", "search", "markdown", "settings", "notebook", "pdf", "sync", "share", "tasks", "study", "scan", "knowledge", "math", "ai", "whiteboard", "importer", "slides", "epub", "voice", "extras", "extraPlaces"])
        let flags = LumenFlags()
        for area in LumenArea.allCases {
            XCTAssertTrue(flags.isOn(area), area.rawValue)
        }
        XCTAssertTrue(flags.showsExtraPlaces)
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

    func testUpgradeKeepsEditorChoicesAndEnablesEveryPlace() {
        let modes = MarkdownEditorModeStore(defaults: suite)
        modes.deviceDefault = .advanced
        modes.choose(.simple, for: "Draft.md", forEveryNote: false)
        for area in LumenArea.allCases { suite.set(false, forKey: area.key) }
        let flags = LumenFlags()
        for area in LumenArea.allCases { XCTAssertTrue(flags.isOn(area), area.rawValue) }
        XCTAssertEqual(modes.openMode(for: "Draft.md"), .simple)
        XCTAssertEqual(modes.openMode(for: "Other.md"), .advanced)
        XCTAssertEqual(LumenShellPlaces.phoneTabs(showsExtraPlaces: flags.showsExtraPlaces),
                       [.today, .notes, .study, .tasks, .voice])
        XCTAssertTrue(LumenShellPlaces.showsTags(showsExtraPlaces: flags.showsExtraPlaces))
    }

    func testEveryFlagHasATitle() {
        for area in LumenArea.allCases {
            XCTAssertFalse(area.title.isEmpty, area.rawValue)
        }
    }
}
