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
        XCTAssertEqual(InkToast.hold(hasAction: true), 10)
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

    // MARK: Group 3, batch B

    func testTheContextBarDrawsItsFillAndEdge() throws {
        for theme in Tokens.Theme.allCases {
            let bar = InkContextBar(systemImage: "eye", message: "Read-only. Shared by Sara.").frame(width: 360)
            let image = try Pixels(bar, theme: theme)
            try image.assert(x: 4, y: 4, is: ContextBarTokens.fill(theme.colors), "fill, \(theme.rawValue)")
            try image.assert(x: 4, y: image.height - 0.75, is: ContextBarTokens.edge(theme.colors), "edge, \(theme.rawValue)")
        }
    }

    func testTheEmptyDrawingUsesItsDots() throws {
        for theme in Tokens.Theme.allCases {
            let image = try Pixels(InkEmptyDrawing().frame(width: 96, height: 72).environment(\.inkReduceMotion, true), theme: theme)
            try image.assert(x: 6, y: 6, is: EmptyStateTokens.dots(theme.colors), "dot, \(theme.rawValue)")
            try image.assertClear(x: 12, y: 6, "between the dots, \(theme.rawValue)")
        }
    }

    func testTheReminderCardDrawsItsContainerAndEdge() throws {
        for theme in Tokens.Theme.allCases {
            let card = InkReminderCard(when: "Today 16:00", task: "Hand in the lab report", source: "Week plan, line 12", reminderWord: "Reminder",
                                       doneLabel: Text("Done"), laterLabel: Text("Later"), onOpen: {}, onDone: {}, onDismiss: {}) {
                Button("In an hour") {}
            }
            .frame(width: 360)
            let image = try Pixels(card, theme: theme)
            try image.assert(x: 180, y: 3, is: ReminderCardTokens.container(theme.colors), "container, \(theme.rawValue)")
            try image.assert(x: 180, y: 0.5, is: ReminderCardTokens.edge(theme.colors), "edge, \(theme.rawValue)")
        }
    }

    func testEverySyncStateHasItsIconAndTheCardItsTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkSyncStatus.icon(.synced, c).color, SyncStatusTokens.syncedIcon(c))
            XCTAssertEqual(InkSyncStatus.icon(.syncing, c).color, SyncStatusTokens.syncingIcon(c))
            XCTAssertEqual(InkSyncStatus.icon(.offline, c).color, SyncStatusTokens.offlineIcon(c))
            XCTAssertEqual(InkSyncStatus.icon(.attention, c).color, SyncStatusTokens.attentionIcon(c))
            let card = InkSyncStatus(.attention, title: Text("Sync"), label: Text("Needs attention"), detail: Text("Sync stopped a day ago")) {}
                .frame(width: 260)
            let image = try Pixels(card, theme: theme)
            try image.assert(x: 5, y: image.height / 2, is: SyncStatusTokens.container(c), "container, \(theme.rawValue)")
            try image.assert(x: 130, y: 0.5, is: SyncStatusTokens.edge(c), "edge, \(theme.rawValue)")
        }
        // Words and an icon for every state, never color alone.
        let icons = Set([InkSyncStatus.Status.synced, .syncing, .offline, .attention, .indexing(0.5)].map { InkSyncStatus.icon($0, Tokens.Theme.light.colors).systemImage })
        XCTAssertEqual(icons.count, 5)
    }

    func testTheTipBubblePointsAtItsTool() throws {
        for theme in Tokens.Theme.allCases {
            let tip = InkTip(Text("Tip"), message: Text("Tap with two fingers to undo."), gotItLabel: Text("Got it"), closeLabel: Text("Close"),
                             onGotIt: {}, onClose: {})
                .frame(width: 300)
            let image = try Pixels(tip, theme: theme)
            let a = InkTipShape.arrow
            try image.assert(x: 150, y: a - 2, is: TipTokens.container(theme.colors), "pointer, \(theme.rawValue)")
            try image.assertClear(x: 20, y: a - 2, "beside the pointer, \(theme.rawValue)")
            try image.assert(x: 20, y: a + 4, is: TipTokens.container(theme.colors), "bubble, \(theme.rawValue)")
        }
        // Moved toward a tool at the leading end, and mirrored in Arabic.
        let tip = InkTip(Text("Tip"), message: Text("Tap with two fingers to undo."), gotItLabel: Text("Got it"), closeLabel: Text("Close"),
                         pointerAt: 40, onGotIt: {}, onClose: {}).frame(width: 300)
        let a = InkTipShape.arrow
        try Pixels(tip, theme: .light).assert(x: 40, y: a - 2, is: TipTokens.container(Tokens.Theme.light.colors), "pointer at 40")
        try Pixels(tip, theme: .light).assertClear(x: 150, y: a - 2, "no pointer in the middle")
        try Pixels(tip, theme: .light, rightToLeft: true).assert(x: 260, y: a - 2, is: TipTokens.container(Tokens.Theme.light.colors), "pointer at 40, Arabic")
    }

    /// The pointer is a full `arrow` tall above the bubble's top edge, wherever the image starts.
    func testThePointerIsItsFullHeight() throws {
        let tip = InkTip(Text("Tip"), message: Text("Tap with two fingers to undo."), gotItLabel: Text("Got it"), closeLabel: Text("Close"),
                         onGotIt: {}, onClose: {}).frame(width: 300)
        let image = try Pixels(tip, theme: .light)
        func firstDrawn(x: CGFloat) -> CGFloat? {
            stride(from: CGFloat(0.25), to: 30, by: 0.5).first { image.rgba(x: x, y: $0)[3] > 0 }
        }
        let tipTop = try XCTUnwrap(firstDrawn(x: 150)), bodyTop = try XCTUnwrap(firstDrawn(x: 40))
        XCTAssertEqual(tipTop, 0.25, accuracy: 0.5, "the pointer is cut off at the top")
        XCTAssertEqual(bodyTop - tipTop, InkTipShape.arrow, accuracy: 1, "pointer height")
    }

    /// Nothing of the tip's content reaches into the pointer's band (the close button used to, at iOS text sizes).
    func testNothingDrawsBesideThePointer() throws {
        for size in [DynamicTypeSize.large, .xxxLarge] {
            let tip = InkTip(Text("Tip"), message: Text("Tap with two fingers to undo."), gotItLabel: Text("Got it"),
                             turnOffLabel: Text("Turn off tips"), closeLabel: Text("Close"), onGotIt: {}, onTurnOff: {}, onClose: {})
                .frame(width: 300)
                .environment(\.dynamicTypeSize, size)
            let image = try Pixels(tip, theme: .light)
            for x in stride(from: CGFloat(4), to: 296, by: 8) where abs(x - 150) > 12 {
                try image.assertClear(x: x, y: InkTipShape.arrow - 2, "x \(x), \(size)")
            }
        }
    }
}
