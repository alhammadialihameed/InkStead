// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// One tag in the tag tree; `course/biology` sits under `course` (MD-09).
struct TagNode: Identifiable, Hashable {
    var tag: String
    var count: Int
    var children: [TagNode]?

    var id: String { tag }
    var name: String { LibraryPath.lastComponent(tag) }

    /// Builds the tree from the flat list. A parent that has no notes of its
    /// own counts the notes of its children.
    static func tree(_ tags: [TagInfo]) -> [TagNode] {
        var counts: [String: Int] = [:]
        for info in tags { counts[info.tag.lowercased(), default: 0] += info.count }
        var all = Set<String>()
        for tag in counts.keys {
            var current = ""
            for part in tag.split(separator: "/") {
                current = current.isEmpty ? String(part) : current + "/" + part
                all.insert(current)
            }
        }
        func build(_ parent: String?) -> [TagNode] {
            all.filter { tag in
                let p = tag.contains("/") ? LibraryPath.parent(tag) : nil
                return p == parent
            }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            .map { tag in
                let children = build(tag)
                let own = counts[tag] ?? 0
                let count = own > 0 ? own : children.reduce(0) { $0 + $1.count }
                return TagNode(tag: tag, count: count, children: children.isEmpty ? nil : children)
            }
        }
        return build(nil)
    }
}

/// All tags as a tree with counts; tapping one lists its notes.
struct TagsScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(LibraryNavigator.self) private var navigator
    @Environment(\.inkColors) private var colors

    var body: some View {
        let tree = TagNode.tree(store.tags)
        Group {
            if tree.isEmpty {
                InkEmptyState(systemImage: "tag", title: "Use #tags in your notes.")
            } else {
                List(tree, children: \.children) { node in
                    InkTapArea(inList: true) {
                        navigator.push(.tag(node.tag))
                    } label: {
                        HStack {
                            Text(verbatim: "#" + node.name)
                                .foregroundStyle(colors.onSurface)
                            Spacer()
                            Text(node.count, format: .number)
                                .font(.footnote)
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .listRowBackground(colors.surface)
                    .accessibilityIdentifier("tags.tag")
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .navigationTitle(Text("Tags"))
    }
}

/// The notes with a tag, nested tags included.
struct TagItemsScreen: View {
    let tag: String

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var items: [LibraryEntry] = []

    var body: some View {
        List(items) { entry in
            InkTapArea(inList: true) { store.open(entry, from: "#" + tag) } label: { EntryRow(entry: entry) }
                .listRowBackground(colors.surface)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle(Text(verbatim: "#" + tag))
        .task(id: "\(store.revision)|\(tag)") {
            guard let backend = store.backend else { return }
            let tag = tag
            items = await Task.detached(priority: .userInitiated) { (try? backend.items(withTag: tag)) ?? [] }.value
        }
    }
}

/// Recently opened or edited items, newest first (ORG-13, item C2).
struct RecentScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var items: [LibraryEntry] = []
    @State private var isLoaded = false
    @State private var confirmsClear = false
    @State private var cleared = 0

    var body: some View {
        Group {
            if isLoaded, items.isEmpty {
                InkEmptyState(systemImage: "clock", title: "Notes you open show up here.")
            } else {
                List {
                    // Flow 1, 1:recent: what the list is, and that a row can go.
                    Text(lbk: "The last 50 things you opened. Swipe a row to remove it.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .listRowBackground(colors.surface)
                        .listRowSeparator(.hidden)
                    ForEach(items) { entry in
                        InkTapArea(inList: true) { store.open(entry, from: L10n.tr("Recent")) } label: { EntryRow(entry: entry) }
                            .listRowBackground(colors.surface)
                            .swipeActions(edge: .trailing) {
                                InkBarButton(Text(lbk: "Remove from Recent"), systemImage: "minus.circle") {
                                    RecentActivity.remove(entry.path)
                                    items.removeAll { $0.path == entry.path }
                                }
                                .tint(colors.accent)
                            }
                            .accessibilityAction(named: Text(lbk: "Remove from Recent")) {
                                RecentActivity.remove(entry.path)
                                items.removeAll { $0.path == entry.path }
                            }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .navigationTitle(Text("Recent"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                InkBarButton(Text(lbk: "Clear Recent")) { confirmsClear = true }
                    .disabled(items.isEmpty)
                    .accessibilityIdentifier("recent.clear")
            }
        }
        .inkAlert(
            Text(lbk: "Clear Recent?"),
            isPresented: $confirmsClear,
            message: Text(lbk: "The list empties on this device. Your notes stay where they are."),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text(lbk: "Clear Recent"), role: .destructive) {
                    RecentActivity.clear()
                    items = []
                    cleared += 1
                },
            ]
        )
        .task(id: "\(store.revision)-\(cleared)") {
            guard let backend = store.backend else { return }
            let recents = await Task.detached(priority: .userInitiated) { (try? backend.recent(limit: 50)) ?? [] }.value
            items = RecentActivity.visible(RecentActivity.ordered(recents))
            isLoaded = true
        }
    }
}
