// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The open tabs as the stub core keeps them: in memory, repaired the way
// the core repairs them (no repeats, indices in range, one tab in one
// place, the ratio clamped).

private var stubWorkspaces: [ObjectIdentifier: WorkspaceState] = [:]

extension WorkspaceState {
    func repaired() -> WorkspaceState {
        var kept: [WorkspaceTabState] = []
        var remap: [Int?] = []
        for tab in tabs {
            if tab.path.isEmpty {
                remap.append(nil)
            } else if let at = kept.firstIndex(where: { $0.path == tab.path }) {
                remap.append(at)
            } else {
                remap.append(kept.count)
                kept.append(tab)
            }
        }
        func moved(_ i: Int?) -> Int? {
            guard let i, remap.indices.contains(i) else { return nil }
            return remap[i]
        }
        kept = Array(kept.prefix(Self.maxTabs))
        let n = kept.count
        let active = moved(active).flatMap { $0 < n ? $0 : nil } ?? 0
        let split = moved(split).flatMap { $0 < n && $0 != active ? $0 : nil }
        let pip = moved(pip).flatMap { $0 < n && $0 != active && $0 != split ? $0 : nil }
        let ratio = splitRatio.isFinite ? min(max(splitRatio, Self.minRatio), 1 - Self.minRatio) : 0.5
        return WorkspaceState(tabs: kept, active: active, split: split, splitRatio: ratio, pip: pip)
    }
}

extension StubLibraryBackend: WorkspaceBackend {
    func workspace() -> WorkspaceState {
        locked { stubWorkspaces[ObjectIdentifier(self)] ?? WorkspaceState() }
    }

    func setWorkspace(_ state: WorkspaceState) -> WorkspaceState {
        let repaired = state.repaired()
        locked { stubWorkspaces[ObjectIdentifier(self)] = repaired }
        return repaired
    }
}
