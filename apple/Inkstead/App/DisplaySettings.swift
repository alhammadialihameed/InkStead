// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import SwiftUI
import UIKit

/// Settings of this device's screen (M9): the custom toolbar and e-ink mode.
/// Neither syncs: a phone and a tablet want different tools, and e-ink mode
/// belongs to the display. Eye comfort follows the person and lives in
/// `AppSettings`.
@Observable
final class DisplaySettings {
    static let shared = DisplaySettings()

    private static let toolbarKey = "ui.toolbar"
    private static let einkKey = "ui.eink"
    static let contrastKey = "a11y.increaseContrast"
    /// Increase contrast as System, On or Off (flow 8, spec 09 UI-22).
    static let contrastChoiceKey = "a11y.contrast"
    /// Reduce transparency as System, On or Off on this device (flow 8, pf-apple).
    static let transparencyKey = "a11y.reduceTransparency"
    /// Eye comfort's schedule from sunset to sunrise on this device (flow 8, pick-schedule).
    static let sunsetKey = "ui.eyeComfortSunset"

    /// The tools of the iPad tray. "more" opens every other tool, so it
    /// always stays.
    static let toolbarChoices = ToolbarChoices(
        available: [
            "ballpoint", "fountain", "pencil", "highlighter", "calligraphy", "softpaint", "brush", "watercolor", "tape",
            "eraser", "lasso", "shapes", "text", "connector", "space", "laser", "more",
        ],
        defaults: ["ballpoint", "fountain", "pencil", "highlighter", "eraser", "lasso", "more"],
        required: ["more"]
    )

    private let defaults: UserDefaults
    private(set) var toolbar: ToolbarSetup
    /// E-ink mode: no animations, black on white, bigger tap targets.
    private(set) var eink: Bool
    /// Increase contrast (flow 8): the high contrast tokens, 7:1 text and
    /// stronger lines (UI-22). Follows the system's Increase Contrast unless
    /// it is set On or Off here.
    private(set) var contrast: A11yChoice
    /// Reduce transparency (flow 8): glass bars and panels show their solid token. Follows the system's Reduce
    /// Transparency unless it is set On or Off here.
    private(set) var transparency: A11yChoice
    /// Eye comfort's schedule runs from sunset to sunrise, estimated from
    /// the time zone (no location is asked for).
    private(set) var eyeComfortSunset: Bool

    /// Whether the high contrast tokens are on now, with the system's setting.
    var increaseContrast: Bool { contrast.resolve(system: UIAccessibility.isDarkerSystemColorsEnabled) }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        toolbar = DisplayRules.parseToolbar(defaults.string(forKey: Self.toolbarKey), choices: Self.toolbarChoices)
        // `-ui.eink YES` as a launch argument lands here too.
        eink = defaults.bool(forKey: Self.einkKey)
        // The switch before System / On / Off: on is On, off follows the system.
        contrast = A11yChoice(rawValue: defaults.string(forKey: Self.contrastChoiceKey) ?? "")
            ?? (defaults.bool(forKey: Self.contrastKey) ? .on : .system)
        transparency = A11yChoice(rawValue: defaults.string(forKey: Self.transparencyKey) ?? "") ?? .system
        eyeComfortSunset = defaults.bool(forKey: Self.sunsetKey)
        UIView.setAnimationsEnabled(!eink)
    }

    /// On, or back to following the system.
    func setIncreaseContrast(_ on: Bool) {
        setContrast(on ? .on : .system)
    }

    func setContrast(_ choice: A11yChoice) {
        contrast = choice
        defaults.set(choice.rawValue, forKey: Self.contrastChoiceKey)
        defaults.removeObject(forKey: Self.contrastKey)
    }

    func setTransparency(_ choice: A11yChoice) {
        transparency = choice
        defaults.set(choice.rawValue, forKey: Self.transparencyKey)
    }

    func setEyeComfortSunset(_ on: Bool) {
        eyeComfortSunset = on
        defaults.set(on, forKey: Self.sunsetKey)
        Task { @MainActor in EyeComfortOverlay.shared.refresh() }
    }

    func setToolbar(_ setup: ToolbarSetup) {
        toolbar = DisplayRules.cleanToolbar(setup, choices: Self.toolbarChoices)
        defaults.set(DisplayRules.toolbarJSON(toolbar), forKey: Self.toolbarKey)
    }

    func setToolbarPlacement(_ placement: ToolbarPlacement) {
        setToolbar(ToolbarSetup(tools: toolbar.tools, placement: placement))
    }

    func resetToolbar() {
        toolbar = DisplayRules.defaultToolbar(Self.toolbarChoices)
        defaults.removeObject(forKey: Self.toolbarKey)
    }

    func setEink(_ on: Bool) {
        eink = on
        defaults.set(on, forKey: Self.einkKey)
        UIView.setAnimationsEnabled(!on)
    }

    /// The smallest tap target: larger in e-ink mode.
    var hitTarget: CGFloat { eink ? Tokens.Size.hitTargetEink : Tokens.Size.hitTarget }
}

/// Puts the eye comfort tint over the whole app, sheets and popovers
/// included: a window of its own above the app's, which lets every touch
/// through. The tint follows the strength and the schedule.
@MainActor
final class EyeComfortOverlay {
    static let shared = EyeComfortOverlay()

    private var windows: [ObjectIdentifier: UIWindow] = [:]
    private var timer: Timer?

    /// Covers the scene `view` is in; call when the app's view appears.
    func install(in scene: UIWindowScene) {
        let key = ObjectIdentifier(scene)
        if windows[key] == nil {
            let window = PassThroughWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            window.isUserInteractionEnabled = false
            window.backgroundColor = .clear
            window.rootViewController = UIViewController()
            window.rootViewController?.view.backgroundColor = .clear
            window.rootViewController?.view.isUserInteractionEnabled = false
            window.accessibilityElementsHidden = true
            windows[key] = window
        }
        refresh()
    }

    /// Applies the current settings and sets one timer for the next change
    /// of the schedule.
    func refresh() {
        // From sunset to sunrise: today's estimated times stand in for the fixed ones.
        let comfort = SunTimes.schedule(AppSettings.shared.eyeComfort, sunset: DisplaySettings.shared.eyeComfortSunset,
                                        date: Date(), timeZone: .current)
        let minute = Self.minuteNow()
        let tint = DisplayRules.tint(comfort, minute: minute)
        windows = windows.filter { $0.value.windowScene != nil }
        for window in windows.values {
            window.rootViewController?.view.backgroundColor = UIColor(
                red: tint.red, green: tint.green, blue: tint.blue, alpha: tint.alpha
            )
            window.isHidden = tint.alpha <= 0
        }
        timer?.invalidate()
        timer = nil
        if let minutes = DisplayRules.minutesToChange(comfort, minute: minute) {
            let seconds = Double(minutes * 60) - Double(Calendar.current.component(.second, from: Date()))
            timer = Timer.scheduledTimer(withTimeInterval: max(1, seconds), repeats: false) { _ in
                Task { @MainActor in EyeComfortOverlay.shared.refresh() }
            }
        }
    }

    static func minuteNow() -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
    }

    var isShowing: Bool { windows.values.contains { !$0.isHidden } }
}

private final class PassThroughWindow: UIWindow {
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
}

/// Finds the window scene of the view it sits in and puts the eye comfort
/// overlay over it.
struct EyeComfortHost: UIViewRepresentable {
    func makeUIView(context: Context) -> SceneProbe { SceneProbe() }
    func updateUIView(_ view: SceneProbe, context: Context) {}

    final class SceneProbe: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            guard let scene = window?.windowScene else { return }
            Task { @MainActor in EyeComfortOverlay.shared.install(in: scene) }
        }
    }
}
