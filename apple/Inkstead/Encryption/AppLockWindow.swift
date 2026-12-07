// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// The lock is the scene's only interactive window while it is showing. A window drawn
/// above the library by itself leaves its editor and commands in the responder chain.
@MainActor
final class AppLockWindow {
    private let window: UIWindow
    private let isolatedWindows = NSMapTable<UIWindow, NSNumber>.weakToStrongObjects()
    private weak var previousKeyWindow: UIWindow?

    init(window: UIWindow, host: UIViewController) {
        self.window = window
        // Above the eye comfort tint and every sheet.
        window.windowLevel = .alert + 2
        window.accessibilityViewIsModal = true
        host.view.backgroundColor = .clear
        host.view.accessibilityViewIsModal = true
        window.rootViewController = host
    }

    func update(covered: Bool, locked: Bool, active: Bool) {
        if covered { window.isHidden = false }
        if locked {
            for other in window.windowScene?.windows ?? [] {
                isolate(other, active: active)
            }
            if active && !window.isKeyWindow { window.makeKey() }
        } else {
            restoreWindows(makeKey: active)
        }
        if !covered { window.isHidden = true }
    }

    func isolate(_ other: UIWindow, active: Bool) {
        guard other !== window, !other.isHidden,
              other.isUserInteractionEnabled || other.isKeyWindow else { return }
        if isolatedWindows.object(forKey: other) == nil {
            isolatedWindows.setObject(NSNumber(value: other.accessibilityElementsHidden), forKey: other)
        }
        if previousKeyWindow == nil && other.isKeyWindow { previousKeyWindow = other }
        other.endEditing(true)
        other.accessibilityElementsHidden = true
        if active && other.isKeyWindow { window.makeKey() }
        other.isHidden = true
    }

    func remove() {
        restoreWindows(makeKey: false)
        window.isHidden = true
    }

    private func restoreWindows(makeKey: Bool) {
        let windows = isolatedWindows.keyEnumerator().allObjects.compactMap { $0 as? UIWindow }
        let restoreKey = previousKeyWindow ?? windows.first { $0.windowLevel == .normal }
        for other in windows {
            other.accessibilityElementsHidden = isolatedWindows.object(forKey: other)?.boolValue ?? false
            other.isHidden = false
        }
        isolatedWindows.removeAllObjects()
        if makeKey {
            previousKeyWindow = nil
            restoreKey?.makeKey()
        } else {
            previousKeyWindow = restoreKey
        }
    }
}
