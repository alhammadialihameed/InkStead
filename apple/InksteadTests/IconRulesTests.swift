// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Icons on Apple (docs/spec/09-interface.md, icons rule 3; Ali, 2026-11-26: "as Apple's own apps"): generic actions
/// are SF Symbols, Inkstead's own tools keep their line icons, and the tab icons are the design's in Apple's symbols.
final class IconRulesTests: XCTestCase {
    private let tools: [InkIcon] = [.pen, .fountainPen, .pencil, .highlighter, .eraser, .lasso, .calligraphy, .brush,
                                    .softpaint, .tape, .ruler, .watercolor, .laser, .space, .connector, .mirror]
    private let generic: [InkIcon] = [.undo, .redo, .sidebar, .plus, .more, .shapes, .text, .image, .lock, .layers,
                                      .outline, .sticker, .table, .checkbox, .link, .zoom, .tools, .play, .pause, .stop,
                                      .send, .tablet, .phone, .laptop]

    func testToolsKeepTheirLineIcons() {
        for icon in tools {
            XCTAssertNil(icon.systemImage, "\(icon) is one of our tools and keeps its line icon")
        }
    }

    func testGenericActionsAreSymbolsThatExist() {
        for icon in generic {
            guard let name = icon.systemImage else {
                XCTFail("\(icon) has no SF Symbol")
                continue
            }
            XCTAssertNotNil(UIImage(systemName: name), "\(icon): no SF Symbol named \(name) on this system")
        }
    }

    func testThePlayerKeepsItsFilledPlay() {
        XCTAssertEqual(InkIcon.play.systemImage, "play.fill")
    }

    /// Five different glyphs, so the tabs are easy to tell apart (HIG: Tab bars).
    func testNoTwoTabsShareAGlyph() {
        let tabs = ["calendar", LibrarySection.allNotes.systemImage, LibrarySection.study.systemImage,
                    LibrarySection.tasks.systemImage, LibrarySection.voiceNotes.systemImage]
        XCTAssertEqual(Set(tabs).count, tabs.count, "two tabs share a symbol: \(tabs)")
    }

    func testTheTabIconsAreTheDesignsInSymbols() {
        XCTAssertEqual(LibrarySection.allNotes.systemImage, "text.book.closed")
        XCTAssertEqual(LibrarySection.study.systemImage, "graduationcap")
        XCTAssertEqual(LibrarySection.tasks.systemImage, "checklist")
        XCTAssertEqual(LibrarySection.voiceNotes.systemImage, "mic")
        for name in ["calendar", "text.book.closed", "graduationcap", "checklist", "mic"] {
            XCTAssertNotNil(UIImage(systemName: name), "no SF Symbol named \(name)")
        }
    }
}
