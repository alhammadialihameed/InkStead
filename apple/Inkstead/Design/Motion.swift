// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// Hand-written glue around the named animations in the generated Tokens.swift
// (design/motion.md). Every animation in the app goes through here, so the
// iPad, Android and HarmonyOS apps move with the same durations, curves and
// springs, and reduced motion applies everywhere: with Reduce Motion on,
// nothing slides or scales and every change fades in reduced-fade (160 ms, linear).
// E-ink mode turns animations off altogether (Theme.swift, DisplaySettings).

enum InkMotion {
    /// Reduce Motion in the system's accessibility settings, or Inkstead's
    /// own in Settings › Accessibility (flow 8).
    /// System, On or Off: Off keeps Inkstead's own movement (flow 8).
    static var isReduced: Bool { AppSettings.shared.motionChoice.resolve(system: UIAccessibility.isReduceMotionEnabled) }

    /// E-ink mode: every change shows at once.
    static var isOff: Bool { DisplaySettings.shared.eink }

    /// The animation of a change, or the Reduce Motion fade.
    static func animation(_ named: Tokens.Motion.Named) -> Animation {
        isReduced ? Tokens.Motion.reducedFade.animation : named.animation
    }

    /// The animation of something leaving for good.
    static func exitAnimation(_ named: Tokens.Motion.Named) -> Animation {
        isReduced ? Tokens.Motion.reducedFade.animation : named.exitAnimation
    }

    /// Movement that only moves, such as a scroll: none with Reduce Motion.
    static func movement(_ named: Tokens.Motion.Named) -> Animation? {
        isReduced ? nil : named.animation
    }

    /// A UIKit animation with the named tween's duration and curve; at once
    /// in e-ink mode, the Reduce Motion fade's length with Reduce Motion.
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
        let (duration, curve) = timing(isReduced ? Tokens.Motion.reducedFade : named)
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

    /// Returns once no pen is down on a canvas (rule 4: toasts wait).
    @MainActor
    static func penLifted() async {
        while InkPen.shared.isDown, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    /// A toast's time on screen: duration-toast-hold, then as long as the pen stays down.
    @MainActor
    static func toastHold() async {
        try? await Task.sleep(for: .seconds(Tokens.Motion.toastHold))
        await penLifted()
    }

    /// A tween's duration and curve; a spring's response with ease-out.
    static func timing(_ named: Tokens.Motion.Named) -> (TimeInterval, Tokens.Motion.Curve) {
        switch named {
        case .tween(let duration, let curve, _): (duration, curve)
        case .spring(let spring): (spring.response, Tokens.Motion.easeOut)
        }
    }
}

/// Rule 4 of design/motion.md: nothing on the canvas animates while the pen is
/// down, and toasts wait. The canvases set `isDown`.
@MainActor
@Observable
final class InkPen {
    static let shared = InkPen()
    var isDown = false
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

// Open notebook (design/motion.md): the tile grows into the page, and the page
// shrinks back into it on close. The open items are a full-screen cover, which
// takes iOS's zoom transition from the tile (`matchedTransitionSource`): the
// system's shared element transition, which follows the finger when the cover
// is pulled down, crossfades with Reduce Motion, and keeps the pen's first
// touch. Its timing is the system's, close to `open-notebook`. E-ink: none.

private struct InkOpenNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Where the library's tiles register for the open notebook transition.
    var inkOpenNamespace: Namespace.ID? {
        get { self[InkOpenNamespaceKey.self] }
        set { self[InkOpenNamespaceKey.self] = newValue }
    }
}

private struct InkOpenSource: ViewModifier {
    let path: String
    @Environment(\.inkOpenNamespace) private var namespace

    func body(content: Content) -> some View {
        if let namespace, !InkMotion.isOff {
            content.matchedTransitionSource(id: path, in: namespace)
        } else {
            content
        }
    }
}

extension View {
    /// Marks a library tile as where `path` opens from.
    func inkOpenSource(_ path: String) -> some View {
        modifier(InkOpenSource(path: path))
    }

    /// The open items, growing out of the tile of `path`; without the zoom when
    /// not `fromTile` (the open items brought back at launch, before the library
    /// was on screen, where the zoom left the library under the status bar).
    @ViewBuilder
    func inkOpenDestination(_ path: String, in namespace: Namespace.ID, fromTile: Bool = true) -> some View {
        if InkMotion.isOff || !fromTile {
            self
        } else {
            navigationTransition(.zoom(sourceID: path, in: namespace))
        }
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

// MARK: Small named animations (design/motion.md)

extension View {
    /// Rolling count: the digits roll to the new value (cards due). With
    /// Reduce Motion or in e-ink mode the number just changes.
    func inkRollingCount(_ value: Int) -> some View {
        modifier(InkRollingCount(value: value))
    }

    /// Something landing when it first appears, with a spring of its own,
    /// such as the streak after the last card of a session (spring-bouncy):
    /// it fades in and grows from scale-enter.
    func inkLands(_ named: Tokens.Motion.Named) -> some View {
        modifier(InkLands(named: named))
    }

    /// Reminder: the bell swings twice each time `trigger` changes.
    func inkBellSwing<V: Equatable>(_ trigger: V) -> some View {
        modifier(InkBellSwing(trigger: trigger))
    }
}

private struct InkRollingCount: ViewModifier {
    let value: Int

    func body(content: Content) -> some View {
        if InkMotion.isOff || InkMotion.isReduced {
            content
        } else {
            content
                .contentTransition(.numericText(value: Double(value)))
                .inkAnimation(Tokens.Motion.rollingCount, value: value)
        }
    }
}

private struct InkLands: ViewModifier {
    let named: Tokens.Motion.Named
    @State private var landed = InkMotion.isOff

    func body(content: Content) -> some View {
        content
            .opacity(landed ? 1 : 0)
            .scaleEffect(landed || InkMotion.isReduced ? 1 : Tokens.Motion.scaleEnter)
            .onAppear {
                guard !landed else { return }
                withInkAnimation(named) { landed = true }
            }
    }
}

private struct InkBellSwing<V: Equatable>: ViewModifier {
    let trigger: V

    func body(content: Content) -> some View {
        if InkMotion.isOff || InkMotion.isReduced {
            content
        } else {
            let (duration, _) = InkMotion.timing(Tokens.Motion.reminder)
            let step = duration / Double(Self.swing.count)
            content.keyframeAnimator(initialValue: 0.0, trigger: trigger) { view, angle in
                view.rotationEffect(.degrees(angle), anchor: .top)
            } keyframes: { _ in
                KeyframeTrack {
                    for angle in Self.swing {
                        CubicKeyframe(angle, duration: step)
                    }
                }
            }
        }
    }

    /// The bell's two swings, in degrees, back to rest.
    static var swing: [Double] { [14, -12, 8, -5, 0] }
}

/// Loader: the outline of the mark drawn as one stroke in 1200 ms, then the
/// door filling with yellow, again while the wait lasts. Still with Reduce
/// Motion and in e-ink mode.
struct InkLoader: View {
    var size: CGFloat = 64

    @Environment(\.inkColors) private var colors

    var body: some View {
        if InkMotion.isOff || InkMotion.isReduced {
            mark(drawn: 1, filled: 1)
        } else {
            TimelineView(.animation) { context in
                let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: Self.cycle)
                let drawn = min(t / Self.draw, 1)
                let filled = min(max((t - Self.draw) / Self.fill, 0), 1)
                mark(drawn: Self.easeInOut(drawn), filled: filled)
            }
        }
    }

    private func mark(drawn: Double, filled: Double) -> some View {
        ZStack {
            InkMarkArch()
                .trim(from: 0, to: drawn)
                .stroke(colors.accent, style: StrokeStyle(lineWidth: size / 30, lineCap: .round, lineJoin: .round))
            InkMarkDoor()
                .fill(Tokens.Ink.hlYellow)
                .opacity(filled)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private static let draw: Double = 1.2
    private static var fill: Double { Tokens.Motion.long }
    private static var cycle: Double { draw + fill * 2 }

    private static func easeInOut(_ t: Double) -> Double {
        t < 0.5 ? 2 * t * t : 1 - pow(-2 * t + 2, 2) / 2
    }
}

/// The mark's arch (design/logo/inkstead-mark.svg), in a 120 by 120 box.
private struct InkMarkArch: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 120
        var path = Path()
        path.move(to: CGPoint(x: 32 * k, y: 96 * k))
        path.addLine(to: CGPoint(x: 32 * k, y: 58 * k))
        path.addArc(center: CGPoint(x: 60 * k, y: 58 * k), radius: 28 * k, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: 88 * k, y: 96 * k))
        path.closeSubpath()
        return path
    }
}

/// The mark's door.
private struct InkMarkDoor: Shape {
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width, rect.height) / 120
        var path = Path()
        path.move(to: CGPoint(x: 52 * k, y: 96 * k))
        path.addLine(to: CGPoint(x: 52 * k, y: 72 * k))
        path.addArc(center: CGPoint(x: 60 * k, y: 72 * k), radius: 8 * k, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: 68 * k, y: 96 * k))
        path.closeSubpath()
        return path
    }
}

extension InkMotion {
    /// Theme switch: a picture of each window in the old theme fades into the
    /// new one that `change` sets. At once in e-ink mode.
    @MainActor
    static func themeSwitch(_ change: () -> Void) {
        guard !isOff else {
            change()
            return
        }
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { !$0.isHidden }
        let covers = windows.compactMap { window -> UIView? in
            guard let cover = window.snapshotView(afterScreenUpdates: false) else { return nil }
            cover.isUserInteractionEnabled = false
            window.addSubview(cover)
            return cover
        }
        change()
        for cover in covers {
            animate(Tokens.Motion.themeSwitch, { cover.alpha = 0 }, completion: { cover.removeFromSuperview() })
        }
    }
}
