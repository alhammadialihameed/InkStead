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

    /// ">" first: the switcher lists commands instead of items (flow 5 `quick-switcher-commands`).
    private var commandQuery: String? {
        trimmed.hasPrefix(">") ? String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces) : nil
    }

    private var canCreate: Bool {
        !trimmed.isEmpty && !trimmed.contains("/")
            && !items.contains { $0.kind == .note && $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                InkSearchField(
                    Text("Go to a note, notebook or folder"),
                    text: $query,
                    cancelLabel: Text("Cancel"),
                    focus: $focused,
                    fieldIdentifier: "switcher.field",
                    onSubmit: openFirst
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .padding(.horizontal, Tokens.Spacing.s4)
                .padding(.vertical, Tokens.Spacing.s3)

                List {
                    if let commandQuery {
                        Section {
                            ForEach(SwitcherCommand.matching(commandQuery)) { command in
                                InkTapArea(inList: true) { run(command) } label: {
                                    Label { Text(verbatim: command.title) } icon: { Image(systemName: command.systemImage) }
                                        .foregroundStyle(colors.onSurface)
                                        .frame(minHeight: Tokens.Size.hitTarget)
                                }
                                .listRowBackground(colors.surface)
                                .accessibilityIdentifier("switcher.command.\(command.rawValue)")
                            }
                        } header: {
                            Text(keptSearch: "Commands")
                        }
                    }
                    Section {
                        ForEach(commandQuery == nil ? items : []) { entry in
                            InkTapArea(inList: true) { choose(entry) } label: { SwitcherRow(entry: entry) }
                                .listRowBackground(colors.surface)
                                .accessibilityIdentifier("switcher.item")
                        }
                        if canCreate, commandQuery == nil {
                            InkTapArea(inList: true, action: create) {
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
                        if !trimmed.isEmpty, commandQuery == nil {
                            InkTapArea(inList: true, action: searchEverywhere) {
                                Label {
                                    Text(verbatim: KeptSearchL10n.format("Search everywhere for “%@”", trimmed))
                                } icon: {
                                    Image(systemName: "magnifyingglass")
                                }
                                .foregroundStyle(colors.accent)
                                .frame(minHeight: Tokens.Size.hitTarget)
                            }
                            .listRowBackground(colors.surface)
                            .accessibilityIdentifier("switcher.searchEverywhere")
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
                    InkBarButton("Cancel") { dismiss() }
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

    /// Search with these words, in the Search place.
    private func searchEverywhere() {
        store.searchRequestQuery = trimmed
        store.showAfterClosing(.search) { dismiss() }
    }

    private func run(_ command: SwitcherCommand) {
        switch command {
        case .darkTheme: AppSettings.shared.setTheme(.dark)
        case .lightTheme: AppSettings.shared.setTheme(.light)
        case .newNote:
            if let entry = store.createNote(in: "") { choose(entry); return }
        case .trash:
            store.showAfterClosing(.trash) { dismiss() }
            return
        }
        dismiss()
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
                .lineLimit(wrappingAtLargeSizes: 1)
            Spacer(minLength: Tokens.Spacing.s2)
            if !entry.parent.isEmpty {
                Text(verbatim: entry.parent.split(separator: "/").joined(separator: " › "))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .lineLimit(wrappingAtLargeSizes: 1)
                    .truncationMode(.head)
            }
        }
        .frame(minHeight: Tokens.Size.hitTarget)
        .contentShape(Rectangle())
    }
}

/// The quick switcher's commands, after ">" (flow 5 `quick-switcher-commands`, the owner's kept rows): the ones that
/// work from anywhere in the app.
enum SwitcherCommand: String, CaseIterable, Identifiable {
    case darkTheme, lightTheme, newNote, trash
    var id: String { rawValue }

    var title: String {
        switch self {
        case .darkTheme: KeptSearchL10n.tr("Dark theme")
        case .lightTheme: KeptSearchL10n.tr("Light theme")
        case .newNote: KeptSearchL10n.tr("New note")
        case .trash: KeptSearchL10n.tr("Open the Trash")
        }
    }

    var systemImage: String {
        switch self {
        case .darkTheme: "moon"
        case .lightTheme: "sun.max"
        case .newNote: "square.and.pencil"
        case .trash: "trash"
        }
    }

    /// The commands whose title holds `query` (all of them for an empty one).
    static func matching(_ query: String) -> [SwitcherCommand] {
        guard !query.isEmpty else { return allCases }
        return allCases.filter { $0.title.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
