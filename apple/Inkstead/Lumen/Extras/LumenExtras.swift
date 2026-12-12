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

/// Keep destructive red for emptying the trash, including when a file is a PDF.
enum LumenTrashKind {
    static func tile(_ kind: EntryKind, name: String = "") -> (symbol: String, hue: LumenTileHue) {
        switch kind {
        case .note: ("doc.text", .green)
        case .notebook: ("book.closed", .blue)
        case .file:
            switch (name as NSString).pathExtension.lowercased() {
            case "pdf": ("doc.richtext", .purple)
            case "epub": ("book", .orange)
            case "png", "jpg", "jpeg", "heic", "webp": ("photo", .teal)
            case "m4a", "aac", "mp3", "wav": ("waveform", .pink)
            default: ("doc", .slate)
            }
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
    let results: [LumenRestoreResult]
    let restoring: Bool
    let restoreAll: () -> Void
    let empty: () -> Void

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
            ForEach([false, true], id: \.self) { success in
                let rows = results.filter { ($0.failure == nil) == success }
                if !rows.isEmpty {
                    Section {
                        ForEach(rows) { result in
                            VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
                                Text(verbatim: result.item.locked ? LumenExtrasStrings.tr("Locked") : PlacesBidi.name(result.item.name))
                                if let failure = result.failure {
                                    Text(verbatim: failure).font(.footnote).foregroundStyle(colors.onSurfaceMuted)
                                }
                            }
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier(success ? "trash.restored" : "trash.failed")
                        }
                    } header: {
                        Text(verbatim: success ? LumenExtrasStrings.tr("Restored") : LumenExtrasStrings.tr("Not restored"))
                    }
                }
            }
            Section {
                ForEach(items) { item in
                    LumenTrashRow(item: item, restore: { restore(item) }, delete: { delete(item) })
                        .listRowBackground(colors.surfaceRaised)
                        .swipeActions(edge: .leading) {
                            InkMenuItemButton { restore(item) } label: {
                                Label("Restore", systemImage: "arrow.uturn.backward")
                            }
                            .disabled(item.locked)
                            .tint(colors.accent)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            InkMenuItemButton { delete(item) } label: {
                                Label("Delete permanently", systemImage: "trash.slash")
                            }
                            .tint(colors.onSurfaceMuted)
                        }
                }
            }
            if restoring {
                ProgressView(LumenExtrasStrings.tr("Restoring…"))
            } else if !items.isEmpty {
                Section {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { bulkActions }.fixedSize()
                        VStack(spacing: 8) { bulkActions }
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 12, trailing: 0))
                }
            }
        }
        .listSectionSpacing(16)
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .lumenCanvas(.grouped)
    }

    @ViewBuilder private var bulkActions: some View {
        InkButton(Text(verbatim: LumenExtrasStrings.tr("Restore all")), variant: .secondary, action: restoreAll)
            .disabled(items.allSatisfy(\.locked))
            .accessibilityIdentifier("trash.restoreAll")
        InkButton(Text("Empty trash"), variant: .quietDanger, action: empty)
            .accessibilityIdentifier("trash.empty")
    }
}

private struct LumenTrashRow: View {
    let item: TrashItem
    let restore: () -> Void
    let delete: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        // One line when the name, its line and the actions fit; else the actions go under them, so a phone or a
        // large text size shows where it came from, when it went and the days left in full instead of cut short.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Spacing.s3) {
                info(lines: 1)
                Spacer(minLength: 0)
                actions
            }
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                info(lines: nil)
                actions
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .frame(minHeight: 52)
    }

    private func info(lines: Int?) -> some View {
        let tile = LumenTrashKind.tile(item.kind, name: item.locked ? "" : item.name)
        return HStack(alignment: lines == nil ? .top : .center, spacing: Tokens.Spacing.s3) {
            LumenSettingsTile(tile.symbol, hue: tile.hue)
            VStack(alignment: .leading, spacing: 2) {
                if item.locked {
                    Label(LumenExtrasStrings.tr("Locked"), systemImage: "lock.fill")
                        .font(.body.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                } else {
                    Text(verbatim: PlacesBidi.name(item.name))
                        .font(.body.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(lines)
                    meta.font(.footnote).foregroundStyle(colors.onSurfaceMuted).lineLimit(lines)
                }
            }
            .fixedSize(horizontal: lines != nil, vertical: lines == nil)
            .accessibilityElement(children: .combine)
            // On the name, not the row: an identifier on the row would override Restore's and Delete's own.
            .accessibilityIdentifier("trash.item")
        }
    }

    /// Where it came from, when it went and the days left, as one text that wraps.
    private var meta: Text {
        let from = item.originalParent.isEmpty ? Text("From All notes")
            : Text("From \(PlacesBidi.name(LibraryPath.lastComponent(item.originalParent)))")
        let deleted = Text("Deleted \(Text(item.trashed, format: .dateTime.day().month(.abbreviated).year()))")
        let left = Text("\(item.daysLeft) days left")
            .foregroundStyle(colors.onSurfaceMuted)
        let dot = Text(verbatim: " · ")
        return from + dot + deleted + dot + left
    }

    private var actions: some View {
        HStack(spacing: Tokens.Spacing.s1) {
            InkButton(Text("Restore"), variant: .secondary, action: restore)
                .disabled(item.locked)
                .accessibilityIdentifier("trash.restore")
            InkButton(variant: .icon, action: delete) {
                Label("Delete permanently", systemImage: "trash")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
            .accessibilityIdentifier("trash.delete")
        }
        .fixedSize(horizontal: false, vertical: true)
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
