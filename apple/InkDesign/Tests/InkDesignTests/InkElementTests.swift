// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import SwiftUI
import XCTest
@testable import InkDesign

/// Draws each element in each state of its page in all six themes and reads the pixels back: every part shows exactly
/// its element token (the colors the page was checked with, #237), with no opacity on any of them.
@MainActor
final class InkSwitchTests: XCTestCase {
    private let metrics = InkSwitchMetrics.self

    func testEveryStateDrawsItsElementTokensInEveryTheme() throws {
        for theme in Tokens.Theme.allCases {
            for (on, enabled) in [(false, true), (true, true), (false, false), (true, false)] {
                let look = InkSwitchLook.of(on: on, enabled: enabled, theme.colors)
                let image = try Pixels(InkSwitchTrack(on: on, enabled: enabled), theme: theme)
                let middle = metrics.track.height / 2
                let knob = on ? metrics.track.width - metrics.knobInset - metrics.knob / 2 : metrics.knobInset + metrics.knob / 2
                let track = on ? metrics.knobInset + 6 : metrics.track.width - metrics.knobInset - 6
                let state = "\(theme.rawValue), \(on ? "on" : "off")\(enabled ? "" : ", disabled")"
                try image.assert(x: knob, y: middle, is: look.knob, "knob, \(state)")
                try image.assert(x: track, y: middle, is: look.track, "track, \(state)")
                if let edge = look.edge {
                    try image.assert(x: metrics.track.width / 2, y: 0.5, is: edge, "edge, \(state)")
                }
            }
        }
    }

    func testOnIsTheTrailingSideSoTheLeftInArabic() throws {
        let theme = Tokens.Theme.light
        let knob = InkSwitchLook.of(on: true, enabled: true, theme.colors).knob
        let leading = metrics.knobInset + metrics.knob / 2
        let trailing = metrics.track.width - leading
        try Pixels(InkSwitchTrack(on: true), theme: theme).assert(x: trailing, y: metrics.track.height / 2, is: knob, "on, left to right")
        try Pixels(InkSwitchTrack(on: true), theme: theme, rightToLeft: true)
            .assert(x: leading, y: metrics.track.height / 2, is: knob, "on, right to left")
    }

    func testTheFocusRingIsTheFocusTokenWithAGap() throws {
        for theme in Tokens.Theme.allCases {
            let ring = InkFocusRing<Capsule>.gap + Tokens.Size.focusWidth / 2
            let image = try Pixels(InkSwitchTrack(on: false, focused: true).padding(8), theme: theme)
            try image.assert(x: 8 + metrics.track.width / 2, y: 8 - ring, is: SwitchTokens.focus(theme.colors), "ring, \(theme.rawValue)")
            try image.assertClear(x: 8 + metrics.track.width / 2, y: 8 - 1, "gap, \(theme.rawValue)")
        }
    }

    func testPressingWidensTheKnob() throws {
        let theme = Tokens.Theme.light
        let knob = InkSwitchLook.of(on: true, enabled: true, theme.colors).knob
        // Just past the resting knob, toward the middle of the track.
        let x = metrics.track.width - metrics.knobInset - metrics.knob - 2
        try Pixels(InkSwitchTrack(on: true, pressed: true), theme: theme).assert(x: x, y: metrics.track.height / 2, is: knob, "pressed")
        try Pixels(InkSwitchTrack(on: true), theme: theme).assertNot(x: x, y: metrics.track.height / 2, is: knob, "rest")
    }
}

@MainActor
final class InkButtonTests: XCTestCase {
    func testEveryVariantAndStateDrawsItsElementTokensInEveryTheme() throws {
        for theme in Tokens.Theme.allCases {
            for variant in InkButtonStyle.Variant.allCases {
                for enabled in [true, false] {
                    let look = InkButtonLook.of(variant, enabled: enabled, theme.colors)
                    // The icon variant gets an icon, as in the app.
                    let label = variant == .icon ? AnyView(Label("More", systemImage: "ellipsis")) : AnyView(Text("Save"))
                    let body = InkButtonBody(label: label, variant: variant, enabledOverride: enabled, focusedOverride: false)
                    let image = try Pixels(body, theme: theme)
                    let state = "\(theme.rawValue), \(variant.rawValue)\(enabled ? "" : ", disabled")"
                    // Inside the capsule, before the label.
                    let x: CGFloat = 7, y = image.height / 2
                    if let fill = look.fill {
                        try image.assert(x: x, y: y, is: fill, "fill, \(state)")
                    } else {
                        try image.assertClear(x: x, y: y, "no fill, \(state)")
                    }
                    if let edge = look.edge {
                        try image.assert(x: image.width / 2, y: 0.5, is: edge, "edge, \(state)")
                    }
                }
            }
        }
    }

    func testTheLabelColorsAreTheElementTokens() {
        for theme in Tokens.Theme.allCases {
            let c = theme.colors
            XCTAssertEqual(InkButtonLook.of(.primary, enabled: true, c).label, ButtonTokens.primaryLabel(c))
            XCTAssertEqual(InkButtonLook.of(.secondary, enabled: true, c).label, ButtonTokens.secondaryLabel(c))
            XCTAssertEqual(InkButtonLook.of(.quiet, enabled: true, c).label, ButtonTokens.quietLabel(c))
            XCTAssertEqual(InkButtonLook.of(.quietDanger, enabled: true, c).label, ButtonTokens.quietDangerLabel(c))
            XCTAssertNil(InkButtonLook.of(.quietDanger, enabled: true, c).fill)
            XCTAssertEqual(InkButtonLook.of(.danger, enabled: true, c).label, ButtonTokens.dangerLabel(c))
            XCTAssertEqual(InkButtonLook.of(.icon, enabled: true, c).label, ButtonTokens.icon(c))
            for variant in InkButtonStyle.Variant.allCases {
                XCTAssertEqual(InkButtonLook.of(variant, enabled: false, c).label, ButtonTokens.disabledLabel(c))
            }
        }
    }

    func testTheTouchTargetIs44PointsAnd56InEInkMode() throws {
        for variant in InkButtonStyle.Variant.allCases {
            let label = variant == .icon ? AnyView(Label("More", systemImage: "ellipsis")) : AnyView(Text("OK"))
            let regular = try Pixels(InkButtonBody(label: label, variant: variant), theme: .light)
            XCTAssertGreaterThanOrEqual(regular.width, 44, variant.rawValue)
            XCTAssertGreaterThanOrEqual(regular.height, 44, variant.rawValue)
            let eink = try Pixels(InkButtonBody(label: label, variant: variant), theme: .eink)
            XCTAssertGreaterThanOrEqual(eink.width, 56, variant.rawValue)
            XCTAssertGreaterThanOrEqual(eink.height, 56, variant.rawValue)
        }
    }

    func testTheFocusRingIsTheFocusToken() throws {
        for theme in Tokens.Theme.allCases {
            let ring = InkFocusRing<Capsule>.gap + Tokens.Size.focusWidth / 2
            let body = InkButtonBody(label: Text("Save"), variant: .primary, focusedOverride: true).padding(8)
            let image = try Pixels(body, theme: theme)
            try image.assert(x: image.width / 2, y: 8 - ring, is: ButtonTokens.focus(theme.colors), "ring, \(theme.rawValue)")
        }
    }

    func testTheGalleryDrawsInEveryTheme() throws {
        for theme in Tokens.Theme.allCases {
            for rightToLeft in [false, true] {
                var gallery = InkGallery(theme: theme, rightToLeft: rightToLeft)
                gallery.presentsPanels = false
                let image = try Pixels(gallery.frame(width: 390, height: 1200), theme: theme)
                XCTAssertEqual(image.width, 390)
            }
        }
    }
}

/// A view drawn at 2× in sRGB, read back in points.
@MainActor
struct Pixels {
    private let bytes: [UInt8]
    private let pixelWidth: Int
    private let scale: CGFloat = 2
    let width: CGFloat
    let height: CGFloat

    init(_ view: some View, theme: Tokens.Theme, rightToLeft: Bool = false) throws {
        let renderer = ImageRenderer(
            content: view
                .environment(\.inkColors, theme.colors)
                .environment(\.inkEInk, theme == .eink)
                .environment(\.layoutDirection, rightToLeft ? .rightToLeft : .leftToRight)
        )
        renderer.scale = scale
        let image = try XCTUnwrap(renderer.cgImage, "nothing drawn")
        pixelWidth = image.width
        width = CGFloat(image.width) / scale
        height = CGFloat(image.height) / scale
        var bytes = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        try bytes.withUnsafeMutableBytes { buffer in
            let context = try XCTUnwrap(CGContext(
                data: buffer.baseAddress, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        }
        self.bytes = bytes
    }

    /// Red, green, blue and alpha at a point, 0…255; y from the top.
    func rgba(x: CGFloat, y: CGFloat) -> [Int] {
        let px = Int(x * scale), py = Int(y * scale)
        let i = (py * pixelWidth + px) * 4
        return (0..<4).map { Int(bytes[i + $0]) }
    }

    func assert(x: CGFloat, y: CGFloat, is color: Color, _ what: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let expected = try Self.srgb(color)
        let got = rgba(x: x, y: y)
        let close = zip(expected, got).allSatisfy { abs($0 - $1) <= 3 }
        XCTAssertTrue(close, "\(what): expected \(expected), drew \(got)", file: file, line: line)
    }

    func assertNot(x: CGFloat, y: CGFloat, is color: Color, _ what: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let expected = try Self.srgb(color)
        let got = rgba(x: x, y: y)
        XCTAssertFalse(zip(expected, got).allSatisfy { abs($0 - $1) <= 3 }, "\(what): drew \(got)", file: file, line: line)
    }

    func assertClear(x: CGFloat, y: CGFloat, _ what: String, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(rgba(x: x, y: y)[3], 0, "\(what): something drawn", file: file, line: line)
    }

    private static func srgb(_ color: Color) throws -> [Int] {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let cg = try XCTUnwrap(color.resolve(in: EnvironmentValues()).cgColor.converted(to: space, intent: .defaultIntent, options: nil))
        let c = try XCTUnwrap(cg.components)
        return [c[0], c[1], c[2], c.count > 3 ? c[3] : 1].map { Int(($0 * 255).rounded()) }
    }
}
