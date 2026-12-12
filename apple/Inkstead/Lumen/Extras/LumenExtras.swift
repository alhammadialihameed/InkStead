// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// The remaining screens in Lumen (LumenFlags.extras, board places/extras.js): Trash, the template gallery, Backups,
// the prompt after a crash, unlocking an encrypted note or a locked notebook, and the toasts. Presentation only: when a
// screen shows, what it restores, deletes or unlocks, and every warning about losing data stay as they were.

enum LumenExtrasStrings {
    static let table = "LumenExtras"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}

enum LumenExtras {
    static var isOn: Bool { LumenFlags.shared.extras }
}

// MARK: - Trash

/// A trashed item's tile (board `kindBg`): a note green, a notebook blue, a file (a PDF) red.
enum LumenTrashKind {
    static func tile(_ kind: EntryKind) -> (symbol: String, hue: LumenTileHue) {
        switch kind {
        case .note: ("doc.text", .green)
        case .notebook: ("book.closed", .blue)
        case .file: ("doc.richtext", .red)
        case .folder: ("folder", .gray)
        }
    }
}

/// Trash in Lumen (board `trash`): a line on what happens after 30 days, then the items as one card of rows, each
/// with its tile, where it came from and when it went, the days left, and Restore and Delete permanently beside it.
/// The actions are TrashScreen's own, and Delete permanently still asks first.
struct LumenTrashList: View {
    let items: [TrashItem]
    let restore: (TrashItem) -> Void
    let delete: (TrashItem) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        List {
            Section {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                    Image(systemName: "info.circle")
                        .foregroundStyle(colors.accent)
                        .accessibilityHidden(true)
                    Text("Items are deleted for good after 30 days.")
                        .font(.subheadline)
                        .foregroundStyle(colors.onSurface)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, Tokens.Spacing.s1)
                .listRowBackground(colors.accentContainer)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("trash.footer")
            }
            Section {
                ForEach(items) { item in
                    LumenTrashRow(item: item, restore: { restore(item) }, delete: { delete(item) })
                        .listRowBackground(colors.surfaceRaised)
                        .swipeActions(edge: .leading) {
                            InkMenuItemButton { restore(item) } label: {
                                Label("Restore", systemImage: "arrow.uturn.backward")
                            }
                            .tint(colors.accent)
                        }
                        .swipeActions(edge: .trailing) {
                            InkMenuItemButton(role: .destructive) { delete(item) } label: {
                                Label("Delete permanently", systemImage: "trash.slash")
                            }
                        }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .lumenCanvas(.grouped)
    }
}

private struct LumenTrashRow: View {
    let item: TrashItem
    let restore: () -> Void
    let delete: () -> Void

    @Environment(\.inkColors) private var colors
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let tile = LumenTrashKind.tile(item.kind)
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Spacing.s2))
            : AnyLayout(HStackLayout(spacing: Tokens.Spacing.s3))
        layout {
            HStack(spacing: Tokens.Spacing.s3) {
                LumenSettingsTile(tile.symbol, hue: tile.hue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: item.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(wrappingAtLargeSizes: 1)
                    HStack(spacing: Tokens.Spacing.s1) {
                        if item.originalParent.isEmpty {
                            Text("From All notes")
                        } else {
                            Text("From \(PlacesBidi.name(LibraryPath.lastComponent(item.originalParent)))")
                        }
                        Text(verbatim: "·")
                        Text("Deleted \(Text(item.trashed, format: .dateTime.day().month(.abbreviated).year()))")
                        Text(verbatim: "·")
                        Text("\(item.daysLeft) days left")
                            // Under a week left turns it to the danger color (trash-row.json).
                            .foregroundStyle(item.daysLeft < 7 ? colors.danger : colors.onSurfaceMuted)
                    }
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
                }
                .accessibilityElement(children: .combine)
                // On the name, not the row: an identifier on the row would override Restore's and Delete's own.
                .accessibilityIdentifier("trash.item")
            }
            Spacer(minLength: 0)
            HStack(spacing: Tokens.Spacing.s1) {
                InkButton(Text("Restore"), variant: .secondary, action: restore)
                    .accessibilityIdentifier("trash.restore")
                InkButton(variant: .icon, role: .destructive, action: delete) {
                    Label("Delete permanently", systemImage: "trash")
                        .labelStyle(.iconOnly)
                        .foregroundStyle(colors.danger)
                }
                .accessibilityIdentifier("trash.delete")
            }
        }
        .frame(minHeight: 52)
    }
}

// MARK: - Toasts

/// The toasts in Lumen (Toast stack element, board `toasts`): the inverted capsule at least 48 high and at most 560
/// wide, its sentence wrapping, the action in accent-inverse. When a toast shows, how long it stays and what its
/// action does are the app's own (ToastBar, ToastView); only the look changes.
enum LumenToastLook {
    static func action(_ colors: Tokens.Color, classic: Color) -> Color {
        LumenExtras.isOn ? ToastStackTokens.action(colors) : classic
    }
}

struct LumenToastFrame: ViewModifier {
    func body(content: Content) -> some View {
        if LumenExtras.isOn {
            content
                .frame(minHeight: 48)
                .frame(maxWidth: 560)
        } else {
            content
        }
    }
}

extension View {
    /// The Lumen toast's size (no change with the flag off).
    func lumenToastFrame() -> some View { modifier(LumenToastFrame()) }
}

// MARK: - Grouped lists (Backups)

/// A list in Lumen (board `backup`): the grouped canvas behind it. No change with the flag off.
struct LumenExtrasList: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenExtras.isOn {
            content
                .scrollContentBackground(.hidden)
                .background(colors.surfaceGrouped.ignoresSafeArea())
        } else {
            content
        }
    }
}

/// The rows of a Lumen list: the raised surface, as cards on the grouped canvas. No change with the flag off.
struct LumenExtrasRows: ViewModifier {
    @Environment(\.inkColors) private var colors

    func body(content: Content) -> some View {
        if LumenExtras.isOn {
            content.listRowBackground(colors.surfaceRaised)
        } else {
            content
        }
    }
}

extension View {
    func lumenExtrasList() -> some View { modifier(LumenExtrasList()) }
    func lumenExtrasRows() -> some View { modifier(LumenExtrasRows()) }
}
