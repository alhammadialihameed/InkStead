// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation
import Observation

/// An open tab: an item and how its editor was asked to open.
struct OpenTab: Identifiable, Equatable {
    let id = UUID()
    var path: String
    var item: PresentedItem
    /// The notebook page or PDF page to show; follows the editor.
    var page: String?
    /// For the first showing only: a line to scroll to, search hits, the
    /// place the item was opened from.
    var line: Int?
    var origin: String?
    var searchBoxes: [CGRect] = []
    /// Raised when the tab is asked to open again, so its editor reloads.
    var generation = 0

    var title: String {
        if case .notebook(let notebook) = item { return notebook.title }
        return LibraryPath.stem(path)
    }

    var symbol: String {
        switch item {
        case .note: "doc.text"
        case .notebook: "book.closed"
        case .document: "doc.richtext"
        case .knowledge: "tablecells"
        case .file: "doc"
        }
    }
}

extension PresentedItem {
    /// How the library shows an entry in a tab; nil for folders and files
    /// that open in Quick Look.
    @MainActor
    init?(entry: LibraryEntry) {
        switch entry.kind {
        case .folder:
            return nil
        case .note:
            self = .note(path: entry.path, line: nil)
        case .notebook:
            guard let item = entry.notebookItem else { return nil }
            self = .notebook(item)
        case .file:
            if KnowledgeFile.handles(entry.path) {
                self = .knowledge(path: entry.path)
            } else if DocumentKind(fileName: entry.path) != nil {
                self = .document(path: entry.path)
            } else {
                return nil
            }
        }
    }
}

/// A named group of open tabs in the workspace (Flow 13 "Group notes").
struct WorkspaceTabGroup: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var paths: [String]
}

/// Synchronized scroll position broadcast from one split pane to the other ("Scroll together").
struct WorkspaceScrollSync: Equatable {
    let sourceTabID: UUID
    let fraction: Double
    let revision: Int
}

/// The tabs of the workspace (M9): which items are open, which is in front,
/// the one beside it in a split view and the one in the floating window.
/// Every change is saved through the core, which keeps it per device.
@MainActor
@Observable
final class WorkspaceModel {
    private(set) var tabs: [OpenTab] = []
    private(set) var activeID: UUID?
    private(set) var splitID: UUID?
    private(set) var pipID: UUID?
    private(set) var splitRatio = 0.5
    /// Flow 13: link vertical scrolling/paging between the two side-by-side panes.
    private(set) var scrollTogether = false
    private(set) var syncedScroll: WorkspaceScrollSync?
    /// Flow 13: named tab groups for this window.
    private(set) var groups: [WorkspaceTabGroup] = []

    @ObservationIgnored weak var backend: WorkspaceBackend?
    /// The window these tabs belong to (M9): each window keeps its own.
    @ObservationIgnored var window = WorkspaceState.mainWindow
    /// The next item opened goes beside the front tab instead of in front.
    @ObservationIgnored var opensBeside = false
    /// The page each tab's editor shows now, as it follows the editor. Kept
    /// out of `tabs`: changing a tab rebuilds its whole editor, and the page
    /// changes on every page turn (#180).
    @ObservationIgnored private var followedPages: [UUID: String?] = [:]
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var scrollRevision = 0

    init(
        backend: WorkspaceBackend? = nil,
        window: String = WorkspaceState.mainWindow,
        defaults: UserDefaults = .standard
    ) {
        self.backend = backend
        self.window = window
        self.defaults = defaults
    }

    var active: OpenTab? { tab(activeID) }
    var split: OpenTab? { tab(splitID) }
    var pip: OpenTab? { tab(pipID) }

    func tab(_ id: UUID?) -> OpenTab? {
        guard let id else { return nil }
        return tabs.first { $0.id == id }
    }

    private func index(_ id: UUID?) -> Int? {
        guard let id else { return nil }
        return tabs.firstIndex { $0.id == id }
    }

    // MARK: Restoring

    /// Reads the saved tabs. `resolve` turns a saved path into the item to
    /// show, or nil when it can't be opened any more.
    func restore(from backend: WorkspaceBackend, resolve: (String) -> PresentedItem?) {
        self.backend = backend
        let state = backend.workspace(window: window)
        var restored: [OpenTab] = []
        var ids: [Int: UUID] = [:]
        for (i, saved) in state.tabs.enumerated() {
            guard let item = resolve(saved.path) else { continue }
            let tab = OpenTab(path: saved.path, item: item, page: saved.page)
            ids[i] = tab.id
            restored.append(tab)
        }
        tabs = restored
        activeID = ids[state.active] ?? restored.first?.id
        splitID = state.split.flatMap { ids[$0] }
        pipID = state.pip.flatMap { ids[$0] }
        splitRatio = state.splitRatio
        scrollTogether = false
        syncedScroll = nil
        loadGroups()
        pruneGroups()
        if restored.count != state.tabs.count { save() }
    }

    // MARK: Opening and closing

    /// Shows an item in front: its tab if it has one, else a new tab after
    /// the one in front.
    func open(
        _ item: PresentedItem, path: String, page: String? = nil, line: Int? = nil,
        origin: String? = nil, searchBoxes: [CGRect] = []
    ) {
        let beside = opensBeside && activeID != nil
        opensBeside = false
        if let i = tabs.firstIndex(where: { $0.path == path }) {
            // A new request (a line, a page, search hits) reopens the editor.
            if line != nil || page != nil || !searchBoxes.isEmpty {
                tabs[i].item = item
                tabs[i].page = page ?? self.page(of: tabs[i])
                followedPages[tabs[i].id] = nil
                tabs[i].line = line
                tabs[i].origin = origin
                tabs[i].searchBoxes = searchBoxes
                tabs[i].generation += 1
            }
            if beside, tabs[i].id != activeID {
                openBeside(tabs[i].id)
            } else {
                activate(tabs[i].id)
            }
            return
        }
        let tab = OpenTab(path: path, item: item, page: page, line: line, origin: origin, searchBoxes: searchBoxes)
        let at = index(activeID).map { $0 + 1 } ?? tabs.count
        tabs.insert(tab, at: at)
        if beside {
            splitID = tab.id
        } else {
            activeID = tab.id
        }
        trimTabs()
        save()
    }

    /// Brings a tab to the front. The tab beside it swaps sides with the
    /// front one; the floating one lands in front.
    func activate(_ id: UUID) {
        guard tab(id) != nil, id != activeID else { return }
        if id == splitID {
            splitID = activeID
        } else if id == pipID {
            pipID = nil
        }
        activeID = id
        save()
    }

    /// Closes a tab. The tab to its right (else its left) takes its place.
    /// Returns false when no tab is left.
    @discardableResult
    func close(_ id: UUID) -> Bool {
        guard let i = index(id) else { return !tabs.isEmpty }
        let removedPath = tabs[i].path
        tabs.remove(at: i)
        if splitID == id {
            splitID = nil
            scrollTogether = false
            syncedScroll = nil
        }
        if pipID == id { pipID = nil }
        if activeID == id {
            if let beside = splitID {
                // The other side of the split takes the whole screen.
                activeID = beside
                splitID = nil
                scrollTogether = false
                syncedScroll = nil
            } else {
                let candidates = tabs.indices.filter { tabs[$0].id != pipID }
                let next = candidates.first { $0 >= i } ?? candidates.last
                activeID = next.map { tabs[$0].id } ?? tabs.first?.id
                if activeID == pipID { pipID = nil }
            }
        }
        removePathFromGroups(removedPath)
        save()
        return !tabs.isEmpty
    }

    func closeOthers(_ id: UUID) {
        guard let keep = tab(id) else { return }
        tabs.removeAll { $0.id != id }
        activeID = id
        splitID = nil
        pipID = nil
        scrollTogether = false
        syncedScroll = nil
        for i in groups.indices {
            groups[i].paths.removeAll { $0 != keep.path }
        }
        pruneGroups()
        save()
    }

    /// Flow 13: closes every open tab in this window.
    func closeAll() {
        tabs.removeAll()
        activeID = nil
        splitID = nil
        pipID = nil
        scrollTogether = false
        syncedScroll = nil
        followedPages.removeAll()
        groups.removeAll()
        saveGroups()
        save()
    }

    // MARK: Split view and the floating window

    /// Shows a tab beside the one in front.
    func openBeside(_ id: UUID) {
        guard tab(id) != nil else { return }
        if id == activeID {
            // The front tab moves over; the next tab takes the front.
            guard let other = tabs.first(where: { $0.id != id && $0.id != pipID }) else { return }
            activeID = other.id
        }
        if id == pipID { pipID = nil }
        splitID = id
        save()
    }

    func swapSides() {
        guard let splitID, let activeID else { return }
        self.activeID = splitID
        self.splitID = activeID
        save()
    }

    func closeSplit() {
        guard splitID != nil else { return }
        splitID = nil
        scrollTogether = false
        syncedScroll = nil
        save()
    }

    /// Flow 13: link scrolling/paging between the two side-by-side panes.
    func setScrollTogether(_ on: Bool) {
        let next = on && splitID != nil
        guard scrollTogether != next else { return }
        scrollTogether = next
        if !next { syncedScroll = nil }
    }

    func toggleScrollTogether() {
        setScrollTogether(!scrollTogether)
    }

    /// Records a normalized vertical scroll/page position (0...1) from one split pane
    /// so the other split pane can follow when "Scroll together" is active.
    func reportScroll(from tabID: UUID, fraction: Double) {
        guard scrollTogether, splitID != nil, tabID == activeID || tabID == splitID else { return }
        let clamped = min(max(fraction, 0), 1)
        if let last = syncedScroll, last.sourceTabID != tabID, abs(last.fraction - clamped) < 0.001 {
            return
        }
        scrollRevision += 1
        syncedScroll = WorkspaceScrollSync(sourceTabID: tabID, fraction: clamped, revision: scrollRevision)
    }

    /// The scroll fraction this pane should follow from its split partner, if any.
    func peerScrollFraction(for tabID: UUID) -> Double? {
        guard scrollTogether, let sync = syncedScroll, sync.sourceTabID != tabID else { return nil }
        return sync.fraction
    }

    // MARK: Tab groups (Flow 13 "Group notes")

    func group(for path: String) -> WorkspaceTabGroup? {
        groups.first { $0.paths.contains(path) }
    }

    @discardableResult
    func groupTabs(_ tabIDs: [UUID], named rawName: String) -> WorkspaceTabGroup? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        let paths = tabIDs.compactMap { tab($0)?.path }
        guard !paths.isEmpty else { return nil }
        for path in paths {
            removePathFromGroups(path, persist: false)
        }
        let group = WorkspaceTabGroup(name: name, paths: paths)
        groups.append(group)
        saveGroups()
        return group
    }

    func addTab(_ id: UUID, toGroup groupID: UUID) {
        guard let target = tab(id), let groupIndex = groups.firstIndex(where: { $0.id == groupID }) else { return }
        removePathFromGroups(target.path, persist: false)
        if !groups[groupIndex].paths.contains(target.path) {
            groups[groupIndex].paths.append(target.path)
        }
        saveGroups()
    }

    func removeTabFromGroup(_ id: UUID) {
        guard let target = tab(id) else { return }
        removePathFromGroups(target.path)
    }

    func renameGroup(_ groupID: UUID, to rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, let index = groups.firstIndex(where: { $0.id == groupID }) else { return }
        groups[index].name = name
        saveGroups()
    }

    func ungroup(_ groupID: UUID) {
        groups.removeAll { $0.id == groupID }
        saveGroups()
    }

    @discardableResult
    func closeGroup(_ groupID: UUID) -> Bool {
        guard let group = groups.first(where: { $0.id == groupID }) else { return !tabs.isEmpty }
        let ids = tabs.filter { group.paths.contains($0.path) }.map(\.id)
        for id in ids {
            _ = close(id)
        }
        groups.removeAll { $0.id == groupID }
        saveGroups()
        return !tabs.isEmpty
    }

    /// Floats a tab in the picture-in-picture window.
    func float(_ id: UUID) {
        guard tab(id) != nil else { return }
        if id == activeID {
            guard let other = tabs.first(where: { $0.id != id }) else { return }
            if other.id == splitID {
                activeID = other.id
                splitID = nil
            } else {
                activeID = other.id
            }
        }
        if id == splitID { splitID = nil }
        pipID = id
        save()
    }

    func closeFloating() {
        guard pipID != nil else { return }
        pipID = nil
        save()
    }

    func canFloat(_ id: UUID) -> Bool { tabs.count > 1 && id != pipID }
    func canOpenBeside(_ id: UUID) -> Bool { tabs.count > 1 && id != splitID }

    /// The leading pane's share of the width; saved when `save` is true.
    func setSplitRatio(_ ratio: Double, save shouldSave: Bool) {
        splitRatio = min(max(ratio, WorkspaceState.minRatio), 1 - WorkspaceState.minRatio)
        if shouldSave { save() }
    }

    // MARK: Following the items

    /// The page an editor shows now, so the tab reopens there.
    func notePage(_ id: UUID, page: String?) {
        guard let i = index(id), self.page(of: tabs[i]) != page else { return }
        followedPages[id] = .some(page)
        save()
    }

    /// The page `tab`'s editor shows now: the one it followed to, else the
    /// one it opened on.
    func page(of tab: OpenTab) -> String? {
        if let followed = followedPages[tab.id] { return followed }
        return tab.page
    }

    /// An item, or a folder holding items, was renamed or moved.
    func moved(from: String, to: String) {
        var changed = false
        for i in tabs.indices where LibraryPath.isInside(tabs[i].path, folder: from) && !from.isEmpty {
            tabs[i].path = to + tabs[i].path.dropFirst(from.count)
            if case .note(_, let line) = tabs[i].item { tabs[i].item = .note(path: tabs[i].path, line: line) }
            if case .document = tabs[i].item { tabs[i].item = .document(path: tabs[i].path) }
            if case .knowledge = tabs[i].item { tabs[i].item = .knowledge(path: tabs[i].path) }
            changed = true
        }
        var groupsChanged = false
        for gi in groups.indices {
            for pi in groups[gi].paths.indices where LibraryPath.isInside(groups[gi].paths[pi], folder: from) && !from.isEmpty {
                groups[gi].paths[pi] = to + groups[gi].paths[pi].dropFirst(from.count)
                groupsChanged = true
            }
        }
        if groupsChanged { saveGroups() }
        if changed { save() }
    }

    // MARK: Saving

    var state: WorkspaceState {
        WorkspaceState(
            tabs: tabs.map { WorkspaceTabState(path: $0.path, page: page(of: $0)) },
            active: index(activeID) ?? 0,
            split: index(splitID),
            splitRatio: splitRatio,
            pip: index(pipID)
        )
    }

    private func trimTabs() {
        while tabs.count > WorkspaceState.maxTabs {
            let onScreen: Set<UUID?> = [activeID, splitID, pipID]
            guard let drop = tabs.firstIndex(where: { !onScreen.contains($0.id) }) else { break }
            tabs.remove(at: drop)
        }
    }

    private var groupsKey: String { "workspace.groups.\(window)" }

    private func loadGroups() {
        guard let data = defaults.data(forKey: groupsKey),
              let decoded = try? JSONDecoder().decode([WorkspaceTabGroup].self, from: data) else {
            groups = []
            return
        }
        groups = decoded
    }

    private func saveGroups() {
        if groups.isEmpty {
            defaults.removeObject(forKey: groupsKey)
        } else if let data = try? JSONEncoder().encode(groups) {
            defaults.set(data, forKey: groupsKey)
        }
    }

    private func removePathFromGroups(_ path: String, persist: Bool = true) {
        var changed = false
        for i in groups.indices {
            let before = groups[i].paths.count
            groups[i].paths.removeAll { $0 == path }
            if groups[i].paths.count != before { changed = true }
        }
        let beforeGroups = groups.count
        groups.removeAll { $0.paths.isEmpty }
        if groups.count != beforeGroups { changed = true }
        if changed && persist { saveGroups() }
    }

    private func pruneGroups() {
        let openPaths = Set(tabs.map(\.path))
        for i in groups.indices {
            groups[i].paths.removeAll { !openPaths.contains($0) }
        }
        groups.removeAll { $0.paths.isEmpty }
        saveGroups()
    }

    private func save() {
        guard let backend else { return }
        let saved = Perf.measure("workspace: save") { backend.setWorkspace(state, window: window) }
        // Runs on every page change: setting an observed value, even to what it was, rebuilds every view
        // that reads it (the split's panes and both editors).
        if saved.splitRatio != splitRatio { splitRatio = saved.splitRatio }
    }
}
