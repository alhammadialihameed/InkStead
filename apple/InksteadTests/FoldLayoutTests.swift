// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// The iPhone Duo's layouts (docs/design-system/folds.md): which shell, where the fold is, and how much room a bar
/// has before it.
final class FoldLayoutTests: XCTestCase {
    func testTheOpenDuoGetsTheIPadShellAndItsCoverTheTabBar() {
        // The cover, 466 pt wide, and an ordinary iPhone: the tab bar.
        XCTAssertFalse(FoldLayout.usesTabletShell(idiom: .phone, windowWidth: 466))
        XCTAssertFalse(FoldLayout.usesTabletShell(idiom: .phone, windowWidth: 402))
        // The inner screen, open or half open: the sidebar and content.
        XCTAssertTrue(FoldLayout.usesTabletShell(idiom: .phone, windowWidth: 951))
        // An iPad: its size class decides. Full screen or half of Split View is regular: the sidebar. Slide Over or a
        // third of Split View is compact: the tab bar, as on an iPhone (HIG: Layout).
        XCTAssertTrue(FoldLayout.usesTabletShell(idiom: .pad, windowWidth: 1180, sizeClass: .regular))
        XCTAssertTrue(FoldLayout.usesTabletShell(idiom: .pad, windowWidth: 694, sizeClass: .regular))
        XCTAssertFalse(FoldLayout.usesTabletShell(idiom: .pad, windowWidth: 320, sizeClass: .compact))
        XCTAssertFalse(FoldLayout.usesTabletShell(idiom: .pad, windowWidth: 507, sizeClass: .compact))
        // An iPhone is compact even open: the Duo's width still decides there.
        XCTAssertTrue(FoldLayout.usesTabletShell(idiom: .phone, windowWidth: 951, sizeClass: .compact))
    }

    func testTheFoldIsTheMiddleOfTheOpenDuoOnly() {
        XCTAssertEqual(FoldLayout.foldOffset(idiom: .phone, windowWidth: 951), 476)
        XCTAssertNil(FoldLayout.foldOffset(idiom: .phone, windowWidth: 466))
        // An iPad has no hinge, however wide.
        XCTAssertNil(FoldLayout.foldOffset(idiom: .pad, windowWidth: 1180))
    }

    func testABarsLeadingGroupEndsBeforeTheFold() {
        // A title bar's leading group starting 12 pt from the left edge, fold at 476: 476 - 12 - 8.
        let group = CGRect(x: 12, y: 0, width: 700, height: 60)
        XCTAssertEqual(FoldLayout.roomBeforeFold(fold: 476, frame: group, rightToLeft: false, gap: 8), 456)
        // In Arabic the group starts at the right edge: 12 pt in from it, the same room.
        let arabic = CGRect(x: 952 - 12 - 700, y: 0, width: 700, height: 60)
        XCTAssertEqual(FoldLayout.roomBeforeFold(fold: 476, frame: arabic, rightToLeft: true, gap: 8), 456)
        // No fold: no limit. A group that starts after the fold: no limit either.
        XCTAssertNil(FoldLayout.roomBeforeFold(fold: nil, frame: group, rightToLeft: false, gap: 8))
        XCTAssertNil(FoldLayout.roomBeforeFold(fold: 476, frame: CGRect(x: 500, y: 0, width: 100, height: 60),
                                               rightToLeft: false, gap: 8))
    }

    func testABarInOneHalfKeepsItsMargins() {
        XCTAssertEqual(FoldLayout.halfWidth(fold: 476, margin: 12), 452)
        XCTAssertNil(FoldLayout.halfWidth(fold: nil, margin: 12))
    }
}
