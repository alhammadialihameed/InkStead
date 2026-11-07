// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// Flow 11 on the iPad: the writing hand and where the editor puts what
/// opens beside it, the palm's hand guess, contextual tips (one per app
/// open, never twice, reset), the first notebook's hint, the indexing line
/// and the new settings in search.
@MainActor
final class OnboardingFlow11Tests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "flow11.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Writing hand

    func testWritingHandIsKeptAndCanBeUnset() {
        let defaults = freshDefaults()
        let setting = WritingHandSetting(defaults: defaults)
        XCTAssertNil(setting.hand, "not set until someone picks")
        setting.set(.left)
        XCTAssertEqual(defaults.string(forKey: WritingHandSetting.key), "left")
        XCTAssertEqual(WritingHandSetting(defaults: defaults).hand, .left)
        setting.set(nil)
        XCTAssertNil(defaults.object(forKey: WritingHandSetting.key))
        XCTAssertNil(WritingHandSetting(defaults: defaults).hand)
    }

    func testThePanelGoesToThePhysicalSideAwayFromTheHand() {
        // Left to right: a right hand (and no choice) keeps the panel on the left.
        XCTAssertFalse(HandLayout.panelOnRight(hand: nil, rightToLeft: false))
        XCTAssertFalse(HandLayout.panelOnRight(hand: .right, rightToLeft: false))
        XCTAssertTrue(HandLayout.panelOnRight(hand: .left, rightToLeft: false))
        XCTAssertTrue(HandLayout.panelTrails(hand: .left, rightToLeft: false))
        XCTAssertFalse(HandLayout.panelTrails(hand: .right, rightToLeft: false))
        // Arabic: the sides stay physical, so the layout order flips.
        XCTAssertTrue(HandLayout.panelOnRight(hand: .left, rightToLeft: true))
        XCTAssertFalse(HandLayout.panelTrails(hand: .left, rightToLeft: true), "the physical right is leading in Arabic")
        XCTAssertFalse(HandLayout.panelOnRight(hand: .right, rightToLeft: true))
        XCTAssertTrue(HandLayout.panelTrails(hand: .right, rightToLeft: true))
        // Not chosen: the leading side, as before the setting.
        XCTAssertFalse(HandLayout.panelTrails(hand: nil, rightToLeft: true))
        XCTAssertEqual(HandLayout.panelEdge(hand: .left, rightToLeft: false), .trailing)
    }

    func testThePenBoxMovesAwayFromALeftHand() {
        XCTAssertEqual(HandLayout.penBoxAlignment(hand: nil, rightToLeft: false), .center)
        XCTAssertEqual(HandLayout.penBoxAlignment(hand: .right, rightToLeft: false), .center)
        XCTAssertEqual(HandLayout.penBoxAlignment(hand: .left, rightToLeft: false), .trailing)
        XCTAssertEqual(HandLayout.penBoxAlignment(hand: .left, rightToLeft: true), .leading)
    }

    func testThePalmSaysWhichHandWrites() {
        XCTAssertEqual(HandGuess.side(penX: 300, palmX: 380), .right)
        XCTAssertEqual(HandGuess.side(penX: 300, palmX: 200), .left)
        XCTAssertNil(HandGuess.side(penX: 300, palmX: 305), "a palm under the pen says nothing")
    }

    // MARK: Tips

    func testOneTipPerAppOpen() {
        let tips = Tips(defaults: freshDefaults())
        XCTAssertTrue(tips.isEnabled, "tips are on by default")
        XCTAssertTrue(tips.show(.twoFingerUndo))
        tips.dismiss()
        XCTAssertFalse(tips.show(.lasso), "a second tip waits for the next app open")
        tips.appOpened()
        XCTAssertTrue(tips.show(.lasso))
    }

    func testASeenTipNeverComesBack() {
        let defaults = freshDefaults()
        let tips = Tips(defaults: defaults)
        XCTAssertTrue(tips.show(.lasso))
        tips.dismiss()
        tips.appOpened()
        XCTAssertFalse(tips.show(.lasso))
        // Also after the app starts again.
        let later = Tips(defaults: defaults)
        XCTAssertEqual(later.seen, [.lasso])
        XCTAssertFalse(later.show(.lasso))
        XCTAssertTrue(later.show(.twoFingerUndo))
    }

    func testResetBringsTipsBackAndOffShowsNone() {
        let defaults = freshDefaults()
        let tips = Tips(defaults: defaults)
        tips.show(.lasso)
        tips.reset()
        XCTAssertTrue(tips.seen.isEmpty)
        XCTAssertNil(tips.current)
        XCTAssertTrue(tips.show(.lasso), "reset also frees this app open's tip")
        tips.turnOff()
        XCTAssertNil(tips.current)
        XCTAssertFalse(Tips(defaults: defaults).isEnabled)
        tips.appOpened()
        XCTAssertFalse(tips.show(.twoFingerUndo), "no tips while they are off")
    }

    func testDoingTheGestureClosesTheTipWithALine() {
        let tips = Tips(defaults: freshDefaults())
        tips.show(.twoFingerUndo)
        tips.done(.lasso, message: "wrong tip")
        XCTAssertEqual(tips.current, .twoFingerUndo, "only the tip that is up")
        tips.done(.twoFingerUndo, message: "Undone")
        XCTAssertNil(tips.current)
        XCTAssertEqual(tips.confirmation, "Undone")
    }

    // MARK: First notebook, indexing

    func testOnlyTheFirstNotebookGetsTheHint() {
        let defaults = freshDefaults()
        XCTAssertTrue(FirstNotebook.claim(defaults: defaults))
        XCTAssertFalse(FirstNotebook.claim(defaults: defaults))
        let off = freshDefaults()
        off.set(false, forKey: Tips.enabledKey)
        XCTAssertFalse(FirstNotebook.claim(defaults: off), "tips off: no hint")
    }

    func testIndexingShowsItsPercentageOnlyWhenTheTotalIsKnown() {
        XCTAssertEqual(IndexingHint.label(IndexState(indexed: 0, total: 0, ready: false)), L10n.tr("Indexing"))
        XCTAssertTrue(IndexingHint.label(IndexState(indexed: 13, total: 50, ready: false)).contains("26"))
        let defaults = freshDefaults()
        XCTAssertTrue(IndexingHint.claim(defaults: defaults))
        XCTAssertFalse(IndexingHint.claim(defaults: defaults), "the line shows once")
    }

    func testSearchFindsTheNewSettings() {
        // In whatever language the test host runs.
        XCTAssertEqual(SettingsSearch.hits(L10n.tr("Writing hand")).first?.entry.target, .row("settings.hand"))
        XCTAssertEqual(SettingsSearch.hits(L10n.tr("Show tips")).first?.entry.target, .row("settings.tips"))
        XCTAssertEqual(SettingsSearch.hits(AO.tr("Show tips again")).first?.entry.target, .row("settings.resetTips"))
        XCTAssertTrue(SettingsSearch.index.contains { $0.target == .row("settings.hand") && $0.group == .pen })
    }
}
