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

    @State private var showsTags = true
    /// Flow 1: the counts beside Pinned and All notes, from what the
    /// library lists anyway (the pinned items, the items of All notes).
    @State private var counts: [LibrarySection: Int] = [:]
    /// Open tasks of each saved task view (flow 9).
    @State private var viewCounts: [String: Int] = [:]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    // Decision 10: the open library on top, its menu switches, adds, shares and manages libraries.
                    SidebarCollabBlock()
                    SidebarSearchButton(isSelected: selection == .section(.search)) { onSelect(.section(.search)) }
                    group(LibrarySection.libraryGroup)
                    foldersGroup
                    // Decision 11: Tags, the tools, Today and Trash under one "More" header.
                    VStack(alignment: .leading, spacing: 2) {
                        SidebarHeader(title: "More")
                        tagsGroup
                    }
                    VStack(spacing: 2) {
                        group(LibrarySection.toolGroup)
                        // Flow 9: the saved task views under Tasks, with their open tasks.
                        SavedTaskViewRows(selection: selection, counts: viewCounts, onSelect: onSelect)
                    }
                    KnowledgeSidebarBlock(selection: selection, onSelect: onSelect)
                    group([.trash])
                    if typeSize.isAccessibilitySize { syncCard }
                }
                .padding(.top, Tokens.Spacing.s2)
            }
            .scrollBounceBehavior(.basedOnSize)

            // At the accessibility text sizes the card scrolls with the rest
            // instead of taking half the column (UI-21).
            if !typeSize.isAccessibilitySize { syncCard }
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.bottom, Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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

    private func group(_ sections: [LibrarySection]) -> some View {
        VStack(spacing: 2) {
            ForEach(sections) { section in
                SidebarRow(section: section, isSelected: selection == .section(section), count: count(section)) {
                    onSelect(.section(section))
                }
            }
        }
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

    private var foldersGroup: some View {
        VStack(alignment: .leading, spacing: 2) {
            SidebarHeader(title: "Folders")
            SidebarFolderList(parent: "", depth: 0, selection: selection, onSelect: onSelect)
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
                            .rotationEffect(.degrees(showsTags ? 90 : 0))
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

private struct SidebarHeader: View {
    let title: LocalizedStringKey

    @Environment(\.inkColors) private var colors

    var body: some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(colors.onSurfaceMuted)
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.bottom, Tokens.Spacing.s1)
            .accessibilityAddTraits(.isHeader)
    }
}

/// The folders in `parent`, each with a disclosure arrow for its own folders.
/// Children load when a folder is opened.
private struct SidebarFolderList: View {
    let parent: String
    let depth: Int
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var folders: [LibraryEntry] = []
    @State private var isLoaded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if isLoaded, folders.isEmpty, depth == 0 {
                Text("No folders yet")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.vertical, Tokens.Spacing.s1)
            }
            ForEach(folders) { folder in
                SidebarFolderRow(folder: folder, depth: depth, selection: selection, onSelect: onSelect)
            }
        }
        .task(id: "\(store.revision)|\(parent)") {
            guard let backend = store.backend else { return }
            let parent = parent
            folders = await Task.detached(priority: .utility) {
                ((try? backend.listFolder(parent, sort: SortSpec())) ?? []).filter { $0.kind == .folder }
            }.value
            isLoaded = true
        }
    }
}

private struct SidebarFolderRow: View {
    let folder: LibraryEntry
    let depth: Int
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    /// The folder icon's slot grows with the text, so it never covers the name.
    @ScaledMetric(relativeTo: .body) private var glyphWidth: CGFloat = 22
    @State private var isExpanded = false
    @State private var isTargeted = false

    private var isSelected: Bool { selection == .folder(folder.path) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                InkTapArea {
                    withInkAnimation(Tokens.Motion.disclosure) { isExpanded.toggle() }
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .opacity(folder.childCount > 0 ? 1 : 0)
                .disabled(folder.childCount == 0)
                .accessibilityHidden(folder.childCount == 0)
                .accessibilityLabel(isExpanded ? Text("Collapse") : Text("Expand"))

                InkTapArea { onSelect(.folder(folder.path)) } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        FolderGlyph(entry: folder, filled: isTargeted, fallback: isSelected ? colors.accent : colors.onSurface)
                            .frame(width: glyphWidth)
                        Text(verbatim: folder.name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(wrappingAtLargeSizes: 1)
                        Spacer(minLength: 0)
                        if folder.childCount > 0 {
                            Text(folder.childCount, format: .number.locale(AppSettings.shared.locale))
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(colors.onSurfaceMuted)
                        }
                    }
                    .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                    .padding(.trailing, Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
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
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(isTargeted ? colors.accentContainer : (isSelected ? colors.surfaceRaised : Color.clear))
            )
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

            if isExpanded {
                SidebarFolderList(parent: folder.path, depth: depth + 1, selection: selection, onSelect: onSelect)
            }
        }
    }
}

private struct SidebarTagRow: View {
    let node: TagNode
    let depth: Int
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void

    @Environment(\.inkColors) private var colors
    @State private var isExpanded = false

    private var isSelected: Bool { selection == .tag(node.tag) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                InkTapArea {
                    withInkAnimation(Tokens.Motion.disclosure) { isExpanded.toggle() }
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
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
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(isSelected ? colors.surfaceRaised : Color.clear)
            )
            if isExpanded, let children = node.children {
                ForEach(children) { child in
                    SidebarTagRow(node: child, depth: depth + 1, selection: selection, onSelect: onSelect)
                }
            }
        }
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

/// Looks like a search field; opens the search screen.
private struct SidebarSearchButton: View {
    let isSelected: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "magnifyingglass")
                Text("Search, also handwriting")
                    .lineLimit(wrappingAtLargeSizes: 1)
                    // All its lines, also at the largest text sizes.
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .font(.subheadline)
            .foregroundStyle(colors.onSurfaceMuted)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(colors.surfaceRaised)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .strokeBorder(isSelected ? colors.accent : colors.outline, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        }
        .keyboardShortcut("f", modifiers: [.command, .shift])
        .accessibilityLabel(Text("Search"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sidebar.search")
    }
}

/// The sidebar's own fill and bar color before iOS 26; from iOS 26 the system's glass (HIG: Sidebars, Materials).
private struct SidebarFill: ViewModifier {
    let color: Color

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content
        } else {
            content
                .background(color)
                .toolbarBackground(color, for: .navigationBar)
        }
    }
}
