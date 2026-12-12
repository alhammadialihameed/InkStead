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

/// Pure helpers for tag rename and merge UI validation.
enum TagActions {
    static func clean(_ raw: String) -> String {
        LibraryStore.cleanTagInput(raw)
    }

    /// Tags that `sourceTag` can be merged into (excludes itself and its descendants).
    static func mergeTargets(for sourceTag: String, from tags: [TagInfo]) -> [TagInfo] {
        let sourceKey = clean(sourceTag).precomposedStringWithCanonicalMapping.lowercased()
        guard !sourceKey.isEmpty else { return [] }
        return tags
            .filter { info in
                let key = clean(info.tag).precomposedStringWithCanonicalMapping.lowercased()
                return !key.isEmpty && key != sourceKey && !key.hasPrefix(sourceKey + "/")
            }
            .sorted { $0.tag.localizedStandardCompare($1.tag) == .orderedAscending }
    }
}

/// Sheet for picking an existing tag to merge `sourceTag` into (flow 3).
struct MergeTagSheet: View {
    let sourceTag: String
    let onMerge: (String) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    private var targets: [TagInfo] {
        TagActions.mergeTargets(for: sourceTag, from: store.tags)
    }

    var body: some View {
        NavigationStack {
            Group {
                if targets.isEmpty {
                    InkEmptyState(systemImage: "tag", title: "No other tags to merge into.")
                } else {
                    List(targets) { target in
                        InkTapArea(inList: true) {
                            onMerge(target.tag)
                            dismiss()
                        } label: {
                            HStack {
                                Text(verbatim: "#" + target.tag)
                                    .foregroundStyle(colors.onSurface)
                                Spacer()
                                Text(target.count, format: .number)
                                    .font(.footnote)
                                    .foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                        .listRowBackground(colors.surface)
                        .accessibilityIdentifier("tags.mergeTarget")
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(colors.surface)
            .navigationTitle(Text("Merge tags"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("tags.mergeSheet")
    }
}

private struct TagActionTarget: Identifiable {
    let tag: String
    var id: String { tag }
}

/// All tags as a tree with counts; tapping one lists its notes.
struct TagsScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(LibraryNavigator.self) private var navigator
    @Environment(\.inkColors) private var colors

    @State private var renamingTag: String?
    @State private var renameText = ""
    @State private var removingTag: TagActionTarget?
    @State private var mergingTag: TagActionTarget?

    var body: some View {
        let tree = TagNode.tree(store.tags)
        Group {
            if tree.isEmpty {
                InkEmptyState(systemImage: "tag", title: "Use #tags in your notes.")
            } else if LumenKnowledge.isOn {
                lumenList(tree)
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
                    .contextMenu { tagMenu(node) }
                    .listRowBackground(colors.surface)
                    .accessibilityIdentifier("tags.tag")
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LumenKnowledge.isOn && !tree.isEmpty ? colors.surfaceGrouped : colors.surface)
        .navigationTitle(Text("Tags"))
        .inkAlert(
            Text("Rename tag"),
            isPresented: Binding(get: { renamingTag != nil }, set: { if !$0 { renamingTag = nil } }),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { renamingTag = nil },
                InkAlertAction(Text("Rename")) {
                    guard let oldTag = renamingTag else { return }
                    renamingTag = nil
                    store.renameTag(oldTag, to: renameText)
                },
            ],
            field: AnyView(
                InkTextField(Text("Tag"), text: $renameText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("tags.renameField")
            )
        )
        .onChange(of: LumenAccess(store)) { removingTag = nil }
        .sheet(item: $removingTag) { target in
            let access = LumenAccess(store)
            if !access.locked {
                LumenTagRemoval(tag: target.tag).id(access).environment(store).inkThemed()
            }
        }
        .sheet(item: $mergingTag) { target in
            MergeTagSheet(sourceTag: target.tag) { destination in
                store.mergeTags(from: target.tag, into: destination)
            }
            .environment(store)
            .inkThemed()
        }
    }
}

extension TagsScreen {
    /// Rename and merge, as a tag's menu.
    @ViewBuilder
    fileprivate func tagMenu(_ node: TagNode) -> some View {
        InkMenuItemButton {
            renameText = node.tag
            renamingTag = node.tag
        } label: {
            Label("Rename tag…", systemImage: "pencil")
        }
        if !TagActions.mergeTargets(for: node.tag, from: store.tags).isEmpty {
            InkMenuItemButton {
                mergingTag = TagActionTarget(tag: node.tag)
            } label: {
                Label("Merge tags…", systemImage: "arrow.triangle.merge")
            }
        }
    }

    /// Lumen (LumenFlags.knowledge): every tag on one card, nested tags under their parent (board `kg-tag`).
    fileprivate func lumenList(_ tree: [TagNode]) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                let lines = LumenTagLine.lines(tree)
                ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                    InkTapArea { navigator.push(.tag(line.node.tag)) } label: { LumenTagRow(line: line) }
                        .contextMenu {
                            tagMenu(line.node)
                            InkMenuItemButton(role: .destructive) {
                                removingTag = TagActionTarget(tag: line.node.tag)
                            } label: {
                                Label(LumenKnowledgeStrings.tr("Remove tag…"), systemImage: "tag.slash")
                            }
                            .accessibilityIdentifier("tags.removeEverywhere")
                        }
                        .accessibilityIdentifier("tags.tag")
                    if index < lines.count - 1 {
                        Rectangle().fill(colors.outline).frame(height: 0.5)
                            .padding(.leading, 14 + 28)
                            .accessibilityHidden(true)
                    }
                }
            }
            .lumenCard(radius: 24, padding: nil)
            .padding(Tokens.Spacing.s4)
            Text(verbatim: LumenKnowledgeStrings.tr("Nested tags like #physics/thermo count toward #physics. Search finds them with tag:physics."))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, Tokens.Spacing.s6)
                .padding(.bottom, Tokens.Spacing.s4)
                .accessibilityIdentifier("tags.nestedHint")
        }
        .accessibilityIdentifier("tags.list")
    }
}

/// The notes with a tag, nested tags included.
struct TagItemsScreen: View {
    let tag: String
    /// When opened from a note (tag sheet), enables "Remove from this note".
    var notePath: String? = nil
    /// Called when the displayed tag is renamed or merged (nil when removed from the open note).
    var onTagChanged: ((String?) -> Void)? = nil
    /// Called after a core tag edit that may have modified the open note on disk.
    var onNoteChanged: (() -> Void)? = nil

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var activeTag: String
    @State private var items: [LibraryEntry] = []
    @State private var renaming = false
    @State private var renameText = ""
    @State private var merging = false

    init(
        tag: String,
        notePath: String? = nil,
        onTagChanged: ((String?) -> Void)? = nil,
        onNoteChanged: (() -> Void)? = nil
    ) {
        self.tag = tag
        self.notePath = notePath
        self.onTagChanged = onTagChanged
        self.onNoteChanged = onNoteChanged
        _activeTag = State(initialValue: TagActions.clean(tag))
    }

    private var mergeTargets: [TagInfo] {
        TagActions.mergeTargets(for: activeTag, from: store.tags)
    }

    var body: some View {
        List(items) { entry in
            InkTapArea(inList: true) { store.open(entry, from: "#" + activeTag) } label: {
                // Lumen (LumenFlags.knowledge): the library's Lumen rows.
                if LumenKnowledge.isOn { LumenEntryRow(entry: entry) } else { EntryRow(entry: entry) }
            }
                .contextMenu {
                    if entry.kind == .note {
                        InkMenuItemButton(role: .destructive) {
                            if store.removeTag(activeTag, fromNote: entry.path) {
                                if entry.path == notePath { onNoteChanged?() }
                            }
                        } label: {
                            Label("Remove from this note", systemImage: "minus.circle")
                        }
                    }
                }
                .listRowBackground(colors.surface)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(colors.surface)
        .navigationTitle(Text(verbatim: "#" + activeTag))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                InkMenuButton {
                    InkMenuItemButton {
                        renameText = activeTag
                        renaming = true
                    } label: {
                        Label("Rename tag…", systemImage: "pencil")
                    }
                    .accessibilityIdentifier("tag.rename")
                    if !mergeTargets.isEmpty {
                        InkMenuItemButton {
                            merging = true
                        } label: {
                            Label("Merge tags…", systemImage: "arrow.triangle.merge")
                        }
                        .accessibilityIdentifier("tag.merge")
                    }
                    if let notePath {
                        Divider()
                        InkMenuItemButton(role: .destructive) {
                            if store.removeTag(activeTag, fromNote: notePath) {
                                onNoteChanged?()
                                onTagChanged?(nil)
                            }
                        } label: {
                            Label("Remove from this note", systemImage: "minus.circle")
                        }
                        .accessibilityIdentifier("tag.removeFromNote")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel(Text("Tag actions"))
                .accessibilityIdentifier("tag.actions")
            }
        }
        .inkAlert(
            Text("Rename tag"),
            isPresented: $renaming,
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text("Rename")) {
                    let cleaned = TagActions.clean(renameText)
                    if store.renameTag(activeTag, to: cleaned) != nil {
                        activeTag = cleaned
                        onNoteChanged?()
                        onTagChanged?(cleaned)
                    }
                },
            ],
            field: AnyView(
                InkTextField(Text("Tag"), text: $renameText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityIdentifier("tag.renameField")
            )
        )
        .sheet(isPresented: $merging) {
            MergeTagSheet(sourceTag: activeTag) { destination in
                if store.mergeTags(from: activeTag, into: destination) != nil {
                    activeTag = destination
                    onNoteChanged?()
                    onTagChanged?(destination)
                }
            }
            .environment(store)
            .inkThemed()
        }
        .onChange(of: tag) { _, newTag in
            activeTag = TagActions.clean(newTag)
        }
        .task(id: "\(store.revision)|\(activeTag)") {
            guard let backend = store.backend else { return }
            let queryTag = activeTag
            items = await Task.detached(priority: .userInitiated) { (try? backend.items(withTag: queryTag)) ?? [] }.value
        }
    }
}

/// Recently opened or edited items, newest first (ORG-13, item C2).
struct RecentScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var items: [LibraryEntry] = []
    @State private var isLoaded = false
    @State private var activityRevision = 0

    var body: some View {
        Group {
            if isLoaded, items.isEmpty {
                InkEmptyState(systemImage: "clock", title: "Notes you open show up here.")
            } else {
                List(items) { entry in
                    InkTapArea(inList: true) { store.open(entry, from: L10n.tr("Recent")) } label: { EntryRow(entry: entry) }
                        .listRowBackground(colors.surface)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .navigationTitle(Text("Recent"))
        .toolbar {
            if !items.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    InkBarButton("Clear Recent") {
                        RecentActivity.clear()
                        items = []
                    }
                    .accessibilityIdentifier("recent.clear")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: RecentActivity.changedNotification).receive(on: RunLoop.main)) { _ in
            activityRevision += 1
        }
        .task(id: "\(store.revision)|\(activityRevision)") {
            guard let backend = store.backend else { return }
            let recents = await Task.detached(priority: .userInitiated) { (try? backend.recent(limit: 50)) ?? [] }.value
            guard !Task.isCancelled else { return }
            items = RecentActivity.visible(recents)
            isLoaded = true
        }
    }
}
