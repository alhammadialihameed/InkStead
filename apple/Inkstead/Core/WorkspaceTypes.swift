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
}

/// The open tabs of this device, kept by the core in its private cache.
protocol WorkspaceBackend: AnyObject {
    func workspace() -> WorkspaceState
    /// Saves the tabs; returns them as repaired by the core.
    @discardableResult
    func setWorkspace(_ state: WorkspaceState) -> WorkspaceState
}
