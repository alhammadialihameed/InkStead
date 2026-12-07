// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Choose existing items to bring into an empty folder.
struct MoveHereSheet: View {
    let destination: String

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var entries: [LibraryEntry] = []
    @State private var selected: Set<String> = []
    @State private var query = ""
    @State private var loaded = false

    private var visible: [LibraryEntry] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return term.isEmpty ? entries : entries.filter { $0.shownName.localizedCaseInsensitiveContains(term) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(visible) { entry in
                    InkTapArea(inList: true) {
                        if selected.remove(entry.path) == nil { selected.insert(entry.path) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                EntryRow(entry: entry)
                                Text(verbatim: FolderScreen.place(entry.parent))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if selected.contains(entry.path) {
                                Image(systemName: "checkmark")
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .accessibilityAddTraits(selected.contains(entry.path) ? .isSelected : [])
                }
            }
            .overlay {
                if loaded, visible.isEmpty {
                    InkEmptyState(systemImage: "folder", title: entries.isEmpty ? Text("No items to move") : Text("No results"))
                }
            }
            .searchable(text: $query, prompt: Text("Search notes, notebooks and files"))
            .navigationTitle(Text("Move here"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Move") {
                        store.move(entries.filter { selected.contains($0.path) }, to: destination)
                        dismiss()
                    }
                    .disabled(selected.isEmpty)
                    .accessibilityIdentifier("moveHere.confirm")
                }
            }
            .task {
                guard let backend = store.backend else { return }
                let destination = destination
                let candidates = await Task.detached(priority: .userInitiated) {
                    AllNotes.newestFirst(backend).filter { $0.parent != destination }
                }.value
                guard !Task.isCancelled else { return }
                entries = candidates
                loaded = true
            }
        }
    }
}
