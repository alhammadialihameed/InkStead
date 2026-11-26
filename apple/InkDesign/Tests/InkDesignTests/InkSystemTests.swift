// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 10 System: what we give WidgetKit, ActivityKit and the control, in all six themes.
@MainActor
final class InkSystemTests: XCTestCase {
    func testWidgetsFollowLightAndDarkOnly() {
        XCTAssertEqual(InkWidget.theme(dark: false), .light)
        XCTAssertEqual(InkWidget.theme(dark: true), .dark)
    }

    /// The control's tint is one fixed color, the light accent, whatever the theme (white on it holds 6.4:1).
    func testTheControlTintIsTheLightAccent() throws {
        for theme in Tokens.Theme.allCases {
            let tint = try Pixels(Rectangle().fill(InkQuickNoteControl.tint).frame(width: 8, height: 8), theme: theme)
            try tint.assert(x: 4, y: 4, is: Tokens.Theme.light.colors.accent, "tint, \(theme.rawValue)")
        }
    }

    func testEveryActivityKindHasItsSymbol() {
        for kind in InkActivityKind.allCases {
            XCTAssertFalse(kind.systemImage.isEmpty, kind.rawValue)
        }
    }

    func testTheWidgetsMainButtonIsTheAccentAndTheOtherIsSunken() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let main = try Pixels(Button("Write") {}.buttonStyle(InkWidgetButtonStyle(isMain: true)).frame(width: 140), theme: theme)
            try main.assert(x: 20, y: 4, is: WidgetTokens.button(c), "Write, \(theme.rawValue)")
            let other = try Pixels(Button("Type") {}.buttonStyle(InkWidgetButtonStyle(isMain: false)).frame(width: 140), theme: theme)
            try other.assert(x: 20, y: 4, is: WidgetTokens.button2(c), "Type, \(theme.rawValue)")
        }
    }

    func testTheActivityButtonIsSunkenWithItsEdge() throws {
        for theme in Tokens.Theme.allCases {
            let button = try Pixels(Button("Pause") {}.buttonStyle(InkActivityButtonStyle()), theme: theme)
            try button.assert(x: button.width / 2, y: 4, is: LiveActivityTokens.button(theme.colors), "Pause, \(theme.rawValue)")
        }
    }
}
