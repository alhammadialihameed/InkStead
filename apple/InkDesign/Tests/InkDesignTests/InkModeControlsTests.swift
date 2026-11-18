// SPDX-License-Identifier: GPL-3.0-or-later

import InkDesign
import SwiftUI
import XCTest

/// The provisional controls of #184 (pending #308) build with content and state only.
@MainActor
final class InkModeControlsTests: XCTestCase {
    func testToggleMenuAndCardsTakeContentAndState() {
        var chosen = ""
        _ = InkToggle("Use for every note", detail: "Every note opens like this", isOn: .constant(true)).body
        _ = InkToggle("Use for every note", isOn: .constant(false)).body
        _ = InkMenu("Aa", items: { InkButton("Title", variant: .quiet) { chosen = "title" } }).body
        _ = InkMenu("More", systemImage: "ellipsis", iconOnly: true, items: { EmptyView() }).body
        _ = InkChoiceCard("Simple", detail: "Like a notes app.", isSelected: true) { chosen = "simple" }.body
        _ = InkChoiceCard("Advanced", detail: "Markdown with every tool.", isSelected: false) { chosen = "advanced" }.body
        XCTAssertEqual(chosen, "")
    }
}
