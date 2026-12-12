// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead
import InkDesign

/// Review 2, notebook and PDF must-fixes: the built-in pen names in the app's language, the room a docked tray keeps
/// at its edge (the screen's, in Arabic too), where the tray starts, and the tray's glyphs on its dark glass.
@MainActor
final class LumenNotebookPDFReviewTests: XCTestCase {
    func testCounterKeepsClearOfBothEndsOfTheTray() {
        XCTAssertTrue(LumenTrayLayout.counterFits(width: 800, tray: 600, counter: 76))
        XCTAssertFalse(LumenTrayLayout.counterFits(width: 720, tray: 600, counter: 76))
        XCTAssertFalse(LumenTrayLayout.counterFits(width: 800, tray: 0, counter: 76))
    }

    func testZoomStepsStayWithinTheCanvasLimits() {
        let limits: ClosedRange<CGFloat> = 0.25...4
        XCTAssertEqual(LumenWhiteboardZoom.scale(0.10, limits: limits), 0.25)
        XCTAssertEqual(LumenWhiteboardZoom.scale(1.25, limits: limits), 1.25)
        XCTAssertEqual(LumenWhiteboardZoom.scale(5, limits: limits), 4)
    }

    // MARK: Pen names (must-fix 4)

    func testABuiltInPenShowsItsNameInTheAppsLanguage() {
        for pen in LumenPenNames.builtIn {
            let shown = LumenPenNames.shown(id: pen.id, name: pen.english)
            XCTAssertFalse(shown.isEmpty, pen.id)
            // In English the name is the core's own.
            if AppSettings.shared.languageCode == "en" { XCTAssertEqual(shown, pen.english, pen.id) }
        }
        XCTAssertEqual(LumenPenNames.builtIn.map(\.id), ["pen-ballpoint-black", "pen-ballpoint-blue", "pen-ballpoint-red",
                                                         "pen-fountain-black", "pen-pencil-gray", "pen-highlighter-yellow"])
    }

    func testARenamedPenKeepsTheNameTheyTyped() {
        XCTAssertEqual(LumenPenNames.shown(id: "pen-ballpoint-black", name: "Exam pen"), "Exam pen")
        XCTAssertEqual(LumenPenNames.shown(id: "pen-ballpoint-black", name: "black ballpoint"), "black ballpoint",
                       "only the core's exact name counts as untouched")
        XCTAssertEqual(LumenPenNames.shown(id: "pen-7f3a", name: "Black ballpoint"), "Black ballpoint",
                       "a saved pen of their own with the same words is theirs")
    }

    func testTheBuiltInNamesAreTranslated() throws {
        for language in ["nl", "ar"] {
            let bundle = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj").flatMap(Bundle.init(path:)))
            for pen in LumenPenNames.builtIn {
                let translated = bundle.localizedString(forKey: pen.english, value: nil, table: LumenNotebookStrings.table)
                XCTAssertNotEqual(translated, pen.english, "\(language): \(pen.english)")
            }
        }
    }

    // MARK: A docked tray keeps its edge (notebook must-fix 2)

    func testChangingEdgesUsesTheThicknessBeforeTheTrayIsMeasuredAgain() {
        let bar = CGSize(width: 650, height: 60)
        let rail = CGSize(width: 60, height: 650)
        let room = 60 + 16 + LumenTrayLayout.pageGap
        XCTAssertEqual(LumenTrayLayout.reserved(by: .left, tray: bar, margin: 16, folded: false).left, room)
        XCTAssertEqual(LumenTrayLayout.reserved(by: .top, tray: rail, margin: 16, folded: false).top, room)
    }

    func testInspectorFloatsWhenThePageWouldLoseMoreThanHalfTheDesk() {
        let rail = CGSize(width: 84, height: 600)
        for direction in [LayoutDirection.leftToRight, .rightToLeft] {
            let insets = LumenTrayLayout.pageInsets(.left, tray: rail, margin: 16, folded: false, direction: direction)
            XCTAssertEqual(LumenTrayLayout.inspectorRoom(width: 723, pageInsets: insets), 0)
            XCTAssertEqual(LumenTrayLayout.inspectorRoom(width: 1083, pageInsets: insets),
                           LumenNotebookInspector.width + 2 * Tokens.Spacing.s4)
        }
    }

    func testFloatingInspectorLeavesTheRailAndPageOnTheSameFreeEdge() {
        let insets = EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 84)
        let visible = LumenTrayLayout.visibleInsets(insets, floatingInspector: true)
        XCTAssertEqual(visible.leading, 84)
        XCTAssertEqual(visible.trailing, 0)
        XCTAssertEqual(LumenTrayLayout.visibleInsets(insets, floatingInspector: false), insets)
        XCTAssertEqual(LumenTrayLayout.visibleDock(.right, floatingInspector: true, direction: .leftToRight), .left)
        XCTAssertEqual(LumenTrayLayout.visibleDock(.left, floatingInspector: true, direction: .rightToLeft), .right)
        XCTAssertEqual(LumenTrayLayout.visibleDock(.right, floatingInspector: false, direction: .leftToRight), .right)
        XCTAssertEqual(LumenTrayLayout.visibleDock(.top, floatingInspector: true, direction: .leftToRight), .top)
    }

    func testBottomTrayFitsBesideEitherEdgeOfTheInspector() throws {
        let desk = CGRect(x: 129, y: 120, width: 691, height: 900)
        XCTAssertNil(LumenTrayLayout.rowLimit(desk: desk, inspector: nil, margin: 16))
        for x in [141, 468] {
            let panel = CGRect(x: CGFloat(x), y: 132, width: 340, height: 876)
            let width = try XCTUnwrap(LumenTrayLayout.rowLimit(desk: desk, inspector: panel, margin: 16))
            XCTAssertEqual(width, 307)
            let size = CGSize(width: width, height: 80)
            let centre = LumenTrayLayout.centre(of: .bottom, area: desk.size, tray: size, margin: 16)
            let shift = LumenTrayLayout.clearing(panel.offsetBy(dx: -desk.minX, dy: -desk.minY),
                                                 centre: centre, tray: size, area: desk.size, margin: 16)
            let row = CGRect(x: desk.minX + centre.x + shift - width / 2, y: desk.maxY - 96, width: width, height: 80)
            XCTAssertTrue(desk.contains(row))
            XCTAssertFalse(row.intersects(panel))
        }
    }

    func testADockedTrayKeepsItsEdge() {
        let tray = CGSize(width: 520, height: 64)
        let margin: CGFloat = 16
        let room = margin + LumenTrayLayout.pageGap
        XCTAssertEqual(LumenTrayLayout.reserved(by: .top, tray: tray, margin: margin, folded: false).top, tray.height + room)
        XCTAssertEqual(LumenTrayLayout.reserved(by: .bottom, tray: tray, margin: margin, folded: false).bottom, tray.height + room)
        let rail = CGSize(width: 64, height: 520)
        XCTAssertEqual(LumenTrayLayout.reserved(by: .left, tray: rail, margin: margin, folded: false).left, rail.width + room)
        XCTAssertEqual(LumenTrayLayout.reserved(by: .right, tray: rail, margin: margin, folded: false).right, rail.width + room)
        // Only a floating tray may lie over the page; a folded one is a small button.
        let none = LumenTrayLayout.reserved(by: .floating(x: 0.5, y: 0.9), tray: tray, margin: margin, folded: false)
        XCTAssertEqual([none.top, none.left, none.bottom, none.right], [0, 0, 0, 0])
        let folded = LumenTrayLayout.reserved(by: .left, tray: rail, margin: margin, folded: true)
        XCTAssertEqual([folded.top, folded.left, folded.bottom, folded.right], [0, 0, 0, 0])
        // Not measured yet: nothing kept.
        XCTAssertEqual(LumenTrayLayout.reserved(by: .top, tray: .zero, margin: margin, folded: false).top, 0)
    }

    /// Left and right are the screen's (UI-06): in Arabic the left dock's room is the page's trailing inset.
    func testTheEdgeIsTheScreensInArabic() {
        let rail = CGSize(width: 64, height: 520)
        let ltr = LumenTrayLayout.pageInsets(.left, tray: rail, margin: 16, folded: false, direction: .leftToRight)
        XCTAssertGreaterThan(ltr.leading, 0)
        XCTAssertEqual(ltr.trailing, 0)
        let rtl = LumenTrayLayout.pageInsets(.left, tray: rail, margin: 16, folded: false, direction: .rightToLeft)
        XCTAssertEqual(rtl.leading, 0)
        XCTAssertEqual(rtl.trailing, ltr.leading)
    }

    // MARK: Where the tray starts (PDF must-fix 4)

    func testTheTrayNeverStartsFloatingOverTheText() {
        XCTAssertEqual(LumenTrayLayout.startDock(.floating(x: 0.5, y: 0.5)), .bottom)
        XCTAssertEqual(LumenTrayLayout.startDock(.floating(x: 0.3, y: 0.35)), .bottom)
        // In an edge zone it stays where the core keeps it.
        XCTAssertEqual(LumenTrayLayout.startDock(.floating(x: 0.25, y: 0.9)), .floating(x: 0.25, y: 0.9))
        XCTAssertEqual(LumenTrayLayout.startDock(.floating(x: 0.75, y: 0.1)), .floating(x: 0.75, y: 0.1))
        for dock in [LumenTrayDock.top, .bottom, .left, .right] {
            XCTAssertEqual(LumenTrayLayout.startDock(dock), dock)
        }
    }

    func testTheKeptPositionIsNotChangedByTheStart() {
        let store = LumenMemoryTrayStore()
        store.setPosition(.floating(x: 0.5, y: 0.5), for: .tablet)
        let tray = LumenTrayState(store: store, deviceClass: .tablet, classic: .floating)
        XCTAssertEqual(tray.dock, .bottom, "starts at the bottom dock")
        XCTAssertEqual(store.position(for: .tablet), .floating(x: 0.5, y: 0.5), "the core's place is kept")
        tray.place(.floating(x: 0.5, y: 0.5))
        XCTAssertEqual(tray.dock, .floating(x: 0.5, y: 0.5), "floats in the middle once they put it there")
    }

    // MARK: The tray's glyphs on its glass (notebook must-fix 1)

    /// Dark glass takes the tray's solid fill as its tint, so the glyphs are measured against that fill: at least
    /// 3:1 in every theme.
    func testTheTrayGlyphsReachThreeToOneOnTheirFill() {
        for (name, colors) in [("light", Tokens.light), ("dark", Tokens.dark), ("paper", Tokens.paper),
                               ("hcLight", Tokens.hcLight), ("hcDark", Tokens.hcDark), ("eink", Tokens.eink)] {
            let ratio = Self.contrast(TrayDockTokens.icon(colors), TrayDockTokens.fill(colors))
            XCTAssertGreaterThanOrEqual(ratio, 3, "\(name): \(ratio)")
        }
    }

    private static func contrast(_ a: SwiftUI.Color, _ b: SwiftUI.Color) -> Double {
        func luminance(_ color: SwiftUI.Color) -> Double {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, alpha: CGFloat = 0
            UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &alpha)
            func channel(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * channel(Double(r)) + 0.7152 * channel(Double(g)) + 0.0722 * channel(Double(b))
        }
        let (l1, l2) = (luminance(a), luminance(b))
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}
