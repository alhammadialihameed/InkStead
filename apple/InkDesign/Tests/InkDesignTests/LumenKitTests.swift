// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// The Lumen kit: its motion rules, the toast stack's queue, and the colors each piece draws.
@MainActor
final class LumenKitTests: XCTestCase {
    // MARK: Motion rules

    func testTheModeFollowsEInkBeforeReduceMotion() {
        XCTAssertEqual(LumenMotionMode(reduced: false, eink: false), .full)
        XCTAssertEqual(LumenMotionMode(reduced: true, eink: false), .reduced)
        XCTAssertEqual(LumenMotionMode(reduced: true, eink: true), .off)
        XCTAssertEqual(LumenMotionMode(reduced: false, eink: true), .off)
    }

    func testEveryMotionFadesWithReduceMotionAndStopsInEInk() {
        for token in [LumenMotion.countRoll, LumenMotion.pageRoll, LumenMotion.textSwap, LumenMotion.reveal,
                      LumenMotion.strike, LumenMotion.selection] {
            XCTAssertNotNil(LumenMotion.animation(token, .full))
            XCTAssertNotNil(LumenMotion.animation(token, .reduced))
            XCTAssertNil(LumenMotion.animation(token, .off))
        }
        // The breathe loop holds still with Reduce Motion.
        XCTAssertNil(LumenMotion.animation(LumenMotion.breathe, .reduced))
        XCTAssertNil(LumenMotion.animation(LumenMotion.breathe, .off))
        XCTAssertNotNil(LumenMotion.animation(LumenMotion.breathe, .full))
    }

    func testThePageNumberRollsWithThePagingAndMirrorsInArabic() {
        XCTAssertFalse(LumenMotion.pageRollCountsDown(forward: true, rightToLeft: false))
        XCTAssertTrue(LumenMotion.pageRollCountsDown(forward: false, rightToLeft: false))
        XCTAssertTrue(LumenMotion.pageRollCountsDown(forward: true, rightToLeft: true))
        XCTAssertFalse(LumenMotion.pageRollCountsDown(forward: false, rightToLeft: true))
        // quick: 180 ms.
        guard case .spring(let spring) = LumenMotion.pageRoll.named else { return XCTFail("quick is a spring") }
        XCTAssertEqual(spring.response, 0.18)
    }

    func testOnlyTheFirstSixItemsStagger() {
        XCTAssertEqual(LumenMotion.staggerDelay(0, .full), 0)
        XCTAssertEqual(LumenMotion.staggerDelay(1, .full), Tokens.Motion.stagger, accuracy: 1e-9)
        XCTAssertEqual(LumenMotion.staggerDelay(5, .full), 5 * Tokens.Motion.stagger, accuracy: 1e-9)
        XCTAssertEqual(LumenMotion.staggerDelay(6, .full), LumenMotion.staggerDelay(5, .full))
        XCTAssertEqual(LumenMotion.staggerDelay(40, .full), LumenMotion.staggerDelay(5, .full))
        XCTAssertEqual(LumenMotion.staggerDelay(3, .reduced), 0)
        XCTAssertEqual(LumenMotion.staggerDelay(3, .off), 0)
    }

    func testTheRevealBlursOnlyWithFullMotion() {
        XCTAssertEqual(LumenMotion.revealBlur(revealed: false, .full), LumenMotion.revealBlur)
        XCTAssertEqual(LumenMotion.revealBlur(revealed: true, .full), 0)
        XCTAssertEqual(LumenMotion.revealBlur(revealed: false, .reduced), 0)
        XCTAssertEqual(LumenMotion.revealBlur(revealed: false, .off), 0)
    }

    func testTheStrikeStartsWhereReadingStarts() {
        XCTAssertEqual(LumenMotion.strikeAnchor(rightToLeft: false).x, 0)
        XCTAssertEqual(LumenMotion.strikeAnchor(rightToLeft: true).x, 1)
    }

    func testTheGlowBreathesOnlyWhileLiveWithFullMotion() {
        let period = Tokens.Motion.breathePeriod
        XCTAssertEqual(LumenMotion.breatheLevel(at: 0, isLive: true, .full), 0.55, accuracy: 1e-9)
        XCTAssertEqual(LumenMotion.breatheLevel(at: period, isLive: true, .full), 0.85, accuracy: 1e-9)
        XCTAssertEqual(LumenMotion.breatheLevel(at: period * 2, isLive: true, .full), 0.55, accuracy: 1e-9)
        for time in stride(from: 0.0, to: period * 2, by: 0.1) {
            XCTAssertTrue(LumenMotion.breatheRange.contains(LumenMotion.breatheLevel(at: time, isLive: true, .full)))
        }
        for (live, mode) in [(false, LumenMotionMode.full), (true, .reduced), (true, .off)] {
            XCTAssertEqual(LumenMotion.breatheLevel(at: period / 3, isLive: live, mode), LumenMotion.breatheStill)
        }
        XCTAssertEqual(LumenMotion.breatheStill, 0.7, accuracy: 1e-9)
    }

    func testTheToastRisesIn320Milliseconds() {
        XCTAssertEqual(Tokens.Motion.toastRise, 0.32)
        XCTAssertNotNil(LumenMotion.toastAnimation(.full))
        XCTAssertNotNil(LumenMotion.toastAnimation(.reduced))
        XCTAssertNil(LumenMotion.toastAnimation(.off))
        XCTAssertEqual(LumenMotion.toastStepBack.height, -10)
        XCTAssertEqual(LumenMotion.toastStepBackScale, 0.94)
    }

    // MARK: Toast stack

    func testTheStackHoldsTwoAndOnlyTheFrontOneActs() {
        let queue = LumenToastQueue()
        var undone: [Int] = []
        let first = queue.show("Deleted page 1.", actionLabel: Text(verbatim: "Undo")) { undone.append(1) }
        let second = queue.show("Deleted page 2.", actionLabel: Text(verbatim: "Undo")) { undone.append(2) }
        XCTAssertEqual(queue.toasts.map(\.id), [first, second])
        let third = queue.show("Deleted page 3.", actionLabel: Text(verbatim: "Undo")) { undone.append(3) }
        XCTAssertEqual(queue.toasts.map(\.id), [second, third], "a third replaces the one behind")
        queue.perform(second)
        XCTAssertEqual(undone, [], "the toast behind can't be used")
        queue.dismiss(second)
        XCTAssertEqual(queue.toasts.count, 2)
        queue.perform(third)
        XCTAssertEqual(undone, [3])
        XCTAssertTrue(queue.toasts.isEmpty, "the front toast leaves with the one behind it")
        XCTAssertEqual(LumenToastQueue.depth, 2)
        XCTAssertEqual(LumenToastQueue.hold(hasAction: false), 4)
        XCTAssertEqual(LumenToastQueue.hold(hasAction: true), 10)
        for hasAction in [false, true] {
            XCTAssertEqual(LumenToastQueue.hold(hasAction: hasAction), InkToast.hold(hasAction: hasAction), "as long as an InkToast")
        }
    }

    func testTheToastDrawsItsCapsule() throws {
        for theme in Tokens.Theme.allCases {
            let queue = LumenToastQueue()
            queue.show("Deleted page 12.", actionLabel: Text(verbatim: "Undo")) {}
            let toast = try XCTUnwrap(queue.front)
            let image = try Pixels(LumenToast(toast) {}, theme: theme)
            try image.assert(x: image.width / 2, y: 2, is: ToastStackTokens.container(theme.colors), "capsule, \(theme.rawValue)")
        }
        XCTAssertEqual(ToastStackTokens.action(Tokens.light), Tokens.light.accentInverse)
    }

    // MARK: Glass, glow, surfaces, pill

    func testGlassGivesWayLikeTheToolTray() {
        for reduce in [false, true] {
            for contrast in [false, true] {
                for eink in [false, true] {
                    XCTAssertEqual(LumenGlass.isSolid(reduceTransparency: reduce, increasedContrast: contrast, eink: eink),
                                   InkToolTray<EmptyView>.solid(reduceTransparency: reduce, increasedContrast: contrast, eink: eink))
                }
            }
        }
        XCTAssertTrue(LumenGlass.isSolid(reduceTransparency: false, increasedContrast: false, eink: true))
    }

    func testTheGlowHidesWithMoreContrastAndInEInk() {
        XCTAssertTrue(LumenGlow.isShown(increasedContrast: false, differentiateWithoutColor: false, eink: false))
        XCTAssertFalse(LumenGlow.isShown(increasedContrast: true, differentiateWithoutColor: false, eink: false))
        XCTAssertFalse(LumenGlow.isShown(increasedContrast: false, differentiateWithoutColor: true, eink: false))
        XCTAssertFalse(LumenGlow.isShown(increasedContrast: false, differentiateWithoutColor: false, eink: true))
    }

    func testWideTodayLightFadesBeforeThePageNumber() throws {
        let surface = GlowTokens.card(Tokens.light)
        let glow = LumenGlow(leadingLight: true).frame(width: 800, height: 180).background(surface)
        let image = try Pixels(glow, theme: .light)
        try image.assertNot(x: 136, y: 81, is: surface, "light behind Continue")
        try image.assert(x: 640, y: 81, is: surface, "plain card behind the page number")
    }

    func testTheGlowCardInEInkIsTheCardAlone() throws {
        let card = LumenGlowCard { Text(verbatim: "Today") }.frame(width: 240, height: 120)
        let image = try Pixels(card, theme: .eink)
        try image.assert(x: 8, y: image.height / 2, is: GlowTokens.card(Tokens.eink), "card padding, no light")
    }

    func testCardsCastAShadowOnlyInTheLightThemes() {
        XCTAssertTrue(LumenSurface.showsShadow(dark: false, increasedContrast: false, eink: false))
        XCTAssertFalse(LumenSurface.showsShadow(dark: true, increasedContrast: false, eink: false))
        XCTAssertFalse(LumenSurface.showsShadow(dark: false, increasedContrast: true, eink: false))
        XCTAssertFalse(LumenSurface.showsShadow(dark: false, increasedContrast: false, eink: true))
        XCTAssertTrue(LumenSurface.showsEdge(increasedContrast: false, eink: true))
        XCTAssertEqual(LumenCanvas.grouped.color(Tokens.light), Tokens.light.surfaceGrouped)
        XCTAssertEqual(LumenCanvas.plain.color(Tokens.light), Tokens.light.surface)
    }

    func testTheSelectionPillHasItsFillAndEdge() throws {
        for theme in Tokens.Theme.allCases {
            let pill = LumenSelectionPill(in: RoundedRectangle(cornerRadius: 12)).frame(width: 120, height: 44)
            let image = try Pixels(pill, theme: theme)
            try image.assert(x: 60, y: 22, is: SelectionPillTokens.fill(theme.colors), "fill, \(theme.rawValue)")
            try image.assert(x: 60, y: 0.5, is: SelectionPillTokens.edge(theme.colors), "edge, \(theme.rawValue)")
        }
    }
}
