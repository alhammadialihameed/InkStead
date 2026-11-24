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
/// real open.
@MainActor
enum EditorWarmUp {
    private static var host: UIViewController?

    /// The editor is built and not yet taken down (for the tests).
    static var isRunning: Bool { host != nil }

    static func run() {
        guard host == nil,
              let window = UIApplication.shared.connectedScenes
                .compactMap({ $0 as? UIWindowScene })
                .flatMap(\.windows)
                .first(where: \.isKeyWindow) else { return }
        let library = StubLibraryBackend()
        guard let notebook = try? library.createNotebook(title: "Warm-up"),
              let model = try? NotebookEditorModel(library: library, notebookID: notebook.id) else { return }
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
        window.insertSubview(view, at: 0)
        view.layoutIfNeeded()
        FrameClock.shared.inFrameAfterNext {
            view.removeFromSuperview()
            host = nil
        }
    }
}
