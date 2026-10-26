// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// What the iPad sidebar has selected: a place, a folder or a tag.
enum SidebarSelection: Hashable {
    case section(LibrarySection)
    case folder(String)
    case tag(String)
}

/// The one app sidebar from design/app-frame.md: search field, Recent, Pinned,
/// All notes, the folder tree, Tags, Voice notes, Study, Tasks, Trash, and the
/// sync card with the settings gear at the bottom.
struct AppSidebar: View {
    let selection: SidebarSelection
    let onSelect: (SidebarSelection) -> Void
    let onSettings: () -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var showsTags = true

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    SidebarSearchButton(isSelected: selection == .section(.search)) { onSelect(.section(.search)) }
                    group(LibrarySection.libraryGroup)
                    foldersGroup
                    tagsGroup
                    group(LibrarySection.toolGroup)
                }
                .padding(.top, Tokens.Spacing.s2)
            }
            .scrollBounceBehavior(.basedOnSize)

            SyncCard(onSettings: onSettings)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.bottom, Tokens.Spacing.s4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(colors.surfaceSunken)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                BrandHeader()
            }
        }
        .toolbarBackground(colors.surfaceSunken, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func group(_ sections: [LibrarySection]) -> some View {
        VStack(spacing: 2) {
            ForEach(sections) { section in
                SidebarRow(section: section, isSelected: selection == .section(section)) { onSelect(.section(section)) }
            }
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
                    Button {
                        withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium)) { showsTags.toggle() }
                    } label: {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .rotationEffect(.degrees(showsTags ? 90 : 0))
                            .foregroundStyle(colors.onSurfaceMuted)
                            .frame(width: 32, height: Tokens.Size.hitTarget)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
    @State private var isExpanded = false
    @State private var isTargeted = false

    private var isSelected: Bool { selection == .folder(folder.path) }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 0) {
                Button {
                    withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium)) { isExpanded.toggle() }
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: 24, height: Tokens.Size.hitTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(folder.childCount > 0 ? 1 : 0)
                .disabled(folder.childCount == 0)
                .accessibilityLabel(isExpanded ? Text("Collapse") : Text("Expand"))

                Button { onSelect(.folder(folder.path)) } label: {
                    HStack(spacing: Tokens.Spacing.s3) {
                        Image(systemName: isTargeted ? "folder.fill" : "folder")
                            .frame(width: 22)
                        Text(verbatim: folder.name)
                            .font(.subheadline.weight(.medium))
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                    .padding(.trailing, Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, minHeight: Tokens.Size.hitTarget, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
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
                Button {
                    withAnimation(Tokens.Motion.easeOut.animation(duration: Tokens.Motion.medium)) { isExpanded.toggle() }
                } label: {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .frame(width: 24, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .opacity(node.children == nil ? 0 : 1)
                .disabled(node.children == nil)

                Button { onSelect(.tag(node.tag)) } label: {
                    HStack {
                        Text(verbatim: "#" + node.name)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Text(node.count, format: .number)
                            .font(.caption)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .foregroundStyle(isSelected ? colors.accent : colors.onSurface)
                    .padding(.trailing, Tokens.Spacing.s3)
                    .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: section.systemImage)
                    .font(.body)
                    .frame(width: 24)
                Text(section.title)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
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
        .buttonStyle(.plain)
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
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "magnifyingglass")
                Text("Search, also handwriting")
                    .lineLimit(1)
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
        .buttonStyle(.plain)
        .keyboardShortcut("f", modifiers: [.command, .shift])
        .accessibilityLabel(Text("Search"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("sidebar.search")
    }
}

/// Sync status and the settings gear, at the foot of the sidebar.
private struct SyncCard: View {
    let onSettings: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: "ipad")
                    .font(.subheadline)
                    .foregroundStyle(colors.onAccentContainer)
                    .frame(width: 32, height: 32)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                            .fill(colors.accentContainer)
                    )
                VStack(alignment: .leading, spacing: 0) {
                    Text("On this iPad")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                    Text("Saved as files")
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)

            Button(action: onSettings) {
                Image(systemName: "gearshape")
                    .font(.body)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(width: Tokens.Size.hitTarget, height: Tokens.Size.hitTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(",", modifiers: .command)
            .accessibilityLabel(Text("Settings"))
            .accessibilityIdentifier("settings.open")
        }
        .padding(.leading, Tokens.Spacing.s2)
        .padding(.vertical, Tokens.Spacing.s1)
        .padding(.trailing, Tokens.Spacing.s1)
        .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(colors.surfaceRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(colors.outline, lineWidth: 1)
        )
    }
}
