// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

extension EnvironmentValues {
    /// The editor built by `EditorWarmUp`, which nobody sees: it shows no tip and does none of the
    /// work of closing a notebook.
    @Entry var isEditorWarmUp = false
}

/// The first notebook opened after a launch took about 200 ms more than the next ones (#183): the
/// Swift runtime looked up the protocol conformances and generic type metadata of the editor's
/// SwiftUI views for the first time in the process. Once the launch's deferred work is done, the
/// editor is built once on an empty notebook of an in-memory stub library with a store of its own,
/// out of sight, and taken down again two frames later, so those lookups are cached before the first
/// real open. It waits for a quiet moment: on the iPhone simulator the build takes 240 to 280 ms on the main
/// thread, a frame nobody should feel while scrolling or tapping.
@MainActor
enum EditorWarmUp {
    private static var host: UIViewController?

    /// The editor is built and not yet taken down (for the tests).
    static var isRunning: Bool { host != nil }
    /// How often the editor was built (for the tests: it stands for only two frames).
    private(set) static var builds = 0
    private static var waiting = false
    /// Built once in this process (the runtime's lookups stay cached).
    private static var didBuild = false
    /// The stub notebook of the editor built last, whose settings are removed with it.
    private static var stubNotebookID: String?

    /// Lets each test start as if nothing was built yet.
    static func forgetForTests() { didBuild = false }
    /// Waiting for a quiet moment, or built and not yet taken down (for the tests).
    static var isBusy: Bool { waiting || host != nil }

    /// Builds the editor once no finger or pen has touched the screen for `quiet`, checking once a second;
    /// gives up after `attempts` checks, or as soon as `skip` says the editor is no longer needed.
    static func runWhenIdle(quiet: Duration = .seconds(2), attempts: Int = 30, skip: @escaping () -> Bool) {
        // Once per process; and not for VoiceOver or Switch Control, whose users would meet the extra
        // work at a moment they did not choose.
        guard !didBuild, !waiting, !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isSwitchControlRunning else { return }
        TouchWatch.install()
        waiting = true
        attempt(quiet: quiet, left: attempts, skip: skip)
    }

    private static func attempt(quiet: Duration, left: Int, skip: @escaping () -> Bool) {
        guard left > 0, !skip() else {
            waiting = false
            return
        }
        if TouchWatch.isQuiet(for: quiet) {
            waiting = false
            Perf.measure("launch: warm editor") { run() }
            return
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            attempt(quiet: quiet, left: left - 1, skip: skip)
        }
    }

    static func run() {
        guard host == nil,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) else { return }
        let library = StubLibraryBackend()
        guard let notebook = try? library.createNotebook(title: "Warm-up"),
              let model = try? NotebookEditorModel(library: library, notebookID: notebook.id) else { return }
        stubNotebookID = notebook.id
        let controller = UIHostingController(
            rootView: NotebookEditorView(model: model, backTitle: Text(verbatim: ""), onClose: {})
                .inkThemed()
                .environment(\.isEditorWarmUp, true)
                // A store of its own on the stub library: the title bar's presence views need one, and
                // the editor's hooks then change nothing of the real library's.
                .environment(LibraryStore(backend: library))
        )
        guard let view = controller.view else { return }
        view.frame = window.bounds
        view.alpha = 0
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        host = controller
        builds += 1
        didBuild = true
        window.insertSubview(view, at: 0)
        view.layoutIfNeeded()
        FrameClock.shared.inFrameAfterNext {
            view.removeFromSuperview()
            host = nil
            // The editor remembers each notebook's page and layer under its id: nothing of the stub's stays.
            if let id = stubNotebookID {
                for key in UserDefaults.standard.dictionaryRepresentation().keys where key.contains(id) {
                    UserDefaults.standard.removeObject(forKey: key)
                }
                stubNotebookID = nil
            }
        }
    }
}

/// Notes when fingers and pens touch the window, without taking part in any gesture: it never begins,
/// recognizes alongside everything, cancels and delays no touches.
@MainActor
private final class TouchWatch: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private static var installed: TouchWatch?
    private static var lastTouch = ContinuousClock.now
    private static var touching = 0

    static func install() {
        guard installed?.view == nil,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) else { return }
        let watch = TouchWatch()
        window.addGestureRecognizer(watch)
        installed = watch
    }

    static func isQuiet(for quiet: Duration) -> Bool {
        touching == 0 && ContinuousClock.now - lastTouch >= quiet
    }

    init() {
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        Self.touching += touches.count
        Self.lastTouch = .now
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        Self.lastTouch = .now
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        lifted(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        lifted(touches)
    }

    private func lifted(_ touches: Set<UITouch>) {
        Self.touching = max(0, Self.touching - touches.count)
        Self.lastTouch = .now
        if Self.touching == 0 { state = .failed }
    }

    /// Taken out of a touch by UIKit: counted as a touch just now, so the quiet starts again.
    override func reset() {
        Self.touching = 0
        Self.lastTouch = .now
    }

    override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    nonisolated func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool { true }
}
