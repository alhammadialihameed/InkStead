// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import SwiftUI
import XCTest

/// The provisional controls (#308) build with content, variant and state only.
@MainActor
final class InkControlsTests: XCTestCase {
    func testButtonsTakeContentAndVariant() {
        var tapped = 0
        let buttons: [InkButton] = [
            InkButton("Add card", variant: .primary) { tapped += 1 },
            InkButton("Cancel") { tapped += 1 },
            InkButton("New flashcard", systemImage: "plus", iconOnly: true, variant: .quiet) { tapped += 1 },
        ]
        XCTAssertEqual(buttons.count, 3)
        _ = buttons.map(\.body)
    }

    func testOptionsKeepTheirOrder() {
        let options = [InkOption("simple", "Simple"), InkOption("advanced", "Advanced")]
        XCTAssertEqual(options.map(\.title), ["Simple", "Advanced"])
        _ = InkSegmented("Mode", options: options, selection: .constant("simple")).body
        _ = InkPicker("Deck", options: options, selection: .constant("advanced")).body
        _ = InkTextField("Front", placeholder: "Question or word", text: .constant(""), submit: .next).body
    }
}
