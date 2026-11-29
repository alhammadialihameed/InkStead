// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 9 Security, devices, sharing and onboarding: the numbers and each part's element tokens in all six themes.
@MainActor
final class InkSecurityTests: XCTestCase {
    func testPairingDigitsReadInTwoGroupsAndTheRingCountsDown() {
        XCTAssertEqual(InkPairing.digits("482913"), "482 913")
        XCTAssertEqual(InkPairing.digits("48291"), "48291", "not six digits: as it is")
        XCTAssertEqual(InkPairing.left(150, of: 300), 0.5, accuracy: 1e-9)
        XCTAssertEqual(InkPairing.left(-4, of: 300), 0)
        XCTAssertEqual(InkPairing.left(10, of: 0), 0)
    }

    func testInitialsAreTheFirstAndLastName() {
        XCTAssertEqual(InkInitials.of("Noor Ali"), "NA")
        XCTAssertEqual(InkInitials.of("Sam de Vries"), "SV")
        XCTAssertEqual(InkInitials.of("mira"), "M")
        XCTAssertEqual(InkInitials.of("  "), "")
    }

    func testEveryDeviceKindHasItsSymbol() {
        for kind in InkDeviceKind.allCases {
            XCTAssertFalse(kind.systemImage.isEmpty, kind.rawValue)
        }
        XCTAssertEqual(InkDeviceKind.tablet.systemImage, "ipad")
    }

    func testACameraToolThatIsOnHasTheAccent() throws {
        for theme in Tokens.Theme.allCases {
            let on = try Pixels(InkCameraTool(systemImage: "bolt.fill", label: Text(verbatim: "Flash"), isOn: true) {}, theme: theme)
            try on.assert(x: on.width / 2, y: 7, is: CameraControlsTokens.toolOn(theme.colors), "flash on, \(theme.rawValue)")
            let off = try Pixels(InkCameraTool(systemImage: "bolt.slash", label: Text(verbatim: "Flash"), isOn: false) {}, theme: theme)
            try off.assertClear(x: off.width / 2, y: 7, "flash off, \(theme.rawValue)")
        }
    }

    func testTheCurrentStepDotIsTheAccent() throws {
        for theme in Tokens.Theme.allCases {
            let dots = try Pixels(InkStepDots(count: 3, current: 1), theme: theme)
            try dots.assert(x: 21, y: 3, is: OnboardingStepTokens.dotNow(theme.colors), "current, \(theme.rawValue)")
            try dots.assert(x: 3, y: 3, is: OnboardingStepTokens.dot(theme.colors), "other, \(theme.rawValue)")
        }
    }

    func testTheLockedTabTheWarningAndTheAvatarHaveTheirFills() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let tab = try Pixels(InkLockedTab(Text(verbatim: "Locked")), theme: theme)
            try tab.assert(x: 4, y: tab.height / 2, is: AppLockTokens.tab(c), "locked tab, \(theme.rawValue)")
            let warning = try Pixels(InkRecoveryWarning(Text(verbatim: "Keep these words elsewhere.")).frame(width: 240), theme: theme)
            try warning.assert(x: 14, y: 3, is: RecoveryCodeTokens.warningFill(c), "warning, \(theme.rawValue)")
            let row = try Pixels(InkSharingRow(name: "Noor Ali", detail: Text(verbatim: "Joined"), owner: Text(verbatim: "Owner"),
                                               roleLabel: Text(verbatim: "Role"), role: Text(verbatim: "Owner")) { EmptyView() }
                .frame(width: 300), theme: theme)
            try row.assert(x: 18, y: row.height / 2 - 14, is: SharingRowTokens.avatarFill(c), "avatar, \(theme.rawValue)")
        }
    }
}
