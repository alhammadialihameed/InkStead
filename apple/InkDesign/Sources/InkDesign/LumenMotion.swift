// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The rules of the Lumen motions (design/tokens/motion.json: quick, standard, emphasized, fade, breathe), in one place
// for the Lumen elements here and for the app's helpers in Design/Motion.swift. Every rule takes the mode, so each one
// answers for Reduce Motion (the 160 ms reduced-fade, or a jump) and e-ink mode (nothing moves) without asking the
// app. The views read the mode from the environment (`LumenMotionMode(environment)`); the app reads its own settings.

/// How Lumen moves now: fully, with Reduce Motion (fades only), or not at all (e-ink mode).
public enum LumenMotionMode: Sendable, Equatable {
    case full, reduced, off

    /// E-ink mode wins over Reduce Motion: on an e-ink panel even a fade is a row of refreshes.
    public init(reduced: Bool, eink: Bool) {
        self = eink ? .off : reduced ? .reduced : .full
    }

    /// The mode the Ink environment asks for: the system's Reduce Motion or Inkstead's own, and e-ink mode.
    public init(_ environment: EnvironmentValues) {
        let motion = InkElementMotion(environment)
        self.init(reduced: motion.reduced, eink: motion.eink)
    }
}

public enum LumenMotion {
    /// Count roll: the digits roll to the new value (cards due, items).
    public static let countRoll = Tokens.Motion.quick
    /// Page-number roll: the page number slides up or down with the paging, quick (180 ms).
    public static let pageRoll = Tokens.Motion.quick
    /// Text swap: one word or line crossfades into the next.
    public static let textSwap = Tokens.Motion.fade
    /// Reveal: content comes in from a blur to sharp.
    public static let reveal = Tokens.Motion.standard
    /// Strike: a line drawn through a finished item from where reading starts.
    public static let strike = Tokens.Motion.standard
    /// Selection: the pill sliding from the old item to the new one.
    public static let selection = Tokens.Motion.standard
    /// Breathe: the glow's slow loop while something is live.
    public static let breathe = Tokens.Motion.breathe

    /// Only the first six items of a list stagger; the rest arrive with the sixth.
    public static let staggerLimit = 6
    /// How blurred a revealed item starts, in points.
    public static let revealBlur: CGFloat = 8
    /// The glow's strength while breathing, as a share of the glow token: 0.55 to 0.85 (glow.json).
    public static let breatheRange: ClosedRange<Double> = 0.55...0.85
    /// The glow's strength when it holds still: not live, Reduce Motion, or between breaths.
    public static var breatheStill: Double { (breatheRange.lowerBound + breatheRange.upperBound) / 2 }

    /// A token's animation in `mode`: its own, the reduced-fade with Reduce Motion (nil for breathe, which holds
    /// still), nil in e-ink mode, where the change shows at once.
    public static func animation(_ token: Tokens.Motion.Token, _ mode: LumenMotionMode) -> Animation? {
        token.animation(reduced: mode == .reduced, eink: mode == .off)
    }

    /// Whether the page number rolls down: paging forward rolls it up (the new number comes from below), back rolls
    /// it down, and right to left mirrors both, as the paging itself does.
    public static func pageRollCountsDown(forward: Bool, rightToLeft: Bool) -> Bool {
        forward == rightToLeft
    }

    /// How long item `index` (from 0) waits before it arrives: `stagger` (40 ms) per item up to the sixth; nothing
    /// with Reduce Motion or in e-ink mode, where everything arrives together.
    public static func staggerDelay(_ index: Int, _ mode: LumenMotionMode) -> TimeInterval {
        guard mode == .full, index > 0 else { return 0 }
        return Double(min(index, staggerLimit - 1)) * Tokens.Motion.stagger
    }

    /// The blur of an item that is or isn't revealed yet: only with full motion; Reduce Motion fades it in sharp.
    public static func revealBlur(revealed: Bool, _ mode: LumenMotionMode) -> CGFloat {
        revealed || mode != .full ? 0 : revealBlur
    }

    /// Where a strike line starts: the reading start, the left in left-to-right text and the right in Arabic.
    public static func strikeAnchor(rightToLeft: Bool) -> UnitPoint {
        UnitPoint(x: rightToLeft ? 1 : 0, y: 0.5)
    }

    /// The glow's strength at `time` seconds: breathing between `breatheRange` only while live and with full motion
    /// (one way takes `breathe-period`, 3.8 s, ease-in-out, then back); still otherwise.
    public static func breatheLevel(at time: TimeInterval, isLive: Bool, _ mode: LumenMotionMode) -> Double {
        guard isLive, mode == .full else { return breatheStill }
        let period = Tokens.Motion.breathePeriod
        // A cosine from low to high and back is the ease-in-out of each half.
        let phase = time.truncatingRemainder(dividingBy: period * 2) / period
        let eased = (1 - cos(phase * .pi)) / 2
        return breatheRange.lowerBound + (breatheRange.upperBound - breatheRange.lowerBound) * eased
    }

    /// The front toast's arrival: rises from the bottom edge and fades in with `toast` (320 ms, ease-out), leaves
    /// with ease-in. Reduce Motion: a crossfade in place. E-ink: none.
    public static func toastRise(_ mode: LumenMotionMode) -> AnyTransition {
        switch mode {
        case .off: .identity
        case .reduced: .opacity
        case .full:
            .asymmetric(
                insertion: .move(edge: .bottom).combined(with: .opacity).animation(Tokens.Motion.toast.animation),
                removal: .move(edge: .bottom).combined(with: .opacity).animation(Tokens.Motion.toast.exitAnimation)
            )
        }
    }

    /// The animation of a change in the toast stack: `toast` (320 ms), the reduced-fade, or none.
    public static func toastAnimation(_ mode: LumenMotionMode) -> Animation? {
        switch mode {
        case .off: nil
        case .reduced: Tokens.Motion.reducedFade.animation
        case .full: Tokens.Motion.toast.animation
        }
    }

    /// The older toast behind the front one: 10 pt higher and at `scale-enter` (0.94).
    public static let toastStepBack = CGSize(width: 0, height: -10)
    public static var toastStepBackScale: CGFloat { Tokens.Motion.scaleEnter }
}
