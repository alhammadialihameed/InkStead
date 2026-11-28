// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// New folder (flow 1 `new-folder`, decision 19 B): one sheet that says where the folder goes ("In Physics", "In
/// Library"), the name with "Folder name" as its example and a clear button, and Create, which makes the folder and
/// opens it. A name already used in that place offers "Name (2)" instead. The folder's color and symbol stay in its
/// menu until the look sheet is redone with the core (decision 8).
struct NewFolderSheet: View {
    let parent: String
    /// Called with the new folder after Create, once the sheet is gone.
    let onCreated: (LibraryEntry) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors

    @State private var name = ""
    @State private var siblings: [LibraryEntry] = []
    @FocusState private var focused: Bool

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var place: String {
        parent.isEmpty ? L10n.tr("Library") : LibraryPath.lastComponent(parent)
    }

    /// "Name (2)" when the typed name is taken here.
    private var suggestion: String? {
        LibraryNaming.clash(trimmed, kind: .folder, renaming: nil, siblings: siblings)
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                Label {
                    Text(verbatim: L10n.tr("In \(place)"))
                } icon: {
                    Image(systemName: "folder")
                }
                .font(.subheadline)
                .foregroundStyle(colors.onSurfaceMuted)
                .accessibilityIdentifier("newFolder.place")

                InkTextField(Text("Name"), text: $name, prompt: Text(verbatim: LibraryNaming.prompt(.folder)),
                             hint: suggestion.map { Text(verbatim: L10n.tr("“\(trimmed)” is already used here. Create makes “\($0)”.")) },
                             focus: $focused)
                    .accessibilityIdentifier("newFolder.name")
                    .onSubmit(create)
                Spacer(minLength: 0)
            }
            .padding(Tokens.Spacing.s6)
            .background(colors.surface)
            .navigationTitle(Text("New folder"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                        .accessibilityIdentifier("newFolder.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton("Create") { create() }
                        .disabled(trimmed.isEmpty)
                        .accessibilityIdentifier("newFolder.create")
                }
            }
            .task {
                focused = true
                siblings = (try? store.backend?.listFolder(parent, sort: SortSpec())) ?? []
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func create() {
        guard !trimmed.isEmpty else { return }
        // A taken name becomes "Name (2)" rather than an error (`name-clash`).
        let final = suggestion ?? trimmed
        guard let entry = store.createFolder(in: parent, name: final) else { return }
        dismiss()
        onCreated(entry)
    }
}
