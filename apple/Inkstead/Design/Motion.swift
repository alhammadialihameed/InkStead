// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// Hand-written glue around the named animations in the generated Tokens.swift
// (design/motion.md). Every animation in the app goes through here, so the
// iPad, Android and HarmonyOS apps move with the same durations, curves and
// springs, and reduced motion applies everywhere: with Reduce Motion on,
// nothing slides or scales and every change crossfades in duration-short.
// E-ink mode turns animations off altogether (Theme.swift, DisplaySettings).

enum InkMotion {
    /// Reduce Motion in the system's accessibility settings.
    static var isReduced: Bool { UIAccessibility.isReduceMotionEnabled }

    /// E-ink mode: every change shows at once.
    static var isOff: Bool { DisplaySettings.shared.eink }

    /// The animation of a change, or the crossfade with Reduce Motion on.
    static func animation(_ named: Tokens.Motion.Named) -> Animation {
        isReduced ? Tokens.Motion.crossfade.animation : named.animation
    }

    /// The animation of something leaving for good.
    static func exitAnimation(_ named: Tokens.Motion.Named) -> Animation {
        isReduced ? Tokens.Motion.crossfade.animation : named.exitAnimation
    }

    /// Movement that only moves, such as a scroll: none with Reduce Motion.
    static func movement(_ named: Tokens.Motion.Named) -> Animation? {
        isReduced ? nil : named.animation
    }

    /// A UIKit animation with the named tween's duration and curve; at once
    /// in e-ink mode, a crossfade's length with Reduce Motion.
    static func animate(
        _ named: Tokens.Motion.Named,
        delay: TimeInterval = 0,
        _ changes: @escaping () -> Void,
        completion: (() -> Void)? = nil
    ) {
        guard !isOff else {
            // At once, but after the delay: a mark still shows for its second.
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                changes()
                completion?()
            }
            return
        }
        let (duration, curve) = timing(isReduced ? Tokens.Motion.crossfade : named)
        let animator = UIViewPropertyAnimator(
            duration: duration,
            controlPoint1: CGPoint(x: curve.x1, y: curve.y1),
            controlPoint2: CGPoint(x: curve.x2, y: curve.y2),
            animations: changes
        )
        if let completion {
            animator.addCompletion { _ in completion() }
        }
        animator.startAnimation(afterDelay: delay)
    }

    /// Fades a mark out after `delay` seconds and removes it, such as the
    /// highlight on a line the editor jumped to.
    static func fadeOut(_ view: UIView, after delay: TimeInterval) {
        animate(Tokens.Motion.crossfade, delay: delay, { view.alpha = 0 }, completion: { view.removeFromSuperview() })
    }

    /// A tween's duration and curve; a spring's response with ease-out.
    static func timing(_ named: Tokens.Motion.Named) -> (TimeInterval, Tokens.Motion.Curve) {
        switch named {
        case .tween(let duration, let curve, _): (duration, curve)
        case .spring(let spring): (spring.response, Tokens.Motion.easeOut)
        }
    }
}

/// `withAnimation` for a named animation (design/motion.md).
@discardableResult
func withInkAnimation<Result>(_ named: Tokens.Motion.Named, _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(InkMotion.animation(named), body)
}

/// `withAnimation` for something leaving for good, with the exit easing.
@discardableResult
func withInkExit<Result>(_ named: Tokens.Motion.Named, _ body: () throws -> Result) rethrows -> Result {
    try withAnimation(InkMotion.exitAnimation(named), body)
}

extension View {
    /// `.animation(_:value:)` with a named animation.
    func inkAnimation<V: Equatable>(_ named: Tokens.Motion.Named, value: V) -> some View {
        animation(InkMotion.animation(named), value: value)
    }
}

extension AnyTransition {
    /// Slides in from `edge` and fades in; leaves the same way with the exit
    /// easing. Reduce Motion: a crossfade. E-ink: none.
    static func inkSlide(_ edge: Edge, _ named: Tokens.Motion.Named = Tokens.Motion.bar) -> AnyTransition {
        if InkMotion.isOff { return .identity }
        if InkMotion.isReduced { return .opacity }
        return .asymmetric(
            insertion: .move(edge: edge).combined(with: .opacity).animation(named.animation),
            removal: .move(edge: edge).combined(with: .opacity).animation(named.exitAnimation)
        )
    }

    /// Popovers and menus: fade in and grow from `scale-enter` at `anchor`.
    static func inkPop(anchor: UnitPoint = .center) -> AnyTransition {
        if InkMotion.isOff { return .identity }
        if InkMotion.isReduced { return .opacity }
        let pop = AnyTransition.scale(scale: Tokens.Motion.scaleEnter, anchor: anchor).combined(with: .opacity)
        return .asymmetric(
            insertion: pop.animation(Tokens.Motion.popover.animation),
            removal: pop.animation(Tokens.Motion.popover.exitAnimation)
        )
    }

    /// A change in place.
    static var inkFade: AnyTransition {
        InkMotion.isOff ? .identity : .opacity
    }
}
