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
    /// stronger lines (UI-22).
    private(set) var increaseContrast: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        toolbar = DisplayRules.parseToolbar(defaults.string(forKey: Self.toolbarKey), choices: Self.toolbarChoices)
        // `-ui.eink YES` as a launch argument lands here too.
        eink = defaults.bool(forKey: Self.einkKey)
        increaseContrast = defaults.bool(forKey: Self.contrastKey)
        UIView.setAnimationsEnabled(!eink)
    }

    func setIncreaseContrast(_ on: Bool) {
        increaseContrast = on
        defaults.set(on, forKey: Self.contrastKey)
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
        let comfort = AppSettings.shared.eyeComfort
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
