// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The one app sidebar from design/app-frame.md: search field, Recent, Pinned,
/// All notes, Folders, Tags, Voice notes, Study, Tasks, Trash, and the sync
/// card with the settings gear at the bottom.
struct AppSidebar: View {
    let selection: LibrarySection
    let onSelect: (LibrarySection) -> Void
    let onSettings: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                    SidebarSearchButton(isSelected: selection == .search) { onSelect(.search) }
                    group(LibrarySection.libraryGroup)
                    foldersGroup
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
                SidebarRow(section: section, isSelected: selection == section) { onSelect(section) }
            }
        }
    }

    private var foldersGroup: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Folders")
                .font(.caption.weight(.semibold))
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.horizontal, Tokens.Spacing.s3)
                .padding(.bottom, Tokens.Spacing.s1)
                .accessibilityAddTraits(.isHeader)
            Text("No folders yet")
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
                .padding(.horizontal, Tokens.Spacing.s3)
                .padding(.vertical, Tokens.Spacing.s1)
            SidebarRow(section: .tags, isSelected: selection == .tags) { onSelect(.tags) }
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
