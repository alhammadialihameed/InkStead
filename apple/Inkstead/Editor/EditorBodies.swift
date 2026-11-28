// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// How often SwiftUI ran the bodies of the views around an open notebook, for the tests that keep a
/// page change (each page a scroll passes) from rebuilding the editor (EditorPageChangeTests; on
/// Android `EditorCompositions`). Debug builds only: in Release `ran` does nothing.
@MainActor
enum EditorBodies {
    enum Part: CaseIterable {
        /// `WorkspaceScreen`: the tab strip and the panes.
        case workspace
        /// `WorkspaceTabEditor`: one tab's editor host.
        case tab
        /// `NotebookEditorScreen`: opens the notebook and holds its model.
        case screen
        /// `NotebookEditorView`: the whole editor (title bar, page, tray, panel).
        case editor
        /// `EditorPageHooks`: what follows the open page; runs on every page change.
        case pageHooks
    }

    #if DEBUG
    private(set) static var counts: [Part: Int] = [:]
    /// The model of the editor opened last, for a test that hosts the whole workspace.
    static weak var lastModel: NotebookEditorModel?

    static func count(_ part: Part) -> Int { counts[part] ?? 0 }
    #endif

    /// Called at the top of a counted body (`let _ = EditorBodies.ran(.editor)`).
    @inline(__always)
    static func ran(_ part: Part) {
        #if DEBUG
        counts[part, default: 0] += 1
        #endif
    }
}

/// Splits of the frame in which a page becomes live (#180: 51 to 53 ms on the simulator, budgets.md), off unless the
/// app is started with `-perf.pageSplits`, so a device trace can measure the same build with and without them. Not to
/// be turned on for everyone without those numbers.
enum PerfSplits {
    static let pageSplits = ProcessInfo.processInfo.arguments.contains("-perf.pageSplits")
}
