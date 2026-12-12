// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The Lumen notebook's pen tray (`LumenFlags.notebook`): off by default; where a dropped tray lands is the core's
/// rule, with left and right the screen's; one position per device class, kept and synced through the core; the
/// classic toolbar's place carried over the first time.
@MainActor
final class LumenNotebookTests: XCTestCase {
    func testReadOnlyInspectorKeepsPageNavigation() {
        XCTAssertTrue(InspectorPageAction.overview.enabled(readOnly: true))
        for action in [InspectorPageAction.paper, .addPage] {
            XCTAssertFalse(action.enabled(readOnly: true))
            XCTAssertTrue(action.enabled(readOnly: false))
        }
    }

    func testTheNotebookFlagIsOffByDefault() {
        let suite = UserDefaults(suiteName: "LumenNotebookTests")!
        suite.removePersistentDomain(forName: "LumenNotebookTests")
        XCTAssertFalse(LumenFlags(defaults: suite, savedValues: [:], allOn: false, launched: []).notebook)
        XCTAssertEqual(LumenFlags.argument(for: .notebook), "-lumen.notebook")
    }

    // MARK: Where the tray lands: the core's snap

    func testDropsNearAnEdgeDockAndElsewhereFloatThroughTheCore() {
        let area = CGSize(width: 1000, height: 800), tray = CGSize(width: 400, height: 68)
        XCTAssertEqual(LumenTraySnap.distance, 48)
        XCTAssertEqual(LumenTraySnap.landing(centre: CGPoint(x: 500, y: 780), area: area, tray: tray), .bottom)
        XCTAssertEqual(LumenTraySnap.landing(centre: CGPoint(x: 500, y: 20), area: area, tray: tray), .top)
        XCTAssertEqual(LumenTraySnap.landing(centre: CGPoint(x: 30, y: 400), area: area, tray: tray), .left)
        XCTAssertEqual(LumenTraySnap.landing(centre: CGPoint(x: 970, y: 400), area: area, tray: tray), .right)
        // 49 pt from the bottom: just outside the snap distance, so it floats where let go.
        XCTAssertEqual(LumenTraySnap.landing(centre: CGPoint(x: 500, y: 751), area: area, tray: tray),
                       .floating(x: 0.5, y: 751.0 / 800))
        XCTAssertEqual(LumenTraySnap.landing(centre: CGPoint(x: 500, y: 400), area: area, tray: tray), .floating(x: 0.5, y: 0.5))
    }

    func testLayoutKeepsDockedTraysAtTheirEdgeAndFloatingOnesWhole() {
        let area = CGSize(width: 1000, height: 800), tray = CGSize(width: 400, height: 68)
        XCTAssertEqual(LumenTrayLayout.centre(of: .bottom, area: area, tray: tray, margin: 16), CGPoint(x: 500, y: 750))
        XCTAssertEqual(LumenTrayLayout.centre(of: .top, area: area, tray: tray, margin: 16), CGPoint(x: 500, y: 50))
        let rail = CGSize(width: 68, height: 500)
        XCTAssertEqual(LumenTrayLayout.centre(of: .left, area: area, tray: rail, margin: 16), CGPoint(x: 50, y: 400))
        XCTAssertEqual(LumenTrayLayout.centre(of: .right, area: area, tray: rail, margin: 16), CGPoint(x: 950, y: 400))
        // A floating tray let go at the very edge stays whole on the page.
        XCTAssertEqual(LumenTrayLayout.centre(of: .floating(x: 0, y: 1), area: area, tray: tray, margin: 16),
                       CGPoint(x: 216, y: 750))
    }

    // MARK: One position per device class

    func testTheFirstPositionIsTheClassicToolbarsAndADropIsKept() {
        XCTAssertEqual(LumenTrayDock(ToolbarPlacement.top), .top)
        XCTAssertEqual(LumenTrayDock(ToolbarPlacement.left), .left)
        XCTAssertEqual(LumenTrayDock(ToolbarPlacement.right), .right)
        XCTAssertEqual(LumenTrayDock(ToolbarPlacement.floating), .bottom)

        let store = LumenMemoryTrayStore()
        let tray = LumenTrayState(store: store, deviceClass: .tablet, classic: .left)
        XCTAssertEqual(tray.dock, .left)
        tray.traySize = CGSize(width: 400, height: 68)
        let area = CGSize(width: 1000, height: 800)
        // The finger near the bottom edge: the core docks it there.
        tray.dragged(by: CGSize(width: 450, height: 370), finger: CGPoint(x: 500, y: 780), area: area)
        XCTAssertTrue(tray.isDragging)
        XCTAssertEqual(tray.hotDock, .bottom)
        tray.dragged(by: CGSize(width: 450, height: 0), finger: CGPoint(x: 500, y: 400), area: area)
        XCTAssertNil(tray.hotDock, "in the middle it would float")
        tray.dragged(by: CGSize(width: 450, height: 370), finger: CGPoint(x: 500, y: 780), area: area)
        XCTAssertEqual(tray.drop(finger: CGPoint(x: 500, y: 780), area: area), .bottom)
        XCTAssertFalse(tray.isDragging)
        XCTAssertEqual(store.position(for: .tablet), .bottom)
        XCTAssertNil(store.position(for: .phone), "a tablet's drop leaves the phone's place alone")
        // The next editor on this device starts where the tray landed, whatever the classic toolbar says.
        XCTAssertEqual(LumenTrayState(store: store, deviceClass: .tablet, classic: .top).dock, .bottom)
    }

    func testSettingsChoicesKeepAFloatingPlace() {
        XCTAssertEqual(LumenTrayChoice.allCases.map(\.rawValue), ["top", "bottom", "left", "right", "floating"])
        XCTAssertEqual(LumenTrayChoice(.floating(x: 0.2, y: 0.3)), .floating)
        XCTAssertEqual(LumenTrayChoice.floating.dock(keeping: .floating(x: 0.2, y: 0.3)), .floating(x: 0.2, y: 0.3))
        XCTAssertEqual(LumenTrayChoice.floating.dock(keeping: .top), .floating(x: 0.5, y: 0.5))
        XCTAssertEqual(LumenTrayChoice.left.dock(keeping: .top), .left)
    }

    #if canImport(InksteadCore)
    /// The position lives in the library's synced settings, one key per device class, read back by a new store.
    func testTheCoreKeepsOnePositionPerDeviceClassInTheSyncedSettings() throws {
        let temp = FileManager.default.temporaryDirectory
        let root = temp.appending(path: "tray-\(UUID().uuidString)")
        let data = temp.appending(path: "tray-data-\(UUID().uuidString)")
        defer { [root, data].forEach { try? FileManager.default.removeItem(at: $0) } }
        let library = try CoreLibraryBackend(
            path: root.path(percentEncoded: false), appDataDir: data.path(percentEncoded: false), deviceID: newDeviceId()
        )
        let store = LumenTrayStores.store(for: library)
        XCTAssertTrue(store is LumenCoreTrayStore)
        XCTAssertNil(store.position(for: .tablet))
        store.setPosition(.floating(x: 0.25, y: 0.8), for: .tablet)
        store.setPosition(.right, for: .phone)
        let again = LumenTrayStores.store(for: library)
        XCTAssertEqual(again.position(for: .tablet), .floating(x: 0.25, y: 0.8))
        XCTAssertEqual(again.position(for: .phone), .right)
        XCTAssertNotNil(library.setting("ui.toolbar.position.tablet"))
        XCTAssertNotNil(library.setting("ui.toolbar.position.phone"))
        // The old bare "floating" docks at the bottom (the core's migration).
        try library.setSetting("ui.toolbar.position.tablet", value: #"{"position":"floating"}"#)
        XCTAssertEqual(again.position(for: .tablet), .bottom)
    }

    func testDockConvertsBothWaysWithTheCore() {
        for dock in [LumenTrayDock.top, .bottom, .left, .right, .floating(x: 0.3, y: 0.6)] {
            XCTAssertEqual(LumenTrayDock(dock.core), dock)
        }
        XCTAssertEqual(LumenTrayDeviceClass.phone.core, .phone)
        XCTAssertEqual(LumenTrayDeviceClass.tablet.core, .tablet)
    }
    #endif

    func testTheSpringStartsAtTheReleaseSpeedButNeverFlingsTheTrayAway() {
        let from = CGPoint(x: 100, y: 100), to = CGPoint(x: 100, y: 300)
        // 400 pt/s toward a target 200 pt away: two ways a second.
        XCTAssertEqual(LumenTrayGrip.startSpeed(velocity: CGSize(width: 0, height: 400), from: from, to: to), 2, accuracy: 0.001)
        // Away from it: negative.
        XCTAssertEqual(LumenTrayGrip.startSpeed(velocity: CGSize(width: 0, height: -400), from: from, to: to), -2, accuracy: 0.001)
        // A flick: held at 8.
        XCTAssertEqual(LumenTrayGrip.startSpeed(velocity: CGSize(width: 0, height: 1_000_000), from: from, to: to), 8)
        // Already there: no speed.
        XCTAssertEqual(LumenTrayGrip.startSpeed(velocity: CGSize(width: 500, height: 500), from: from, to: from), 0)
    }

    // MARK: Clear of the inspector

    func testATrayUnderTheInspectorIsDrawnBesideIt() {
        let area = CGSize(width: 1000, height: 800)
        // The panel: 340 wide, 16 from the right edge, top to bottom.
        let panel = CGRect(x: 644, y: 16, width: 340, height: 768)
        let rail = CGSize(width: 68, height: 500)
        let right = LumenTrayLayout.centre(of: .right, area: area, tray: rail, margin: 16)
        // A right rail ends 16 pt before the panel.
        let dx = LumenTrayLayout.clearing(panel, centre: right, tray: rail, area: area, margin: 16)
        XCTAssertEqual(right.x + dx + rail.width / 2, panel.minX - 16)
        // A left rail isn't under it.
        let left = LumenTrayLayout.centre(of: .left, area: area, tray: rail, margin: 16)
        XCTAssertEqual(LumenTrayLayout.clearing(panel, centre: left, tray: rail, area: area, margin: 16), 0)
        // A floating tray under the panel moves left; one too wide for the room left keeps to the far margin.
        let row = CGSize(width: 300, height: 68)
        let floating = LumenTrayLayout.centre(of: .floating(x: 0.8, y: 0.5), area: area, tray: row, margin: 16)
        let fdx = LumenTrayLayout.clearing(panel, centre: floating, tray: row, area: area, margin: 16)
        XCTAssertEqual(floating.x + fdx + row.width / 2, panel.minX - 16)
        let wide = CGSize(width: 800, height: 68)
        let bottom = LumenTrayLayout.centre(of: .bottom, area: area, tray: wide, margin: 16)
        let wdx = LumenTrayLayout.clearing(panel, centre: bottom, tray: wide, area: area, margin: 16)
        XCTAssertEqual(bottom.x + wdx - wide.width / 2, 16)
        // A closed inspector moves nothing.
        XCTAssertEqual(LumenTrayLayout.clearing(nil, centre: right, tray: rail, area: area, margin: 16), 0)
        // The panel on the left (the trailing side in Arabic): a left rail moves right.
        let leftPanel = CGRect(x: 16, y: 16, width: 340, height: 768)
        let ldx = LumenTrayLayout.clearing(leftPanel, centre: left, tray: rail, area: area, margin: 16)
        XCTAssertEqual(left.x + ldx - rail.width / 2, leftPanel.maxX + 16)
    }

    // MARK: Inspector

    func testTheInspectorHasPenPageAndInfo() {
        XCTAssertEqual(LumenInspectorTab.allCases, [.pen, .page, .info])
        let expected: [String]
        switch AppSettings.shared.languageCode {
        case "ar": expected = ["القلم", "الصفحة", "المعلومات"]
        case "nl": expected = ["Pen", "Pagina", "Info"]
        default: expected = ["Pen", "Page", "Info"]
        }
        XCTAssertEqual(LumenInspectorTab.allCases.map(\.title), expected)
        XCTAssertEqual(LumenNotebookInspector.width, 340)
    }
}
