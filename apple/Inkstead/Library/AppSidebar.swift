// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// What the iPad sidebar has selected: a place, a folder or a tag.
enum SidebarSelection: Hashable {
    case section(LibrarySection)
    case folder(String)
    case tag(String)
    /// M6: Today, a saved task view, todo.txt or calendar.txt (see KnowledgePlace).
    case knowledge(String)
}

/// The one app sidebar from design/app-frame.md and flow 1: the library switcher, search field, Recent, Pinned,
/// All notes, the folder tree, then under "More" Tags, Voice notes, Study, Tasks, Today and Trash, and the
/// sync card with the settings gear at the bottom.
struct AppSidebar: View {
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void
    let onSettings: () -> Void
    /// Opens Settings at Sync and devices.
    var onSyncSettings: () -> Void = {}
    /// Opens Add a device.
    var onAddDevice: () -> Void = {}

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var layoutDirection

    @State private var showsTags = true
    /// Flow 1: the counts beside Pinned and All notes, from what the
    /// library lists anyway (the pinned items, the items of All notes).
    @State private var counts: [LibrarySection: Int] = [:]
    /// Open tasks of each saved task view (flow 9).
    @State private var viewCounts: [String: Int] = [:]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // The system's sidebar list (HIG: Sidebars): its own rows, section headers, scrolling and, on iOS 26, Liquid
        // Glass. Our rows keep their look and identifiers inside it.
        List {
            Section {
                // Decision 10: the open library on top, its menu switches, adds, shares and manages libraries.
                row(SidebarCollabBlock())
                // Search as a row, as an iOS 26 sidebar shows its search tab; the search page has the field.
                row(SidebarRow(section: .search, isSelected: selection == .section(.search)) { onSelect(.section(.search)) }
                    .keyboardShortcut("f", modifiers: [.command, .shift]))
                rows(LibrarySection.libraryGroup)
            }
            Section {
                row(SidebarFolderList(parent: "", depth: 0, selection: selection, onSelect: onSelect))
            } header: {
                Text("Folders")
            }
            if !store.savedSearches.isEmpty {
                Section {
                    ForEach(store.savedSearches) { saved in
                        row(SidebarSavedSearchRow(saved: saved) {
                            store.openSavedSearch(saved)
                        })
                    }
                } header: {
                    Text(search: "Saved searches")
                }
            }
            // Decision 11: Tags, the tools, Today and Trash under one "More" header.
            Section {
                row(tagsGroup)
                rows(LibrarySection.toolGroup)
                // Flow 9: the saved task views under Tasks, with their open tasks.
                row(SavedTaskViewRows(selection: selection, counts: viewCounts, onSelect: onSelect))
                row(KnowledgeSidebarBlock(selection: selection, onSelect: onSelect))
                rows([.trash])
            } header: {
                Text("More")
            }
            // At the accessibility text sizes the card scrolls with the rest instead of taking half the column (UI-21).
            if typeSize.isAccessibilitySize {
                Section { row(syncCard) }
            }
        }
        .listStyle(.sidebar)
        .environment(\.defaultMinListRowHeight, 0)
        .safeAreaInset(edge: .bottom) {
            if !typeSize.isAccessibilitySize {
                syncCard
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.bottom, Tokens.Spacing.s4)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                BrandHeader()
            }
        }
        // iOS 26 draws the sidebar and its bar in Liquid Glass; iOS 18 gets the sunken token fill.
        .modifier(SidebarFill(color: colors.surfaceSunken))
        .navigationBarTitleDisplayMode(.inline)
        // A saved task view added or removed counts its tasks too.
        .task(id: "\(store.revision)|" + KnowledgeSettings.shared.savedTaskViews.map(\.id).joined(separator: ",")) {
            guard let backend = store.backend else { return }
            let box = UncheckedSendable(backend)
            let views = KnowledgeSettings.shared.savedTaskViews.filter(\.showInSidebar)
            let found = await Task.detached(priority: .utility) { () -> ([LibrarySection: Int], [String: Int]) in
                // Flow 9: Tasks and its saved views count their open tasks.
                let open = ((try? box.value.knowledge?.tasks(TaskQuery())) ?? []).filter { !$0.done }
                var counts: [LibrarySection: Int] = [
                    .pinned: (try? box.value.pinnedItems().count) ?? 0,
                    // Decision 4: every note across the folders, as All notes lists them.
                    .allNotes: AllNotes.count(box.value),
                ]
                if box.value.knowledge != nil { counts[.tasks] = open.count }
                var perView: [String: Int] = [:]
                for view in views {
                    let filters = TaskFilters(view: view)
                    perView[view.id] = open.filter(filters.matches).count
                }
                return (counts, perView)
            }.value
            counts = found.0
            viewCounts = found.1
        }
    }

    private var syncCard: some View {
        SidebarSyncCard(onSettings: onSettings, onSyncSettings: onSyncSettings, onAddDevice: onAddDevice)
    }

    /// The places as rows of the list.
    private func rows(_ sections: [LibrarySection]) -> some View {
        ForEach(sections) { section in
            row(SidebarRow(section: section, isSelected: selection == .section(section), count: count(section)) {
                onSelect(.section(section))
            })
        }
    }

    /// One row of the sidebar list: our row draws its own selection, so the list adds no background or line.
    private func row(_ content: some View) -> some View {
        content
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 1, leading: Tokens.Spacing.s2, bottom: 1, trailing: Tokens.Spacing.s2))
    }

    /// All notes always shows its count (0 too, as in the design); Pinned
    /// only when something is pinned.
    private func count(_ section: LibrarySection) -> Int? {
        switch section {
        case .allNotes: counts[.allNotes]
        case .tasks: counts[.tasks].flatMap { $0 > 0 ? $0 : nil }
        case .pinned: counts[.pinned].flatMap { $0 > 0 ? $0 : nil }
        default: nil
        }
    }

    private var tagsGroup: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                SidebarRow(section: .tags, isSelected: selection == .section(.tags)) { onSelect(.section(.tags)) }
                if !store.tags.isEmpty {
                    InkTapArea {
                        withInkAnimation(Tokens.Motion.disclosure) { showsTags.toggle() }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .rotationEffect(.degrees(showsTags ? PlacesBidi.openDisclosure(layoutDirection) : 0))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel(showsTags ? Text("Hide tags") : Text("Show tags"))
                }
            }
            if showsTags {
                ForEach(TagNode.tree(store.tags)) { node in
                    SidebarTagRow(node: node, depth: 0, selection: selection, onSelect: onSelect)
                }
            }
        }
    }
}

/// The folders in `parent`, each with a disclosure arrow for its own folders.
/// Children load when a folder is opened.
struct SidebarFolderList: View {
    let parent: String
    let depth: Int
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.lumenSidebarRows) private var lumen
    @State private var folders: [LibraryEntry] = []
    @State private var isLoaded = false
    @State private var expandable: Set<String> = []

    var body: some View {
        VStack(alignment: .leading, spacing: lumen ? 0 : 2) {
            if isLoaded, folders.isEmpty, depth == 0 {
                Text("No folders yet")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.vertical, Tokens.Spacing.s1)
            }
            ForEach(folders) { folder in
                SidebarFolderRow(folder: folder, depth: depth, selection: selection, onSelect: onSelect,
                                 canExpand: expandable.contains(folder.path))
            }
        }
        .task(id: "\(store.revision)|\(parent)") {
            guard let backend = store.backend else { return }
            let parent = parent
            let entries = await Task.detached(priority: .utility) {
                ((try? backend.listFolder(parent, sort: SortSpec())) ?? []).filter { $0.kind == .folder }
            }.value
            guard !Task.isCancelled else { return }
            folders = entries
            isLoaded = true
            guard lumen else { return }
            // childCount includes files. Show a disclosure only for actual subfolders.
            var branches = Set<String>()
            for folder in entries where folder.childCount > 0 {
                guard !Task.isCancelled else { return }
                let hasChildren = await Task.detached(priority: .utility) {
                    (try? backend.listFolder(folder.path, sort: SortSpec()).contains { $0.kind == .folder }) == true
                }.value
                if hasChildren { branches.insert(folder.path) }
            }
            if !Task.isCancelled { expandable = branches }
        }
    }
}

private struct SidebarFolderRow: View {
    var controlContrast = LumenControlContrast()
    let folder: LibraryEntry
    let depth: Int
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void

    let canExpand: Bool

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.lumenSidebarRows) private var lumen
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The folder icon's slot grows with the text, so it never covers the name.
    @ScaledMetric(relativeTo: .body) private var glyphWidth: CGFloat = 22
    @State private var isExpanded = false
    @State private var isTargeted = false

    private var isSelected: Bool { selection == .folder(folder.path) }

    @ScaledMetric(relativeTo: .subheadline) private var textSize: CGFloat = 15
    private var rowHeight: CGFloat { Tokens.Size.hitTarget }

    private var labelColor: Color { isSelected ? colors.accent : colors.onSurface }

    var body: some View {
        VStack(alignment: .leading, spacing: lumen ? 0 : 2) {
            HStack(spacing: 0) {
                if lumen {
                    if canExpand {
                        // The glyph and its chevron share one disclosure target.
                        // A second gutter would push every folder name to the right.
                        InkTapArea {
                            withInkAnimation(Tokens.Motion.disclosure) { isExpanded.toggle() }
                        } label: {
                            LumenFolderGlyph(entry: folder)
                                .frame(width: max(rowHeight, glyphWidth + 22), height: max(rowHeight, glyphWidth))
                                .overlay(alignment: .leading) {
                                    Image(systemName: "chevron.forward")
                                        .font(.system(size: 9, weight: .semibold))
                                        .rotationEffect(.degrees(isExpanded ? PlacesBidi.openDisclosure(layoutDirection) : 0))
                                        .foregroundStyle(colors.onSurfaceMuted)
                                        .padding(.leading, 2)
                                }
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(isExpanded ? Text("Collapse") : Text("Expand"))
                        .accessibilityValue(Text(verbatim: folder.name))
                    }
                } else {
                    InkTapArea {
                        withInkAnimation(Tokens.Motion.disclosure) { isExpanded.toggle() }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .rotationEffect(.degrees(isExpanded ? PlacesBidi.openDisclosure(layoutDirection) : 0))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: Tokens.Size.hitTarget, height: rowHeight)
                            .contentShape(Rectangle())
                    }
                    .opacity(folder.childCount > 0 ? 1 : 0)
                    .disabled(folder.childCount == 0)
                    .accessibilityHidden(folder.childCount == 0)
                    .accessibilityLabel(isExpanded ? Text("Collapse") : Text("Expand"))
                }

                InkTapArea { onSelect(.folder(folder.path)) } label: {
                    let stacked = lumen && LumenSidebarLayout.stacksHeader(typeSize)
                    let width = lumen ? LumenSidebarLayout.iconWidth(scaled: glyphWidth, typeSize: typeSize) : glyphWidth
                    Group {
                        if stacked {
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                                HStack(spacing: Tokens.Spacing.s2) {
                                    if !canExpand {
                                        LumenFolderGlyph(entry: folder)
                                            .frame(width: width)
                                    }
                                    Spacer(minLength: 0)
                                    LumenSidebarCount(value: folder.childCount, selected: isSelected)
                                }
                                Text(verbatim: folder.name)
                                    .font(.system(size: textSize, weight: isSelected ? .semibold : .medium))
                                    .lineLimit(wrappingAtLargeSizes: 1)
                                    .minimumScaleFactor(0.75)
                                    .allowsTightening(true)
                            }
                            .padding(.leading, canExpand ? 2 : Tokens.Spacing.s3)
                            .padding(.vertical, Tokens.Spacing.s2)
                        } else {
                            HStack(spacing: Tokens.Spacing.s3) {
                                if !lumen {
                                    FolderGlyph(entry: folder, filled: isTargeted, fallback: labelColor)
                                        .frame(width: width)
                                } else if !canExpand {
                                    LumenFolderGlyph(entry: folder)
                                        .frame(width: width)
                                        .padding(.leading, Tokens.Spacing.s3)
                                }
                                Text(verbatim: folder.name)
                                    .font(lumen ? .system(size: textSize, weight: isSelected ? .semibold : .medium) : .subheadline.weight(.medium))
                                    .lineLimit(wrappingAtLargeSizes: 1)
                                Spacer(minLength: 0)
                                if lumen {
                                    LumenSidebarCount(value: folder.childCount, selected: isSelected)
                                } else if folder.childCount > 0 {
                                    Text(folder.childCount, format: .number.locale(AppSettings.shared.locale))
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(colors.onSurfaceMuted)
                                }
                            }
                            .padding(.leading, lumen && canExpand ? 2 : 0)
                        }
                    }
                    .foregroundStyle(labelColor)
                    .padding(.trailing, lumen ? 14 : Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, minHeight: rowHeight, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                // All notes has no folder tiles now (decision 4), so a folder's own actions are here, as in Files.
                .contextMenu {
                    LooksMenuItems(entry: folder)
                    Divider()
                    InkMenuItemButton(role: .destructive) { store.trash(folder) } label: {
                        Label("Move to trash", systemImage: "trash")
                    }
                    .accessibilityIdentifier("item.trash")
                }
                .accessibilityIdentifier("sidebar.folder")
            }
            .padding(.leading, CGFloat(depth) * Tokens.Spacing.s4)
            // A drop target always keeps the edge, including over the current folder.
            .inkSelected(isTargeted || (lumen && isSelected), in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous),
                         unselectedFill: isSelected && !lumen ? colors.surfaceRaised : Color.clear,
                         selectedFill: lumen && isSelected && !isTargeted ? colors.tintSoft : nil,
                         edgeWidth: isTargeted ? 1.5 : controlContrast.edgeWidth)
            // Dropping items on a sidebar folder moves them (UI-01).
            .dropDestination(for: String.self) { paths, _ in
                var moved = false
                for path in paths where path != folder.path {
                    if let entry = try? store.backend?.item(path), store.move(entry, to: folder.path) != nil {
                        moved = true
                    }
                }
                return moved
            } isTargeted: { isTargeted = $0 }

            if isExpanded && (!lumen || canExpand) {
                SidebarFolderList(parent: folder.path, depth: depth + 1, selection: selection, onSelect: onSelect)
            }
        }
    }
}

struct SidebarTagRow: View {
    var controlContrast = LumenControlContrast()
    let node: TagNode
    let depth: Int
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.layoutDirection) private var layoutDirection
    @State private var isExpanded = false

    private var isSelected: Bool { selection == .tag(node.tag) }

    @Environment(\.lumenSidebarRows) private var lumen

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                InkTapArea {
                    withInkAnimation(Tokens.Motion.disclosure) { isExpanded.toggle() }
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? PlacesBidi.openDisclosure(layoutDirection) : 0))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .opacity(node.children == nil ? 0 : 1)
                .disabled(node.children == nil)
                .accessibilityHidden(node.children == nil)
                .accessibilityLabel(isExpanded ? Text("Collapse") : Text("Expand"))

                InkTapArea { onSelect(.tag(node.tag)) } label: {
                    HStack {
                        Text(verbatim: "#" + node.name)
                            .font(.subheadline)
                            .lineLimit(wrappingAtLargeSizes: 1)
                        Spacer(minLength: 0)
                        Text(node.count, format: .number)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                    .padding(.trailing, Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            .padding(.leading, CGFloat(depth + 1) * Tokens.Spacing.s3)
            .inkSelected(lumen && isSelected, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous),
                         unselectedFill: isSelected && !lumen ? colors.surfaceRaised : Color.clear,
                         selectedFill: colors.tintSoft, edgeWidth: controlContrast.edgeWidth)
            if isExpanded, let children = node.children {
                ForEach(children) { child in
                    SidebarTagRow(node: child, depth: depth + 1, selection: selection, onSelect: onSelect)
                }
            }
        }
    }
}

struct SidebarSavedSearchRow: View {
    let saved: SavedSearchEntry
    let action: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    var body: some View {
        InkTapArea(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: "folder.badge.gearshape")
                    .font(.body)
                    .frame(width: iconWidth)
                Text(verbatim: saved.name)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(wrappingAtLargeSizes: 1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .contextMenu {
            InkMenuItemButton(role: .destructive) {
                store.deleteSavedSearch(id: saved.id)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .accessibilityIdentifier("sidebar.savedSearch")
    }
}

struct SidebarRow: View {
    let section: LibrarySection
    let isSelected: Bool
    /// Flow 1: the number of items beside the name, when known.
    var count: Int?
    let action: () -> Void

    init(section: LibrarySection, isSelected: Bool, count: Int? = nil, action: @escaping () -> Void) {
        self.section = section
        self.isSelected = isSelected
        self.count = count
        self.action = action
    }

    @Environment(\.inkColors) private var colors
    /// The icon's slot grows with the text, so a large icon never covers the name.
    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 24

    var body: some View {
        InkTapArea(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: section.systemImage)
                    .font(.body)
                    .frame(width: iconWidth)
                Text(section.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(wrappingAtLargeSizes: 1)
                Spacer(minLength: 0)
                if let count {
                    Text(count, format: .number.locale(AppSettings.shared.locale))
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(isSelected ? colors.surfaceRaised : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sidebar.\(section.rawValue)")
    }
}

/// The sidebar's own fill and bar color before iOS 26; from iOS 26 the system's glass (HIG: Sidebars, Materials),
/// unless Reduce Transparency is on: Inkstead's own On wins, System follows iOS (InkAccessibilityChoice).
private struct SidebarFill: ViewModifier {
    let color: Color

    @Environment(\.accessibilityReduceTransparency) private var systemReduceTransparency
    @Environment(\.inkReduceTransparency) private var appReduceTransparency
    @Environment(\.inkReduceTransparencyOff) private var appTransparencyOff

    private var solid: Bool {
        InkAccessibilityChoice.resolve(system: systemReduceTransparency, on: appReduceTransparency, off: appTransparencyOff)
    }

    func body(content: Content) -> some View {
        if #available(iOS 26, *), !solid {
            content
        } else {
            content
                .background(color)
                .toolbarBackground(color, for: .navigationBar)
                .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        }
    }
}
