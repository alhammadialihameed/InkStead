// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// Notes every touch on a window, for the handwriting queue: it waits while
/// the screen is touched (scrolling, zooming, tapping), so reading for search
/// never competes with the person. It never recognizes anything, cancels and
/// delays no touch, and works beside every other gesture.
final class TouchWatcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
    /// Puts one on `window`, once.
    static func install(on window: UIWindow) {
        guard !(window.gestureRecognizers ?? []).contains(where: { $0 is TouchWatcher }) else { return }
        let watcher = TouchWatcher(target: nil, action: nil)
        watcher.cancelsTouchesInView = false
        watcher.delaysTouchesBegan = false
        watcher.delaysTouchesEnded = false
        watcher.delegate = watcher
        window.addGestureRecognizer(watcher)
    }

    private func note() {
        MainActor.assumeIsolated { HandwritingQueue.shared.touched() }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { note() }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { note() }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool { true }
}

/// Installs a `TouchWatcher` on the window of the view it sits in.
struct TouchWatcherHost: UIViewRepresentable {
    func makeUIView(context: Context) -> Probe { Probe() }
    func updateUIView(_ view: Probe, context: Context) {}

    final class Probe: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            isUserInteractionEnabled = false
            if let window { TouchWatcher.install(on: window) }
        }
    }
}
