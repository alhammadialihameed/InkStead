// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import InkDesign
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class InkCheckboxTests: XCTestCase {
    private let metrics = InkCheckboxMetrics.self

    func testEveryStateDrawsItsElementTokensInEveryTheme() throws {
        for theme in Tokens.Theme.allCases {
            for (on, enabled) in [(false, true), (true, true), (false, false), (true, false)] {
                let look = InkCheckboxLook.of(on: on, enabled: enabled, theme.colors)
                let image = try Pixels(InkCheckboxBox(on: on, enabled: enabled), theme: theme)
                let state = "\(theme.rawValue), \(on ? "done" : "not done")\(enabled ? "" : ", disabled")"
                if let edge = look.edge {
                    try image.assert(x: metrics.box / 2, y: 0.5, is: edge, "edge, \(state)")
                    try image.assertClear(x: metrics.box / 2, y: metrics.box / 2, "empty box, \(state)")
                }
                if let box = look.box {
                    // Just inside the corner, away from the check.
                    try image.assert(x: metrics.box - 4, y: metrics.box - 4, is: box, "box, \(state)")
                }
            }
        }
    }

    func testTheCheckIsTheCheckToken() throws {
        for theme in Tokens.Theme.allCases {
            let look = InkCheckboxLook.of(on: true, enabled: true, theme.colors)
            let image = try Pixels(InkCheckboxBox(on: true), theme: theme)
            // The bottom of the check: 38 % across, 82 % down, inside the 5 pt padding.
            let inner = metrics.box - 10
            try image.assert(x: 5 + inner * 0.38, y: 5 + inner * 0.82 - 0.5, is: try XCTUnwrap(look.check), "check, \(theme.rawValue)")
        }
    }

    func testDoneLabelIsMutedAndDisabledUsesTheDisabledTokens() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkCheckboxLook.of(on: true, enabled: true, c).label, CheckboxTokens.labelDone(c))
            XCTAssertEqual(InkCheckboxLook.of(on: false, enabled: true, c).label, CheckboxTokens.label(c))
            XCTAssertEqual(InkCheckboxLook.of(on: true, enabled: false, c).check, CheckboxTokens.checkDisabled(c))
        }
    }
}

@MainActor
final class InkSegmentedControlTests: XCTestCase {
    func testTheChosenSegmentIsTheThumbWithItsEdgeInEveryTheme() throws {
        for theme in Tokens.Theme.allCases {
            for enabled in [true, false] {
                let chosen = InkSegmentLook.of(chosen: true, enabled: enabled, theme.colors)
                let image = try Pixels(InkSegmentBody(content: Text("Pages"), chosen: true, enabled: enabled).frame(width: 120), theme: theme)
                let state = "\(theme.rawValue)\(enabled ? "" : ", disabled")"
                try image.assert(x: 60, y: 0.5, is: try XCTUnwrap(chosen.edge), "edge, \(state)")
                try image.assert(x: 12, y: image.height / 2, is: try XCTUnwrap(chosen.thumb), "thumb, \(state)")
                let other = try Pixels(InkSegmentBody(content: Text("Outline"), chosen: false, enabled: enabled).frame(width: 120), theme: theme)
                try other.assertClear(x: 12, y: other.height / 2, "no thumb, \(state)")
            }
        }
    }

    func testTheTrackIsTheTrackToken() throws {
        for theme in Tokens.Theme.allCases {
            let control = InkSegmentedControl(Text("Panel"), selection: .constant(0), segments: [InkSegment(0, Text("A")), InkSegment(1, Text("B"))])
                .frame(width: 200)
            let image = try Pixels(control, theme: theme)
            // Under the second, not chosen segment, beside its label.
            try image.assert(x: 112, y: image.height / 2, is: SegmentedControlTokens.track(theme.colors), "track, \(theme.rawValue)")
        }
    }

    func testLabelsAreMutedChosenIsOnSurface() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkSegmentLook.of(chosen: true, enabled: true, c).label, SegmentedControlTokens.labelSelected(c))
            XCTAssertEqual(InkSegmentLook.of(chosen: false, enabled: true, c).label, SegmentedControlTokens.label(c))
            XCTAssertEqual(InkSegmentLook.of(chosen: false, enabled: false, c).label, SegmentedControlTokens.labelDisabled(c))
        }
    }
}

final class InkSliderTests: XCTestCase {
    func testValuesSnapToTheRangeAndTheStops() {
        XCTAssertEqual(inkSliderSnap(105, in: 70...97, step: 1), 97)
        XCTAssertEqual(inkSliderSnap(50, in: 70...97, step: 1), 70)
        XCTAssertEqual(inkSliderSnap(88.4, in: 70...97, step: 1), 88)
        XCTAssertEqual(inkSliderSnap(0.33, in: 0...1, step: 0.25), 0.25)
        XCTAssertEqual(inkSliderSnap(0.33, in: 0...1, step: nil), 0.33)
    }

    func testDisabledUsesTheDisabledTokens() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkSliderLook.of(enabled: true, c), InkSliderLook(fill: SliderTokens.fill(c), track: SliderTokens.track(c), thumb: SliderTokens.thumb(c), thumbEdge: SliderTokens.thumbEdge(c)))
            let disabled = InkSliderLook.of(enabled: false, c)
            XCTAssertEqual(disabled.fill, SliderTokens.fillDisabled(c))
            XCTAssertEqual(disabled.track, SliderTokens.trackDisabled(c))
            XCTAssertEqual(disabled.thumbEdge, SliderTokens.thumbEdgeDisabled(c))
        }
    }

    #if os(iOS)
    /// Android's device run caught onValueEnd reporting the value before the last change: drag to X, let go, onValueEnd(X).
    @MainActor
    func testLettingGoHandsOnTheFinalValue() {
        let (slider, coordinator, log) = Self.slider(eink: false)
        for x: Float in [80, 85, 91] {
            slider.value = x
            coordinator.changed(slider)
        }
        // The last change arrives together with the lift.
        slider.value = 93
        coordinator.ended(slider)
        XCTAssertEqual(log.ends, [93])
        XCTAssertEqual(log.values, [80, 85, 91, 93])
        XCTAssertEqual(log.bound, 93)
    }

    @MainActor
    func testInEInkModeOnValueComesOnlyWhenTheFingerLifts() {
        let (slider, coordinator, log) = Self.slider(eink: true)
        slider.value = 80
        coordinator.changed(slider)
        slider.value = 88
        coordinator.changed(slider)
        XCTAssertEqual(log.values, [])
        coordinator.ended(slider)
        XCTAssertEqual(log.values, [88])
        XCTAssertEqual(log.ends, [88])
    }

    @MainActor
    func testStopsSnapWhileDragging() {
        let (slider, coordinator, log) = Self.slider(eink: false)
        slider.value = 84.6
        coordinator.changed(slider)
        XCTAssertEqual(slider.value, 85)
        coordinator.ended(slider)
        XCTAssertEqual(log.ends, [85])
    }

    @MainActor
    func testTheThumbIsTheThumbTokenWithItsEdge() throws {
        for theme in Tokens.Theme.allCases {
            for enabled in [true, false] {
                let look = InkSliderLook.of(enabled: enabled, theme.colors)
                let image = InkSliderCoordinator.thumb(look, size: InkSliderMetrics.thumb)
                XCTAssertEqual(image.size.width, InkSliderMetrics.thumb)
                let middle = try Self.rgba(image, x: InkSliderMetrics.thumb / 2, y: InkSliderMetrics.thumb / 2)
                let edge = try Self.rgba(image, x: InkSliderMetrics.thumb / 2, y: InkSliderMetrics.thumbEdge / 2 + 0.25)
                XCTAssertTrue(Self.close(middle, try Self.srgb(look.thumb)), "thumb, \(theme.rawValue): \(middle)")
                XCTAssertTrue(Self.close(edge, try Self.srgb(look.thumbEdge)), "edge, \(theme.rawValue), enabled \(enabled): \(edge)")
                let held = InkSliderCoordinator.thumb(look, size: InkSliderMetrics.thumb * InkSliderMetrics.heldGrowth)
                // Rounded to whole device pixels.
                XCTAssertEqual(held.size.width, InkSliderMetrics.thumb * 1.12, accuracy: 1 / held.scale)
            }
        }
    }

    private final class Log {
        var values: [Double] = []
        var ends: [Double] = []
        var bound: Double = 90
    }

    @MainActor
    private static func slider(eink: Bool) -> (UISlider, InkSliderCoordinator, Log) {
        let slider = UISlider()
        slider.minimumValue = 70
        slider.maximumValue = 97
        slider.value = 90
        let log = Log()
        let coordinator = InkSliderCoordinator()
        coordinator.state = InkSliderCoordinator.State(
            range: 70...97, step: 1, eink: eink, animatesTaps: false,
            set: { log.bound = $0 }, get: { log.bound },
            onValue: { log.values.append($0) }, onValueEnd: { log.ends.append($0) }
        )
        return (slider, coordinator, log)
    }

    private static func rgba(_ image: UIImage, x: CGFloat, y: CGFloat) throws -> [Int] {
        let cg = try XCTUnwrap(image.cgImage)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var bytes = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: cg.width, height: cg.height, bitsPerComponent: 8,
                bytesPerRow: cg.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        }
        let i = (Int(y * image.scale) * cg.width + Int(x * image.scale)) * 4
        return (0..<4).map { Int(bytes[i + $0]) }
    }

    private static func srgb(_ color: Color) throws -> [Int] {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let cg = try XCTUnwrap(color.resolve(in: EnvironmentValues()).cgColor.converted(to: space, intent: .defaultIntent, options: nil))
        let c = try XCTUnwrap(cg.components)
        return [c[0], c[1], c[2], 1].map { Int(($0 * 255).rounded()) }
    }

    private static func close(_ a: [Int], _ b: [Int]) -> Bool {
        zip(a, b).allSatisfy { abs($0 - $1) <= 3 }
    }
    #endif
}

@MainActor
final class InkTabsStepperTextFieldTests: XCTestCase {
    func testTabsDrawWithTheTabsTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let look = InkSegmentLook.of(chosen: true, enabled: true, c, palette: .tabs)
            XCTAssertEqual(look.thumb, TabsTokens.thumb(c))
            XCTAssertEqual(look.edge, TabsTokens.edge(c))
            XCTAssertEqual(look.label, TabsTokens.labelSelected(c))
            XCTAssertEqual(InkSegmentLook.of(chosen: false, enabled: true, c, palette: .tabs).label, TabsTokens.label(c))
            let tabs = InkTabs(Text("Study"), selection: .constant(1), tabs: [InkSegment(0, Text("A")), InkSegment(1, Text("B"))])
                .frame(width: 200)
            let image = try Pixels(tabs, theme: theme)
            try image.assert(x: 12, y: image.height / 2, is: TabsTokens.track(c), "track, \(theme.rawValue)")
            try image.assert(x: 112, y: image.height / 2, is: TabsTokens.thumb(c), "thumb, \(theme.rawValue)")
        }
    }

    func testTheStepperUsesItsTokens() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkStepperLook.of(c), InkStepperLook(fill: StepperTokens.fill(c), divider: StepperTokens.divider(c), symbol: StepperTokens.symbol(c), symbolDisabled: StepperTokens.symbolDisabled(c)))
        }
        XCTAssertEqual(InkStepperMetrics.size(eink: false).height, 44)
        XCTAssertEqual(InkStepperMetrics.size(eink: true).height, 56)
    }

    func testTheFieldEdgeFollowsItsState() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let cases: [(InkTextFieldLook, Color, String)] = [
                (.of(enabled: true, focused: false, error: false, c), TextFieldTokens.edge(c), "rest"),
                (.of(enabled: true, focused: true, error: false, c), TextFieldTokens.focus(c), "focused"),
                (.of(enabled: true, focused: false, error: true, c), TextFieldTokens.error(c), "error"),
                (.of(enabled: false, focused: false, error: false, c), TextFieldTokens.disabled(c), "disabled"),
            ]
            for (look, edge, state) in cases {
                let image = try Pixels(InkTextFieldBox(look: look) { Text(verbatim: "") }.frame(width: 200), theme: theme)
                try image.assert(x: 100, y: 0.5, is: edge, "edge, \(theme.rawValue), \(state)")
                try image.assert(x: 100, y: image.height / 2, is: look.fill, "fill, \(theme.rawValue), \(state)")
            }
            XCTAssertEqual(InkTextFieldLook.of(enabled: true, focused: true, error: false, c).edgeWidth, 2)
            XCTAssertEqual(InkTextFieldLook.of(enabled: true, focused: false, error: false, c).edgeWidth, 1.5)
            XCTAssertEqual(InkTextFieldLook.of(enabled: true, focused: false, error: false, c).placeholder, TextFieldTokens.placeholder(c))
        }
    }

    func testPasswordStrengthUsesItsColors() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkPasswordStrengthBar.color(.weak, c), TextFieldTokens.strengthWeak(c))
            XCTAssertEqual(InkPasswordStrengthBar.color(.fair, c), TextFieldTokens.strengthFair(c))
            XCTAssertEqual(InkPasswordStrengthBar.color(.strong, c), TextFieldTokens.strengthStrong(c))
        }
    }
}

@MainActor
final class InkSearchAndChipTests: XCTestCase {
    func testEveryChipStateDrawsItsTokens() throws {
        for theme in Tokens.Theme.allCases {
            for (selected, enabled) in [(false, true), (true, true), (false, false), (true, false)] {
                let look = InkChipLook.of(selected: selected, enabled: enabled, theme.colors)
                let image = try Pixels(InkChipBody(label: Text(verbatim: "homework"), selected: selected, enabledOverride: enabled, focusedOverride: false), theme: theme)
                let state = "\(theme.rawValue), \(selected ? "selected" : "rest")\(enabled ? "" : ", disabled")"
                // The chip is drawn 32 pt high in the middle of its 44 pt target.
                let top = (image.height - InkChipMetrics.height) / 2
                try image.assert(x: image.width / 2, y: top + 0.5, is: look.edge, "edge, \(state)")
                try image.assert(x: 7, y: image.height / 2, is: look.fill, "fill, \(state)")
                try image.assertClear(x: image.width / 2, y: 1, "outside the chip, \(state)")
            }
            XCTAssertEqual(InkChipLook.of(selected: true, enabled: true, theme.colors).edgeWidth, 1.5)
            XCTAssertEqual(InkChipLook.of(selected: true, enabled: true, theme.colors).check, TagChipTokens.check(theme.colors))
        }
    }

    func testSoftSearchHasNoRestingOutline() throws {
        for theme in [Tokens.Theme.light, .dark] {
            let look = InkSearchLook.of(enabled: true, theme.colors)
            let image = try Pixels(InkSearchBox(look: look, softFill: true) { Text(verbatim: "") }
                .frame(width: 240).background(theme.colors.surface), theme: theme)
            XCTAssertEqual(image.rgba(x: 120, y: 0.5), image.rgba(x: 120, y: image.height / 2))
            try image.assertNot(x: 120, y: 0.5, is: look.edge, "soft search")
        }
    }

    func testTheSearchBoxIsSunkenWithItsEdge() throws {
        for theme in Tokens.Theme.allCases {
            for enabled in [true, false] {
                let look = InkSearchLook.of(enabled: enabled, theme.colors)
                let image = try Pixels(InkSearchBox(look: look) { Text(verbatim: "") }.frame(width: 240), theme: theme)
                try image.assert(x: 120, y: 0.5, is: look.edge, "edge, \(theme.rawValue), enabled \(enabled)")
                try image.assert(x: 120, y: image.height / 2, is: SearchFieldTokens.fill(theme.colors), "fill, \(theme.rawValue)")
            }
            XCTAssertEqual(InkSearchLook.of(enabled: true, theme.colors).placeholder, SearchFieldTokens.placeholder(theme.colors))
            XCTAssertEqual(InkSearchLook.of(enabled: false, theme.colors).edge, SearchFieldTokens.disabled(theme.colors))
        }
    }
}

@MainActor
final class InkFilterAndChoiceTests: XCTestCase {
    func testTheFilterChipShowsTheSetStateWithItsEdge() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            for set in [false, true] {
                let look = InkFilterChipLook.of(set: set, enabled: true, c)
                let label = InkFilterChipLabel(name: Text(verbatim: "Folder"), value: set ? Text(verbatim: "Biology") : nil, look: look)
                    .background(Capsule().fill(look.fill))
                    .overlay(Capsule().strokeBorder(look.edge, lineWidth: look.edgeWidth))
                let image = try Pixels(label, theme: theme)
                try image.assert(x: image.width / 2, y: 0.5, is: look.edge, "edge, \(theme.rawValue), set \(set)")
                try image.assert(x: 6, y: image.height / 2, is: look.fill, "fill, \(theme.rawValue), set \(set)")
            }
            XCTAssertEqual(InkFilterChipLook.of(set: true, enabled: true, c).edgeWidth, 1.5)
            XCTAssertEqual(InkFilterChipLook.of(set: false, enabled: true, c).chevron, FilterMenuChipTokens.chevron(c))
        }
    }

    func testTheChosenCardHasTwoMarks() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            for chosen in [false, true] {
                let look = InkChoiceLook.of(chosen: chosen, enabled: true, c)
                let card = InkChoiceCardBody(choice: InkChoice(0, Text(verbatim: "Left hand")), chosen: chosen).frame(width: 220)
                let image = try Pixels(card, theme: theme)
                try image.assert(x: 110, y: 0.75, is: look.edge, "edge, \(theme.rawValue), chosen \(chosen)")
                try image.assert(x: 8, y: image.height / 2, is: look.fill, "fill, \(theme.rawValue), chosen \(chosen)")
                // The mark's middle: the filled circle, or the empty circle's inside (the card fill).
                let markX = 220 - Tokens.Spacing.s4 - InkChoiceMetrics.mark / 2
                let markY = image.height / 2
                if chosen {
                    try image.assert(x: markX - 6, y: markY - 6, is: ChoiceCardTokens.selectedMark(c), "mark, \(theme.rawValue)")
                } else {
                    try image.assert(x: markX, y: markY, is: look.fill, "empty mark, \(theme.rawValue)")
                }
            }
            XCTAssertEqual(InkChoiceLook.of(chosen: true, enabled: true, c).edgeWidth, 2)
            XCTAssertEqual(InkChoiceLook.of(chosen: false, enabled: false, c).title, ChoiceCardTokens.disabled(c))
        }
    }
}

@MainActor
final class InkPicksDialogFontTests: XCTestCase {
    func testTheChosenPickHasItsEdgeAndFill() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            for chosen in [false, true] {
                let look = InkQuickPickLook.of(chosen: chosen, enabled: true, c)
                let image = try Pixels(InkQuickPickBody(label: Text(verbatim: "Tomorrow"), chosen: chosen), theme: theme)
                let top = (image.height - InkChipMetrics.height) / 2
                try image.assert(x: image.width / 2, y: top + 0.5, is: look.edge, "edge, \(theme.rawValue), chosen \(chosen)")
                try image.assert(x: 7, y: image.height / 2, is: look.fill, "fill, \(theme.rawValue), chosen \(chosen)")
            }
            XCTAssertEqual(InkQuickPickLook.of(chosen: true, enabled: true, c).edgeWidth, 1.5)
        }
    }

    func testTheDialogUsesItsTokensAndDangerForDestructive() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkAlertLook.label(.destructive, enabled: true, c), DialogTokens.danger(c))
            XCTAssertEqual(InkAlertLook.label(.cancel, enabled: true, c), DialogTokens.action(c))
            XCTAssertEqual(InkAlertLook.label(.normal, enabled: false, c), DialogTokens.actionDisabled(c))
            let card = InkAlertCard(title: Text(verbatim: "Delete?"), message: nil,
                                    actions: [InkAlertAction(Text(verbatim: "Cancel"), role: .cancel), InkAlertAction(Text(verbatim: "Delete"), role: .destructive)],
                                    field: nil, dismiss: {})
                .frame(width: 360, height: 260)
            let image = try Pixels(card, theme: theme)
            // The card's padding above the title, found from the top: the first row at the middle that isn't the scrim.
            var y: CGFloat = 1
            while y < image.height / 2, image.rgba(x: 180, y: y)[3] < 250 { y += 1 }
            try image.assert(x: 180, y: y + 6, is: DialogTokens.container(c), "container, \(theme.rawValue)")
        }
    }

    func testTheFontRowsUseTheirTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let image = try Pixels(InkFontProgress(progress: 0.25), theme: theme)
            // A quarter filled from the top: the right side of the ring is progress, the left side track.
            try image.assert(x: image.width / 2 + 12, y: image.height / 2 - 2, is: FontPickerTokens.progress(c), "progress, \(theme.rawValue)")
            try image.assert(x: image.width / 2 - 12, y: image.height / 2, is: FontPickerTokens.track(c), "track, \(theme.rawValue)")
        }
    }
}

@MainActor
final class InkCalendarComposerTests: XCTestCase {
    func testDaysDrawTodayRingAndChosenFill() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let side = (theme == .eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget) - 6
            let chosen = try Pixels(InkCalendarDay(weekday: nil, number: Text(verbatim: ""), isFilled: true), theme: theme)
            try chosen.assert(x: chosen.width / 2, y: (chosen.height - side) / 2 - 3.5 + side / 2, is: CalendarTokens.chosenFill(c), "chosen, \(theme.rawValue)")
            let today = try Pixels(InkCalendarDay(weekday: nil, number: Text(verbatim: ""), isToday: true), theme: theme)
            let ringTop = (today.height - side - 7) / 2
            try today.assert(x: today.width / 2, y: ringTop + 0.75, is: CalendarTokens.todayRing(c), "today ring, \(theme.rawValue)")
        }
    }

    func testTheYearHasEveryDay() {
        XCTAssertEqual(InkStudyYear.days(of: 2026, Calendar(identifier: .gregorian)).count, 365)
        XCTAssertEqual(InkStudyYear.days(of: 2028, Calendar(identifier: .gregorian)).count, 366)
    }

    func testTheComposerFieldHasItsEdge() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let image = try Pixels(InkComposer(Text(verbatim: "Ask"), text: .constant(""), sendLabel: Text(verbatim: "Send"),
                                               dictateLabel: Text(verbatim: "Dictate"), onSend: {}, onDictate: {}).frame(width: 300), theme: theme)
            try image.assert(x: 150, y: 0.5, is: ComposerTokens.edge(c), "edge, \(theme.rawValue)")
            try image.assert(x: 150, y: 3, is: ComposerTokens.field(c), "field, \(theme.rawValue)")
        }
    }
}

@MainActor
final class InkContainerTests: XCTestCase {
    func testTheCardIsSolidWithItsHairline() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let card = GroupBox { Text(verbatim: "") } label: { Text(verbatim: "") }.groupBoxStyle(.inkCard).frame(width: 240)
            let image = try Pixels(card, theme: theme)
            try image.assert(x: 120, y: 0.5, is: CardTokens.edge(c), "edge, \(theme.rawValue)")
            try image.assert(x: 120, y: image.height - 3, is: CardTokens.fill(c), "fill, \(theme.rawValue)")
        }
    }

    func testTheSelectedPopoverOptionHasItsEdge() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let image = try Pixels(InkPopoverOption(isSelected: true, action: {}) { Text(verbatim: "") }, theme: theme)
            try image.assert(x: image.width / 2, y: 1, is: PopoverTokens.selectedEdge(c), "selected edge, \(theme.rawValue)")
            try image.assert(x: image.width / 2, y: image.height / 2, is: PopoverTokens.option(c), "option, \(theme.rawValue)")
        }
    }

    func testStrongEdgesOnlyInHighContrastAndEInk() {
        XCTAssertFalse(inkNeedsEdge(Tokens.light))
        XCTAssertFalse(inkNeedsEdge(Tokens.dark))
        XCTAssertFalse(inkNeedsEdge(Tokens.paper))
        XCTAssertTrue(inkNeedsEdge(Tokens.hcLight))
        XCTAssertTrue(inkNeedsEdge(Tokens.hcDark))
        XCTAssertTrue(inkNeedsEdge(Tokens.eink))
    }
}

@MainActor
final class InkBarsTests: XCTestCase {
    func testTheMenuPanelAndThePillUseTheirTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let menu = try Pixels(InkMenuPanel { Color.clear.frame(height: 40) }, theme: theme)
            try menu.assert(x: menu.width / 2, y: 0.5, is: ListMenuTokens.edge(c), "menu edge, \(theme.rawValue)")
            try menu.assert(x: menu.width / 2, y: menu.height / 2, is: ListMenuTokens.container(c), "menu, \(theme.rawValue)")
            let pill = try Pixels(InkPagePill(page: 1, of: 2, label: Text(verbatim: "")) {}, theme: theme)
            let top = (pill.height - 32) / 2
            try pill.assert(x: pill.width / 2, y: top + 0.5, is: PagePositionPillTokens.edge(c), "pill edge, \(theme.rawValue)")
            try pill.assert(x: 6, y: pill.height / 2, is: PagePositionPillTokens.fill(c), "pill fill, \(theme.rawValue)")
        }
    }

    func testTheOpenEditBarItemIsMarked() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let image = try Pixels(InkEditBarItem(Text(verbatim: "Color"), systemImage: "circle", isOpen: true) {}, theme: theme)
            try image.assert(x: image.width / 2, y: 0.75, is: EditBarTokens.openEdge(c), "open edge, \(theme.rawValue)")
        }
    }
}

@MainActor
final class InkNavigationTests: XCTestCase {
    func testSelectedSidebarRowAndOpenDocumentTabUseTheirTokens() throws {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            let row = try Pixels(InkSidebarRowBackground(isSelected: true).frame(width: 200, height: 44), theme: theme)
            try row.assert(x: 100, y: 0.75, is: SidebarTokens.selectedEdge(c), "row edge, \(theme.rawValue)")
            try row.assert(x: 100, y: 22, is: SidebarTokens.selected(c), "row fill, \(theme.rawValue)")
            let toggle = try Pixels(InkToolbarToggle(Text(verbatim: "Finger"), systemImage: "circle", isOn: .constant(true)), theme: theme)
            try toggle.assert(x: toggle.width / 2, y: 0.75, is: ToolbarTokens.onEdge(c), "toolbar on edge, \(theme.rawValue)")
        }
    }

    func testTheSplitSettlesOnItsStops() {
        XCTAssertEqual(InkSplitView<EmptyView, EmptyView>.stops, [1.0 / 3, 0.5, 2.0 / 3])
    }
}
