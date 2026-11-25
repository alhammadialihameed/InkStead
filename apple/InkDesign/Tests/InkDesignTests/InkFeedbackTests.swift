// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign

/// Group 3 Feedback: each part draws its element token in all six themes.
@MainActor
final class InkFeedbackTests: XCTestCase {
    func testEveryBadgeKindDrawsItsFill() throws {
        for theme in Tokens.Theme.allCases {
            for kind in [InkBadge.Kind.count, .neutral, .new, .warning] {
                let image = try Pixels(InkBadge(Text(verbatim: "12"), kind: kind), theme: theme)
                // Inside the capsule, before the text.
                try image.assert(x: 4, y: image.height / 2, is: InkBadge.colors(kind, theme.colors).fill, "badge \(kind), \(theme.rawValue)")
            }
        }
    }

    func testEveryBannerKindDrawsItsContainerAndEdge() throws {
        for theme in Tokens.Theme.allCases {
            for kind in [InkBanner.Kind.danger, .warning, .success, .quiet] {
                let banner = InkBanner(kind, title: "Sync has stopped", message: "Your notes stay on this device.").frame(width: 360)
                let image = try Pixels(banner, theme: theme)
                let state = "\(kind), \(theme.rawValue)"
                try image.assert(x: 4, y: 4, is: InkBanner.look(kind, theme.colors).container, "container, \(state)")
                try image.assert(x: 4, y: image.height - 0.5, is: BannerTokens.edge(theme.colors), "edge, \(state)")
            }
        }
    }

    func testTheBannerAnnouncesItsKindTitleAndMessage() {
        XCTAssertEqual(InkAnnounce.text(["Error", "Couldn’t open Lab 4.pdf", nil, "The file is damaged."]),
                       "Error. Couldn’t open Lab 4.pdf. The file is damaged.")
        XCTAssertEqual(InkAnnounce.text(["Moved 3 items to the trash."]), "Moved 3 items to the trash.")
    }

    func testTheToastIsInvertedAndHoldsLongerWithAnAction() throws {
        for theme in Tokens.Theme.allCases {
            let image = try Pixels(InkToast("Copied to the clipboard."), theme: theme)
            try image.assert(x: image.width / 2, y: 3, is: ToastTokens.container(theme.colors), "toast, \(theme.rawValue)")
        }
        XCTAssertEqual(InkToast.hold(hasAction: false), 4)
        XCTAssertEqual(InkToast.hold(hasAction: true), 6)
        XCTAssertEqual(InkToast.backGestureHold, 1.5)
    }

    func testTheProgressBarDrawsTrackAndFill() throws {
        #if os(iOS)
        throw XCTSkip("On iOS the bar is a UIProgressView, which ImageRenderer can't draw; the gallery UI test reads it")
        #endif
        for theme in Tokens.Theme.allCases {
            let image = try Pixels(InkProgressBar(value: 0.5).frame(width: 200, height: 6), theme: theme)
            try image.assert(x: 50, y: 3, is: ProgressTokens.fill(theme.colors), "fill, \(theme.rawValue)")
            try image.assert(x: 150, y: 3, is: ProgressTokens.track(theme.colors), "track, \(theme.rawValue)")
        }
    }

    func testTheStatTileDrawsItsFillInAndOutOfASheet() throws {
        for theme in Tokens.Theme.allCases {
            for inSheet in [false, true] {
                let image = try Pixels(InkStatTile(Text("Streak"), number: Text(verbatim: "12"), inSheet: inSheet).frame(width: 160), theme: theme)
                let fill = inSheet ? StatTileTokens.fillInSheet(theme.colors) : StatTileTokens.fill(theme.colors)
                let state = "\(inSheet ? "in a sheet" : "on the screen"), \(theme.rawValue)"
                try image.assert(x: 80, y: 5, is: fill, "fill, \(state)")
                try image.assert(x: 80, y: 0.5, is: StatTileTokens.edge(theme.colors), "edge, \(state)")
            }
        }
    }

    func testEveryStepMarkUsesItsTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            try Pixels(InkStepMark(number: 1, state: .done), theme: theme).assert(x: 13, y: 4, is: NumberedStepsTokens.doneFill(c), "done, \(theme.rawValue)")
            try Pixels(InkStepMark(number: 2, state: .current), theme: theme).assert(x: 13, y: 1, is: NumberedStepsTokens.currentEdge(c), "current, \(theme.rawValue)")
            try Pixels(InkStepMark(number: 3, state: .todo), theme: theme).assertClear(x: 13, y: 4, "todo inside, \(theme.rawValue)")
        }
    }
}
