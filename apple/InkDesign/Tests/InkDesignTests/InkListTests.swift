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

/// Group 4, batch B.
@MainActor
final class InkListMoreTests: XCTestCase {
    func testTheMatchIsMarkedEverywhereInAnyCase() {
        let c = Tokens.Theme.light.colors
        let text = InkSearchHit.marked("Period: the period", match: "period", c)
        let marked = text.runs.filter { $0.backgroundColor != nil }.map { String(text[$0.range].characters) }
        XCTAssertEqual(marked, ["Period", "period"])
        XCTAssertTrue(text.runs.allSatisfy { $0.backgroundColor == nil || $0.backgroundColor == SearchResultTokens.matchFill(c) })
    }

    func testTheSearchCardAndHitUseTheirTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let card = InkSearchResult(Text("Physics lab"), kindWord: Text("notebook"), meta: Text("Physics"), hitsLabel: Text("1 hit"),
                                       systemImage: "book.closed", hits: [InkSearchHit("a", place: Text("Page 2"), snippet: "the period", match: "period") {}]) {}
                .frame(width: 320)
            let image = try Pixels(card, theme: theme)
            try image.assert(x: 160, y: 4, is: SearchResultTokens.card(c), "card, \(theme.rawValue)")
            try image.assert(x: 160, y: 0.5, is: SearchResultTokens.cardEdge(c), "edge, \(theme.rawValue)")
            try image.assert(x: 16, y: image.height - 14, is: SearchResultTokens.hit(c), "hit box, \(theme.rawValue)")
        }
    }

    func testChangeMarksAndTextUseTheirTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let added = try Pixels(InkChangeBox(.added).frame(width: 40, height: 20), theme: theme)
            try added.assert(x: 20, y: 10, is: VersionHistoryTokens.addedFill(c), "added fill, \(theme.rawValue)")
            try added.assert(x: 20, y: 0.75, is: VersionHistoryTokens.addedEdge(c), "added edge, \(theme.rawValue)")
            let text = InkChanges.text([("a", nil), ("b", .added), ("c", .removed)], c)
            let runs = Array(text.runs)
            XCTAssertEqual(runs.count, 3)
            XCTAssertEqual(runs[1].underlineStyle, .single)
            XCTAssertEqual(runs[1].foregroundColor, VersionHistoryTokens.addedText(c))
            XCTAssertEqual(runs[2].strikethroughStyle, .single)
            XCTAssertEqual(runs[2].foregroundColor, VersionHistoryTokens.removedText(c))
        }
    }

    func testTheQuickCaptureTileAndPaperUseTheirTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let tile = try Pixels(InkQuickCaptureTile(Text("Notebook"), systemImage: "book.closed", line: Text("pages")) {}.frame(width: 120), theme: theme)
            try tile.assert(x: 60, y: 4, is: QuickCaptureTokens.tile(c), "tile, \(theme.rawValue)")
            try tile.assert(x: 60, y: 0.5, is: QuickCaptureTokens.edge(c), "tile edge, \(theme.rawValue)")
            let page = try Pixels(InkPaperDrawing(paper: .blank).frame(width: 60, height: 80), theme: theme)
            try page.assert(x: 30, y: 40, is: TemplateTileTokens.page(c), "page, \(theme.rawValue)")
        }
    }

    func testTheTrashSwipeColorsAreItsTokens() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let swipe = InkTrashRow.swipe(c)
            XCTAssertEqual(swipe.restore, TrashRowTokens.swipeRestore(c))
            XCTAssertEqual(swipe.deleteLabel, TrashRowTokens.swipeDeleteLabel(c))
        }
    }
}
