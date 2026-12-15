// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// The remaining screens in Lumen: their own flag, and the trash's tiles by kind.
final class LumenExtrasTests: XCTestCase {
    func testExtrasUsesLumenByDefault() {
        XCTAssertTrue(LumenFlags.shared.extras)
        XCTAssertEqual(LumenArea.extras.key, "lumen.extras")
    }

    func testTrashedItemsTakeTheTileOfTheirKind() {
        XCTAssertEqual(LumenTrashKind.tile(.note).hue, .green)
        XCTAssertEqual(LumenTrashKind.tile(.notebook).hue, .blue)
        XCTAssertEqual(LumenTrashKind.tile(.file).hue, .slate)
        XCTAssertEqual(LumenTrashKind.tile(.file, name: "Lab.PDF").hue, .purple)
        XCTAssertEqual(LumenTrashKind.tile(.file, name: "Reading.epub").hue, .orange)
        XCTAssertEqual(LumenTrashKind.tile(.file, name: "Photo.heic").hue, .teal)
        XCTAssertEqual(LumenTrashKind.tile(.folder).hue, .gray)
    }

    func testTheToastActionKeepsItsClassicColorWithTheFlagOff() {
        // The test host starts without `-lumen.extras`: the classic color comes back unchanged.
        guard !LumenExtras.isOn else { return }
        XCTAssertEqual(LumenToastLook.action(Tokens.light, classic: Tokens.light.accentContainer), Tokens.light.accentContainer)
    }
}
