// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// The quick switcher (ORG-11): type part of a name, press Return to open
/// the first match. With an empty query it shows recent items.
struct QuickSwitcher: View {
    /// Called with the item to open once the sheet is gone.
    let onOpen: (LibraryEntry) -> Void

    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.dismiss) private var dismiss

    @State private var query = ""
    @State private var items: [LibraryEntry] = []
    @FocusState private var focused: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canCreate: Bool {
        !trimmed.isEmpty && !trimmed.contains("/")
            && !items.contains { $0.kind == .note && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(colors.onSurfaceMuted)
                    TextField(text: $query) {
                        Text("Go to a note, notebook or folder")
                    }
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .focused($focused)
                    .onSubmit(openFirst)
                    .accessibilityIdentifier("switcher.field")
                }
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(height: Tokens.Size.hitTarget)
                .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.vertical, Tokens.Spacing.s3)

                List {
                    Section {
                        ForEach(items) { entry in
                            Button { choose(entry) } label: { SwitcherRow(entry: entry) }
                                .buttonStyle(.plain)
                                .listRowBackground(colors.surface)
                                .accessibilityIdentifier("switcher.item")
                        }
                        if canCreate {
                            Button(action: create) {
                                Label {
                                    Text("Create note “\(trimmed)”")
                                } icon: {
                                    Image(systemName: "plus")
                                }
                                .foregroundStyle(colors.accent)
                                .frame(minHeight: Tokens.Size.hitTarget)
                            }
                            .listRowBackground(colors.surface)
                            .accessibilityIdentifier("switcher.create")
                        }
                    } header: {
                        if trimmed.isEmpty, !items.isEmpty {
                            Text("Recent")
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .overlay {
                    if items.isEmpty, trimmed.isEmpty {
                        Text("Notes you open show up here.")
                            .font(.subheadline)
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
            }
            .background(colors.surface)
            .navigationTitle(Text("Quick switcher"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
        }
        .presentationDetents([.large])
        .onAppear { focused = true }
        .task(id: query) { await load() }
    }

    private func load() async {
        guard let backend = store.backend else { return }
        let text = trimmed
        if !text.isEmpty {
            try? await Task.sleep(for: .milliseconds(40))
            guard !Task.isCancelled else { return }
        }
        let found = await Task.detached(priority: .userInitiated) {
            (try? backend.quickSwitch(text, limit: 50)) ?? []
        }.value
        guard !Task.isCancelled else { return }
        // Without a query these are the recents: newest activity first (item C2).
        items = text.isEmpty ? RecentActivity.ordered(found) : found
    }

    private func openFirst() {
        if let first = items.first {
            choose(first)
        } else if canCreate {
            create()
        }
    }

    private func choose(_ entry: LibraryEntry) {
        onOpen(entry)
        dismiss()
    }

    private func create() {
        guard let entry = store.createNote(in: "", title: trimmed) else { return }
        choose(entry)
    }
}

private struct SwitcherRow: View {
    let entry: LibraryEntry

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: entry.kind.systemImage)
                .foregroundStyle(entry.kind == .notebook ? CoverColor.color(for: entry.notebookID ?? entry.path) : colors.accent)
                .frame(width: 24)
            Text(verbatim: entry.shownName)
                .foregroundStyle(colors.onSurface)
                .lineLimit(1)
            Spacer(minLength: Tokens.Spacing.s2)
            if !entry.parent.isEmpty {
                Text(verbatim: entry.parent.split(separator: "/").joined(separator: " › "))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
        }
        .frame(minHeight: Tokens.Size.hitTarget)
        .contentShape(Rectangle())
    }
}
