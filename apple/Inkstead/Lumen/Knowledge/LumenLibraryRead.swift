// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Discard the whole subtree, including already displayed results, on a library or access change.
struct LumenAccess: Hashable {
    let library: ObjectIdentifier?
    let accessRevision: Int
    let locked: Bool
    let presented: String?

    @MainActor init(_ store: LibraryStore) {
        library = store.backend.map(ObjectIdentifier.init)
        accessRevision = store.accessRevision
        locked = !AppLockController.shared.allowsSensitiveUI
        presented = store.presented?.id
    }
}

struct LumenLibraryRead<Value, Content: View>: View {
    let load: (LibraryBackend) throws -> Value
    var showsLoading = true
    @ViewBuilder let content: (Value) -> Content
    @Environment(LibraryStore.self) private var store

    var body: some View {
        let access = LumenAccess(store)
        if !access.locked {
            ReadResult(load: load, content: content, showsLoading: showsLoading)
                .id(store.revision)
                .id(access)
        }
    }

    private struct ReadResult: View {
        let load: (LibraryBackend) throws -> Value
        let content: (Value) -> Content
        let showsLoading: Bool
        @Environment(LibraryStore.self) private var store
        @State private var result: Result<Value, Error>?

        var body: some View {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                switch result {
                case .success(let value): content(value)
                case .failure(let error): Text(verbatim: error.userMessage).font(.footnote)
                case nil: if showsLoading { ProgressView() }
                }
            }
            .task {
                guard let backend = store.backend else {
                    result = .failure(LumenReadError.unavailable)
                    return
                }
                let key = LumenReadKey(store)
                let read = load
                let value = await Task.detached(priority: .userInitiated) { Result { try read(backend) } }.value
                guard !Task.isCancelled, key == LumenReadKey(store) else { return }
                result = value
            }
            .onDisappear { result = nil }
        }
    }
}

enum LumenReadError: LocalizedError {
    case unavailable
    var errorDescription: String? { LumenKnowledgeStrings.tr("Library unavailable") }
}

struct LumenReadKey: Equatable {
    let access: LumenAccess
    let revision: Int
    let day: String
    let activity: Int

    @MainActor init(_ store: LibraryStore, day: String = "", activity: Int = 0) {
        access = LumenAccess(store)
        revision = store.revision
        self.day = day
        self.activity = activity
    }
}

extension LibraryStore {
    /// Recheck the source at the tap, since a note may have been locked since the list was drawn.
    @MainActor func openKnowledgeItem(path: String, line: Int? = nil) {
        let access = LumenAccess(self)
        guard !access.locked, let backend else { return }
        Task {
            let item = await Task.detached(priority: .userInitiated) { try? backend.item(path) }.value
            guard access == LumenAccess(self) else { return }
            guard let item, !item.locked, !item.titleHidden, !item.encrypted else {
                show(L10n.tr("This item is no longer in the library"))
                return
            }
            open(item, line: line)
        }
    }
}
