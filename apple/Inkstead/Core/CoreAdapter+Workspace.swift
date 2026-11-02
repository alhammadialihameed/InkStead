// SPDX-License-Identifier: GPL-3.0-or-later

// The core's open tabs (M9), adapted to WorkspaceTypes.swift. Compiled only
// when the core framework is linked; otherwise StubWorkspace.swift stands in.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension WorkspaceState {
    init(_ w: Workspace) {
        self.init(
            tabs: w.tabs.map { WorkspaceTabState(path: $0.path, page: $0.page) },
            active: Int(w.active),
            split: w.split.map(Int.init),
            splitRatio: Double(w.splitRatio),
            pip: w.pip.map(Int.init)
        )
    }

    var core: Workspace {
        Workspace(
            tabs: tabs.map { WorkspaceTab(path: $0.path, page: $0.page) },
            active: UInt32(max(active, 0)),
            split: split.map { UInt32(max($0, 0)) },
            splitRatio: Float(splitRatio),
            pip: pip.map { UInt32(max($0, 0)) }
        )
    }
}

extension CoreLibraryBackend: WorkspaceBackend {
    func workspace(window: String) -> WorkspaceState {
        (try? library.windowWorkspace(window: window)).map(WorkspaceState.init) ?? WorkspaceState()
    }

    func setWorkspace(_ state: WorkspaceState, window: String) -> WorkspaceState {
        (try? library.setWindowWorkspace(window: window, workspace: state.core)).map(WorkspaceState.init) ?? state
    }

    func workspaceWindows() -> [String] {
        library.workspaceWindows()
    }

    func closeWorkspaceWindow(_ window: String) {
        try? library.closeWorkspaceWindow(window: window)
    }
}
#endif
