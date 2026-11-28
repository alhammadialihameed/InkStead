// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// What every element reads from its surroundings: the current theme's colors, e-ink mode and the app's own Reduce
// Motion. The app puts them in once, at the root (`inkThemed()` in the app); the elements never ask the app itself.

private struct InkColorsKey: EnvironmentKey {
    static let defaultValue: Tokens.Color = Tokens.light
}

private struct InkEInkKey: EnvironmentKey {
    static let defaultValue = false
}

private struct InkReduceMotionKey: EnvironmentKey {
    static let defaultValue = false
}

private struct InkReduceMotionOffKey: EnvironmentKey {
    static let defaultValue = false
}

private struct InkReduceTransparencyKey: EnvironmentKey {
    static let defaultValue = false
}

private struct InkReduceTransparencyOffKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// The current theme's colors (one of the six themes). Every element colors itself through its element tokens,
    /// which read from these.
    var inkColors: Tokens.Color {
        get { self[InkColorsKey.self] }
        set { self[InkColorsKey.self] = newValue }
    }

    /// E-ink mode (M9): every change shows at once and the touch target is `hit-target-eink`.
    var inkEInk: Bool {
        get { self[InkEInkKey.self] }
        set { self[InkEInkKey.self] = newValue }
    }

    /// Inkstead's own Reduce Motion (Settings › Accessibility), on top of the system's.
    var inkReduceMotion: Bool {
        get { self[InkReduceMotionKey.self] }
        set { self[InkReduceMotionKey.self] = newValue }
    }

    /// Reduce Motion set to Off in Inkstead (flow 8, System / On / Off): the elements move even when the system's
    /// Reduce Motion is on.
    var inkReduceMotionOff: Bool {
        get { self[InkReduceMotionOffKey.self] }
        set { self[InkReduceMotionOffKey.self] = newValue }
    }

    /// Inkstead's own Reduce Transparency set to On: every glass surface shows its solid token.
    var inkReduceTransparency: Bool {
        get { self[InkReduceTransparencyKey.self] }
        set { self[InkReduceTransparencyKey.self] = newValue }
    }

    /// Reduce Transparency set to Off in Inkstead: glass even when the system's Reduce Transparency is on.
    var inkReduceTransparencyOff: Bool {
        get { self[InkReduceTransparencyOffKey.self] }
        set { self[InkReduceTransparencyOffKey.self] = newValue }
    }
}

/// System, On or Off (flow 8): the app's own choice wins over the system's setting, which applies while the app's is
/// System.
public enum InkAccessibilityChoice {
    /// Whether the setting is on now: `on` (the app's On), else the system's unless the app's is Off.
    public static func resolve(system: Bool, on: Bool, off: Bool) -> Bool {
        on || (system && !off)
    }
}

/// How an element moves (design/motion.md): its named animation, a crossfade in duration-short with Reduce Motion,
/// nothing at all in e-ink mode.
struct InkElementMotion {
    var reduced: Bool
    var eink: Bool

    init(reduced: Bool, eink: Bool) {
        self.reduced = reduced
        self.eink = eink
    }

    init(_ environment: EnvironmentValues) {
        self.init(reduced: InkAccessibilityChoice.resolve(system: environment.accessibilityReduceMotion,
                                                          on: environment.inkReduceMotion, off: environment.inkReduceMotionOff),
                  eink: environment.inkEInk)
    }

    /// A change of state: the named animation, or the crossfade with Reduce Motion.
    func change(_ named: Tokens.Motion.Named) -> Animation? {
        eink ? nil : reduced ? Tokens.Motion.crossfade.animation : named.animation
    }

    /// Movement only, such as a press scale: none with Reduce Motion or in e-ink mode.
    func movement(_ named: Tokens.Motion.Named) -> Animation? {
        eink || reduced ? nil : named.animation
    }

    /// Whether things may slide or scale at all.
    var moves: Bool { !eink && !reduced }

    /// The touch target: 44 pt, 56 pt in e-ink mode.
    var hitTarget: CGFloat { eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget }
}

/// The focus ring of every element: `focus-width` (2 pt) wide with a 2 pt gap, in the element's focus token, drawn
/// only while the element has keyboard focus.
struct InkFocusRing<S: InsettableShape>: ViewModifier {
    static var gap: CGFloat { 2 }

    let shape: S
    let color: Color
    let isFocused: Bool

    func body(content: Content) -> some View {
        content.overlay {
            if isFocused {
                shape
                    .inset(by: -(Self.gap + Tokens.Size.focusWidth / 2))
                    .stroke(color, lineWidth: Tokens.Size.focusWidth)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The identifier a view hidden from VoiceOver carries, so Apple's accessibility audit, which still reads such views,
/// can leave them out and judge what VoiceOver users meet (InkGalleryUITests, #822).
public enum InkHiddenFromVoiceOver {
    public static let identifier = "ink.hidden"
}

extension View {
    /// Hidden from VoiceOver, and marked as such for the accessibility audit (`InkHiddenFromVoiceOver.identifier`).
    func inkHiddenFromVoiceOver() -> some View {
        accessibilityIdentifier(InkHiddenFromVoiceOver.identifier).accessibilityHidden(true)
    }
}
