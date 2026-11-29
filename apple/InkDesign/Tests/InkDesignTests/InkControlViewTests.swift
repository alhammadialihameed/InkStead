// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// The views screens use instead of raw controls: they draw the elements' tokens and build with the API screens use.
@MainActor
final class InkControlViewTests: XCTestCase {
    func testInkButtonDrawsItsVariant() throws {
        for theme in Tokens.Theme.allCases {
            let look = InkButtonLook.of(.primary, enabled: true, theme.colors)
            let image = try Pixels(InkButton("Save") {}, theme: theme)
            if let fill = look.fill { try image.assert(x: 7, y: image.height / 2, is: fill, "primary, \(theme.rawValue)") }
        }
    }

    func testATapAreaKeepsItsOwnColorsWhenDisabled() throws {
        let red = SwiftUI.Color(red: 1, green: 0, blue: 0)
        let image = try Pixels(InkTapArea {} label: { red.frame(width: 40, height: 40) }.disabled(true), theme: .light)
        try image.assert(x: 20, y: 20, is: red, "no fade")
    }

    func testTheControlsBuildWithTheirShortForms() {
        // Built, not drawn: the forms screens use.
        _ = InkButton("Delete", systemImage: "trash", variant: .danger, role: .destructive) {}
        _ = InkIconButton("More", systemImage: "ellipsis") {}
        _ = InkToggle("Show streak", isOn: .constant(true))
        _ = InkToggle("Bold", isOn: .constant(false), kind: .format)
        _ = InkPicker("Sort", selection: .constant(1), kind: .segmented) { Text("A").tag(1); Text("B").tag(2) }
        _ = InkMenuButton("Sort", systemImage: "arrow.up.arrow.down") { InkMenuItemButton("Name") {} }
        _ = InkMenuItemButton(role: .destructive) {} label: { Label("Delete", systemImage: "trash") }
        _ = InkBarButton("Quick switcher", systemImage: "arrow.up.forward.square") {}
        _ = InkToggle("Folders first", isOn: .constant(true), kind: .menuItem)
        _ = InkTapArea(inList: true) {} label: { Text("Welcome") }
        _ = InkStepper(Text("Remind"), value: .constant(15), in: 0...120, step: 5, valueText: Text("15 minutes before"))
        _ = InkDatePicker("Remind at", selection: .constant(Date()), kind: .time)
    }
}
