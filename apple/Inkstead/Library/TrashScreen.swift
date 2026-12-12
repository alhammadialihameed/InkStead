// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The trash (ORG-05): name, original folder, when it was deleted and the
/// days left; Restore, Delete permanently and Empty trash.
struct TrashScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var items: [TrashItem] = []
    @State private var isLoaded = false
    @State private var deleting: TrashItem?
    @State private var confirmsEmpty = false

    var body: some View {
        Group {
            if isLoaded, items.isEmpty {
                InkEmptyState(systemImage: "trash", title: "The trash is empty.", message: "Deleted notes stay here for 30 days.")
            } else if LumenExtras.isOn {
                // Lumen (LumenFlags.extras): the same items and actions, drawn as the board's card of rows.
                LumenTrashList(items: items, restore: restore, delete: { deleting = $0 })
            } else {
                List {
                    Section {
                        ForEach(items) { item in
                            TrashRow(item: item)
                                .listRowBackground(colors.surface)
                                .swipeActions(edge: .leading) {
                                    InkMenuItemButton { restore(item) } label: {
                                        Label("Restore", systemImage: "arrow.uturn.backward")
                                    }
                                    .accessibilityIdentifier("trash.restore")
                                    .tint(colors.accent)
                                }
                                .swipeActions(edge: .trailing) {
                                    InkMenuItemButton(role: .destructive) { deleting = item } label: {
                                        Label("Delete permanently", systemImage: "trash.slash")
                                    }
                                }
                                .contextMenu {
                                    InkMenuItemButton { restore(item) } label: {
                                        Label("Restore", systemImage: "arrow.uturn.backward")
                                    }
                                    .accessibilityIdentifier("trash.restore")
                                    InkMenuItemButton(role: .destructive) { deleting = item } label: {
                                        Label("Delete permanently", systemImage: "trash.slash")
                                    }
                                }
                                .accessibilityIdentifier("trash.item")
                        }
                        // A row rather than a section footer: a plain list
                        // gives footers the system background, not the surface.
                        Text("Items are deleted for good after 30 days.")
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .listRowBackground(colors.surface)
                            .listRowSeparator(.hidden)
                            .accessibilityIdentifier("trash.footer")
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LumenExtras.isOn && !items.isEmpty ? colors.surfaceGrouped : colors.surface)
        .navigationTitle(Text("Trash"))
        .toolbar {
            // An empty trash has nothing to empty: the button leaves the bar (trash-empty).
            if !items.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    InkBarButton("Empty trash", role: .destructive) { confirmsEmpty = true }
                        .accessibilityIdentifier("trash.empty")
                }
            }
        }
        // The dialog clears `deleting` (its isPresented) before an action runs, so Delete keeps the item it was opened for.
        .inkAlert(
            Text("Delete permanently?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            // Says what goes (trash-delete-one).
            message: Text(verbatim: L10n.tr("“\(deleting?.name ?? "")” is deleted for good. This can't be undone.")),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { deleting = nil },
                InkAlertAction(Text("Delete permanently"), role: .destructive) { [deleting] in
                    if let item = deleting { remove(item) }
                },
            ]
        )
        .inkAlert(
            Text("Empty the trash?"),
            isPresented: $confirmsEmpty,
            message: Text(verbatim: L10n.tr("Everything in the trash is deleted for good: \(items.count) items. This can't be undone.")),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel),
                InkAlertAction(Text("Empty trash"), role: .destructive) { emptyTrash() },
            ]
        )
        .task(id: store.revision) { await load() }
    }

    private func load() async {
        guard let backend = store.backend else { return }
        items = await Task.detached(priority: .userInitiated) { (try? backend.listTrash()) ?? [] }.value
        isLoaded = true
    }

    private func restore(_ item: TrashItem) {
        guard let backend = store.backend else { return }
        do {
            let entry = try backend.restoreTrash(id: item.id)
            store.changed()
            let folder = entry.parent.isEmpty ? L10n.tr("All notes") : LibraryPath.lastComponent(entry.parent)
            // Names the item, and Undo puts it back in the trash (toast, 10 s).
            store.show(L10n.tr("Restored “\(item.name)” to \(folder)")) {
                _ = try? backend.trash(entry.path)
                store.changed()
            }
        } catch {
            store.errorMessage = error.userMessage
        }
    }

    private func remove(_ item: TrashItem) {
        do {
            try store.backend?.deleteTrash(id: item.id)
            store.changed()
            // No Undo: it is gone (trash-deleted).
            store.show(L10n.tr("Deleted “\(item.name)” for good"))
        } catch {
            store.errorMessage = error.userMessage
        }
    }

    private func emptyTrash() {
        do {
            try store.backend?.emptyTrash()
            store.changed()
        } catch {
            store.errorMessage = error.userMessage
        }
    }
}

private struct TrashRow: View {
    let item: TrashItem

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: item.kind.systemImage)
                .foregroundStyle(colors.onSurfaceMuted)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: item.name)
                    .font(.body)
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
                }
                .font(.caption)
                .foregroundStyle(colors.onSurfaceMuted)
                .lineLimit(wrappingAtLargeSizes: 1)
            }
            Spacer(minLength: 0)
            Text("\(item.daysLeft) days left")
                .font(.footnote)
                // Under a week left turns it to the danger color (trash-row.json).
                .foregroundStyle(item.daysLeft < 7 ? colors.danger : colors.onSurfaceMuted)
        }
        .frame(minHeight: Tokens.Size.hitTarget)
        .accessibilityElement(children: .combine)
    }
}
