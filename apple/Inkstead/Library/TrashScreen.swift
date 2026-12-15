// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import enum InksteadCore.InksteadError
#endif
import SwiftUI

/// The trash (ORG-05): name, original folder, when it was deleted and the
/// days left; Restore, Delete permanently and Empty trash.
struct TrashScreen: View {
    @Environment(LibraryStore.self) private var store
    var body: some View {
        if LumenExtras.isOn {
            let access = LumenAccess(store)
            if !access.locked {
                TrashContent().id(access)
            }
        } else {
            TrashContent()
        }
    }
}

struct LumenRestoreResult: Identifiable {
    let item: TrashItem
    let failure: String?
    var id: String { item.id }

    static func message(for error: Error) -> String {
        #if canImport(InksteadCore)
        if let core = error as? InksteadError, case .NotFound = core {
            return LumenExtrasStrings.tr("Could not find the item or its destination.")
        }
        #endif
        return error.userMessage
    }

    static func confirmation(_ items: [TrashItem]) -> String {
        let skipped = items.filter(\.locked).count
        let counts = LumenExtrasStrings.tr("To restore \(items.count - skipped) · To skip \(skipped)")
        guard skipped > 0 else { return counts }
        return counts + "\n" + LumenExtrasStrings.tr("Locked items and folders containing locked items stay in Trash. Unlock the library to restore them.")
    }
}

private struct TrashContent: View {
    @Environment(LibraryStore.self) private var store
    @State private var confirmingRestore = false
    @State private var batch: [TrashItem] = []
    @State private var results: [LumenRestoreResult] = []
    @Environment(\.inkColors) private var colors

    @State private var items: [TrashItem] = []
    @State private var isLoaded = false
    @State private var deleting: TrashItem?
    @State private var confirmsEmpty = false

    private func displayName(_ item: TrashItem?) -> String {
        guard let item else { return "" }
        return LumenExtras.isOn && item.locked ? LumenExtrasStrings.tr("Locked") : item.name
    }

    var body: some View {
        Group {
            if isLoaded, items.isEmpty, results.isEmpty, batch.isEmpty {
                InkEmptyState(systemImage: "trash", title: "The trash is empty.", message: "Deleted notes stay here for 30 days.")
            } else if LumenExtras.isOn {
                // Lumen (LumenFlags.extras): the same items and actions, drawn as the board's card of rows.
                LumenTrashList(items: items, restore: restore, delete: { deleting = $0 },
                               results: results, restoring: !batch.isEmpty, restoreAll: { confirmingRestore = true },
                               empty: { confirmsEmpty = true })
                    .disabled(!batch.isEmpty)
                    .inkAlert(
                        Text(verbatim: LumenExtrasStrings.tr("Restore all items?")),
                        isPresented: $confirmingRestore,
                        message: Text(verbatim: LumenRestoreResult.confirmation(items)),
                        actions: [
                            InkAlertAction(Text("Cancel"), role: .cancel),
                            InkAlertAction(Text("Restore")) {
                                results = []
                                batch = items
                            },
                        ]
                    )
                    .task(id: batch) { if !batch.isEmpty { await restoreBatch() } }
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
            if !LumenExtras.isOn, !items.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    InkBarButton("Empty trash", role: .destructive) { confirmsEmpty = true }
                        .disabled(!batch.isEmpty)
                        .accessibilityIdentifier("trash.empty")
                }
            }
        }
        // The dialog clears `deleting` (its isPresented) before an action runs, so Delete keeps the item it was opened for.
        .inkAlert(
            Text("Delete permanently?"),
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            // Says what goes (trash-delete-one).
            message: Text(verbatim: L10n.tr("“\(displayName(deleting))” is deleted for good. This can't be undone.")),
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
        guard LumenExtras.isOn else {
            items = await Task.detached(priority: .userInitiated) { (try? backend.listTrash()) ?? [] }.value
            isLoaded = true
            return
        }
        let access = LumenAccess(store)
        do {
            let loaded = try await Task.detached(priority: .userInitiated) { try backend.listTrash() }.value
            guard !Task.isCancelled, access == LumenAccess(store) else { return }
            items = loaded
            results.removeAll { result in
                result.failure != nil && !loaded.contains { $0.id == result.id }
            }
        } catch {
            guard !Task.isCancelled, access == LumenAccess(store) else { return }
            store.errorMessage = error.userMessage
            return
        }
        isLoaded = true
    }

    private func restoreBatch() async {
        let access = LumenAccess(store)
        guard !access.locked, let backend = store.backend else { return }
        var report: [LumenRestoreResult] = []
        for item in batch {
            guard !Task.isCancelled, access == LumenAccess(store) else { return }
            let failure: String?
            if !item.locked {
                do {
                    _ = try await Task.detached(priority: .userInitiated) { try backend.restoreTrash(id: item.id) }.value
                    failure = nil
                } catch {
                    failure = LumenRestoreResult.message(for: error)
                }
            } else {
                failure = LumenExtrasStrings.tr("Skipped because this item or its contents are locked.")
            }
            report.append(LumenRestoreResult(item: item, failure: failure))
        }
        guard !Task.isCancelled, access == LumenAccess(store) else { return }
        results = report
        batch = []
        items = report.filter { $0.failure != nil }.map(\.item)
        if items.count < report.count { store.changed() }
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
            store.show(L10n.tr("Deleted “\(displayName(item))” for good"))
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
