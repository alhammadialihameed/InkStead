// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 6 batch C Notes and reading: the numbers and each part's element tokens in all six themes.
@MainActor
final class InkReadingTests: XCTestCase {
    func testTheMarginGrowsInTenPercentStepsWithinThePage() {
        XCTAssertEqual(InkMarginWidth.step(0.4, up: true), 0.5, accuracy: 1e-9)
        XCTAssertEqual(InkMarginWidth.step(0.4, up: false), 0.3, accuracy: 1e-9)
        XCTAssertEqual(InkMarginWidth.step(1, up: true), 1, accuracy: 1e-9)
        XCTAssertEqual(InkMarginWidth.step(0.1, up: false), 0.1, accuracy: 1e-9)
    }

    func testAReadingOptionIsSunkenAndTheFocusedFieldEdgeDoubles() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let option = try Pixels(InkReaderOption(Text(verbatim: "Literata"), isChosen: true) {}.frame(width: 120), theme: theme)
            try option.assert(x: 6, y: option.height / 2, is: EpubReaderSettingsTokens.option(c), "option, \(theme.rawValue)")
            let field = try Pixels(InkFormFieldFrame(isFocused: true).frame(width: 100, height: 30).padding(8), theme: theme)
            try field.assert(x: 9, y: 23, is: PdfFormFieldTokens.edge(c), "focused edge, \(theme.rawValue)")
        }
    }
}
