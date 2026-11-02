// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for the open tabs (M9). They mirror the UniFFI records
// under their own names; only CoreAdapter+Workspace.swift converts.

/// A saved tab: the item's path and the page it was on.
struct WorkspaceTabState: Hashable {
    var path: String
    /// A notebook page id, or a PDF page index as text.
    var page: String?
}

/// This device's tabs, as the core keeps them. `split` and `pip` are
/// indices into `tabs`.
struct WorkspaceState: Equatable {
    var tabs: [WorkspaceTabState] = []
    var active = 0
    var split: Int?
    /// The share of the width of the leading pane, 0.2 to 0.8.
    var splitRatio = 0.5
    var pip: Int?

    static let minRatio = 0.2
    static let maxTabs = 24
    /// The core's id of the first window.
    static let mainWindow = ""
}

/// The open tabs of this device, kept by the core in its private cache.
/// Each window has its own (M9); `WorkspaceState.mainWindow` is the first
/// window, whose tabs were the only ones before there were windows.
protocol WorkspaceBackend: AnyObject {
    func workspace(window: String) -> WorkspaceState
    /// Saves the tabs of a window; returns them as repaired by the core.
    @discardableResult
    func setWorkspace(_ state: WorkspaceState, window: String) -> WorkspaceState
    /// The windows besides the main one that have saved tabs, oldest first.
    func workspaceWindows() -> [String]
    /// Forgets a window the person closed.
    func closeWorkspaceWindow(_ window: String)
}

extension WorkspaceBackend {
    func workspace() -> WorkspaceState { workspace(window: WorkspaceState.mainWindow) }

    @discardableResult
    func setWorkspace(_ state: WorkspaceState) -> WorkspaceState {
        setWorkspace(state, window: WorkspaceState.mainWindow)
    }
}
