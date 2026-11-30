// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// The app lock's window over one scene, and what it keeps out of reach (UI-26). While it holds, its window is the
/// scene's key window and the app's own windows take no touches, focus, text, shortcuts or accessibility actions. That
/// also goes for windows and text fields that come later. Letting go puts back what was there before.
@MainActor
final class AppLockSceneCover {
    /// The InksteadWindow's id.
    let windowID: String
    let window: UIWindow
    private(set) weak var scene: UIWindowScene?
    private(set) var holds = false

    /// An app window under the lock, as it was before.
    private struct Held {
        weak var window: UIWindow?
        var tookTouches: Bool
        var hidElements: Bool
    }

    private var held: [Held] = []
    private weak var keyBefore: UIWindow?
    private weak var responderBefore: UIResponder?
    private var endedEditing = false
    private var saidLocked = false
    nonisolated(unsafe) private var observers: [NSObjectProtocol] = []

    init(scene: UIWindowScene, windowID: String, content: UIViewController) {
        self.scene = scene
        self.windowID = windowID
        window = UIWindow(windowScene: scene)
        // Above the eye comfort tint and every sheet.
        window.windowLevel = .alert + 2
        content.view.backgroundColor = .clear
        window.rootViewController = content
        window.accessibilityViewIsModal = true
    }

    deinit {
        observers.forEach(NotificationCenter.default.removeObserver)
    }

    /// `shows`: the lock screen or the blank cover is up. `holds`: nothing under it may be reached. `locked`: it is the
    /// lock itself, so typing under it ends and VoiceOver moves to it, also when the blank cover was up already.
    func update(shows: Bool, holds: Bool, locked: Bool) {
        if shows { window.isHidden = false }
        if holds { hold() } else { letGo() }
        if holds, locked { endEditing() }
        if shows, locked {
            if !saidLocked {
                saidLocked = true
                UIAccessibility.post(notification: .screenChanged, argument: window.rootViewController?.view)
            }
        } else {
            saidLocked = false
        }
        if !shows { window.isHidden = true }
    }

    // MARK: Holding

    /// The app's own windows: at the normal level. The keyboard, menus and the eye comfort tint are above it.
    private func isAppWindow(_ other: UIWindow) -> Bool {
        other !== window && other.windowScene === scene && other.windowLevel == .normal
    }

    private func hold() {
        if !holds {
            holds = true
            let others = (scene?.windows ?? []).filter(isAppWindow)
            keyBefore = others.first(where: \.isKeyWindow)
            responderBefore = others.lazy.compactMap { Self.firstResponder(in: $0) }.first
            others.forEach(cover)
            observe()
        }
        if !window.isKeyWindow { window.makeKey() }
    }

    private func cover(_ other: UIWindow) {
        guard !held.contains(where: { $0.window === other }) else { return }
        held.append(Held(window: other, tookTouches: other.isUserInteractionEnabled,
                         hidElements: other.accessibilityElementsHidden))
        other.isUserInteractionEnabled = false
        other.accessibilityElementsHidden = true
    }

    /// Ends typing under the lock, so the keyboard goes, and closes the menus that were open. What was typed stays
    /// where it was typed.
    private func endEditing() {
        guard !endedEditing else { return }
        endedEditing = true
        for item in held {
            guard let other = item.window else { continue }
            Self.closeMenus(in: other)
            other.endEditing(true)
        }
    }

    /// The system may draw these in a window of its own, above the lock. Closing one chooses nothing.
    private static func closeMenus(in view: UIView) {
        for interaction in view.interactions {
            (interaction as? UIContextMenuInteraction)?.dismissMenu()
            (interaction as? UIEditMenuInteraction)?.dismissMenu()
        }
        for subview in view.subviews { closeMenus(in: subview) }
    }

    private func letGo() {
        guard holds else { return }
        holds = false
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        for item in held {
            item.window?.isUserInteractionEnabled = item.tookTouches
            item.window?.accessibilityElementsHidden = item.hidElements
        }
        let next = keyBefore.flatMap { $0.windowScene === scene && !$0.isHidden ? $0 : nil }
            ?? held.compactMap(\.window).first { $0.windowScene === scene && !$0.isHidden }
        next?.makeKey()
        // The field that was typed in, if it is still on screen.
        if endedEditing, let responder = responderBefore as? UIView, responder.window != nil, responder.window === next {
            responder.becomeFirstResponder()
        }
        if endedEditing { UIAccessibility.post(notification: .screenChanged, argument: responderBefore as? UIView) }
        held = []
        keyBefore = nil
        responderBefore = nil
        endedEditing = false
    }

    private static func firstResponder(in view: UIView) -> UIResponder? {
        if view.isFirstResponder { return view }
        return view.subviews.lazy.compactMap { firstResponder(in: $0) }.first
    }

    /// Windows and text fields that come while the lock holds: a sheet's field that takes the focus by itself, a window
    /// the app brings to the front.
    private func observe() {
        let center = NotificationCenter.default
        for name in [UIWindow.didBecomeVisibleNotification, UIWindow.didBecomeKeyNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                let other = note.object as? UIWindow
                MainActor.assumeIsolated {
                    guard let self, self.holds, let other, self.isAppWindow(other) else { return }
                    self.cover(other)
                    if !self.window.isKeyWindow { self.window.makeKey() }
                }
            })
        }
        for name in [UITextField.textDidBeginEditingNotification, UITextView.textDidBeginEditingNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: nil) { [weak self] note in
                let field = note.object as? UIView
                MainActor.assumeIsolated {
                    guard let self, self.holds, let field, let other = field.window, self.isAppWindow(other) else { return }
                    field.resignFirstResponder()
                    if !self.window.isKeyWindow { self.window.makeKey() }
                }
            })
        }
    }
}
