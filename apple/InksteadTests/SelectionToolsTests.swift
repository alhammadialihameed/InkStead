// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// UI-28: Look up, Translate and Search the web from a selection.
final class SelectionToolsTests: XCTestCase {
    /// The text handed to the system, as the core's `clean_text` makes it.
    func testTheTextIsOneLineAndCutAtAWord() {
        XCTAssertEqual(SelectionToolCall.clean("  the\nnucleus\t holds  DNA ", max: 300), "the nucleus holds DNA")
        XCTAssertEqual(SelectionToolCall.clean("alpha beta gamma delta", max: 13), "alpha beta")
        // No space past half way: cut at the limit.
        XCTAssertEqual(SelectionToolCall.clean("abcdefghijklmnop", max: 5), "abcde")
        XCTAssertEqual(SelectionToolCall.clean("الخلية والنواة", max: 300), "الخلية والنواة")
    }

    /// The text menus keep the system's own items and lose only its web search, at any depth.
    @MainActor
    func testTheSystemWebSearchGoesAndTheRestStays() {
        let copy = UICommand(title: "Copy", action: #selector(UIResponderStandardEditActions.copy(_:)))
        let web = UICommand(title: "Search Web", action: NSSelectorFromString("_searchWeb:"))
        let lookUp = UICommand(title: "Look Up", action: NSSelectorFromString("_define:"))
        let group = UIMenu(title: "", options: .displayInline, children: [lookUp, web])
        let kept = SelectionEditMenu.withoutWebSearch([copy, group])
        XCTAssertEqual(kept.count, 2)
        XCTAssertEqual((kept[0] as? UICommand)?.title, "Copy")
        let inner = (kept[1] as? UIMenu)?.children ?? []
        XCTAssertEqual(inner.compactMap { ($0 as? UICommand)?.title }, ["Look Up"])
    }

    /// Our "Search the web" comes last, once, and only when there are words to search.
    @MainActor
    func testOurSearchTheWebIsAddedForText() {
        let web = UICommand(title: "Search Web", action: NSSelectorFromString("_searchWeb:"))
        let menu = SelectionEditMenu.menu([web], selected: "mitochondria", onSearchWeb: { _ in })
        XCTAssertEqual(menu.children.count, 1)
        XCTAssertEqual((menu.children.last as? UIAction)?.title, L10n.tr("Search the web"))
        XCTAssertTrue(SelectionEditMenu.menu([], selected: "  — ", onSearchWeb: { _ in }).children.isEmpty)
    }

    func testOnlyAWebSearchSelectorCounts() {
        XCTAssertTrue(SelectionEditMenu.isWebSearch(NSSelectorFromString("_searchWeb:")))
        XCTAssertFalse(SelectionEditMenu.isWebSearch(#selector(UIResponderStandardEditActions.copy(_:))))
        XCTAssertFalse(SelectionEditMenu.isWebSearch(NSSelectorFromString("_translate:")))
    }

    /// The web search address is the person's own browser and engine, with the text encoded.
    func testTheWebSearchAddress() {
        XCTAssertEqual(SelectionActions.webSearchURL("C++ & you")?.absoluteString, "x-web-search://?C%2B%2B%20%26%20you")
    }
}
