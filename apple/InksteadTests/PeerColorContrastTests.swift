// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// The words on a collaborator's color are readable: dark on a light color, light on a deep one, 4.5:1 on every
/// palette color (as Android's PeerColorContrastTest).
final class PeerColorContrastTests: XCTestCase {
    private func hex(_ value: UInt32) -> UIColor {
        UIColor(argb: 0xFF00_0000 | value)
    }

    func testALightColorGetsDarkWordsAndADeepOneLightWords() {
        XCTAssertEqual(PeerColor.words(on: hex(0xFFE14D)), PeerColor.dark)
        XCTAssertEqual(PeerColor.words(on: hex(0x8FD694)), PeerColor.dark)
        XCTAssertEqual(PeerColor.words(on: hex(0x1F5FBF)), PeerColor.light)
        XCTAssertEqual(PeerColor.words(on: hex(0x7B3FB8)), PeerColor.light)
    }

    func testTheWordsReachFourAndAHalfToOneOnEveryPaletteColor() {
        let palette: [UInt32] = [
            0x1A1A1A, 0x6B6B6B, 0x1F5FBF, 0x3FA7E0, 0xD62828, 0xE0559B, 0x2A9D4B, 0x7A8B2E, 0xF07F1A, 0x8A5A2B,
            0x7B3FB8, 0xFFFFFF, 0xFFE14D, 0x9BE67A, 0xFF9CCB, 0x8CCBFF,
        ]
        for value in palette {
            let color = hex(value)
            let ratio = PeerColor.contrast(color, PeerColor.words(on: color))
            XCTAssertGreaterThanOrEqual(ratio, 4.5, String(format: "%06X: %.2f", value, ratio))
        }
    }

    func testTheRatioIsWCAGs() {
        XCTAssertEqual(PeerColor.contrast(.black, .white), 21, accuracy: 0.01)
        XCTAssertEqual(PeerColor.contrast(hex(0x777777), .white), 4.48, accuracy: 0.02)
    }
}
