// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 4 Lists and collections: each part draws its element token in all six themes.
@MainActor
final class InkListTests: XCTestCase {
    func testTheSelectedRowHasItsFillAndEdgeAndTheOthersNothing() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let selected = try Pixels(InkListRowBackground(isSelected: true).frame(width: 300, height: 44), theme: theme)
            try selected.assert(x: 150, y: 22, is: ListRowTokens.selectedFill(c), "fill, \(theme.rawValue)")
            try selected.assert(x: 150, y: 0.75, is: ListRowTokens.selectedEdge(c), "edge, \(theme.rawValue)")
            // An unselected row draws nothing of its own (an all-clear image can't be read back, so the look is checked).
            XCTAssertNil(InkListRowBackground.look(isSelected: false, c), theme.rawValue)
        }
    }

    func testTheSettingsIconTileUsesItsTile() throws {
        for theme in Tokens.Theme.allCases {
            try Pixels(InkSettingsIconTile("lock"), theme: theme).assert(x: 14, y: 2, is: SettingsRowsTokens.tile(theme.colors), "tile, \(theme.rawValue)")
        }
    }

    func testAChosenTileHasItsSelectEdgeAndCheck() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let cover = InkTileCover(badge: nil, kind: nil, selection: true) { Color.white }.frame(width: 120)
            let image = try Pixels(cover, theme: theme)
            try image.assert(x: 60, y: 1, is: NotebookTileTokens.selectEdge(c), "edge, \(theme.rawValue)")
            // The check circle at the top trailing corner: 24 pt with 6 pt inset.
            try image.assert(x: 120 - 6 - 12, y: 6 + 3, is: NotebookTileTokens.selected(c), "check fill, \(theme.rawValue)")
            let rest = try Pixels(InkTileCover(badge: nil, kind: nil, selection: nil) { Color.white }.frame(width: 120), theme: theme)
            try rest.assert(x: 60, y: 0.5, is: NotebookTileTokens.edge(c), "rest edge, \(theme.rawValue)")
        }
    }

    func testTheChosenMarkIsARingWithAGap() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let mark = Color.green.frame(width: 40, height: 40)
                .modifier(InkChosenMark(shape: Circle(), isChosen: true, checkInMiddle: true, ring: CoverPickerTokens.ring(c),
                                        gap: CoverPickerTokens.gap(c), check: CoverPickerTokens.check(c)))
            let image = try Pixels(mark, theme: theme)
            try image.assert(x: image.width / 2, y: 1.25, is: CoverPickerTokens.ring(c), "ring, \(theme.rawValue)")
            try image.assertClear(x: image.width / 2, y: 3.5, "gap, \(theme.rawValue)")
        }
    }

    func testTheFolderPreviewAndCoversUseTheirStoredColor() throws {
        let red = Color(red: 0.84, green: 0.16, blue: 0.16)
        let cover = try Pixels(InkColorCover(red).frame(width: 90, height: 120), theme: .light)
        try cover.assert(x: 60, y: 60, is: red, "cover")
        try cover.assertNot(x: 4, y: 60, is: red, "spine")
    }
}
