// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Executable commands available directly from the Quick switcher (flow 5).
enum QuickSwitcherCommand: String, CaseIterable, Identifiable {
    case darkTheme
    case exportPDF
    case startRecording
    case summarizeNotebook

    var id: String { rawValue }

    var title: String {
        switch self {
        case .darkTheme: SearchL10n.tr("Dark theme")
        case .exportPDF: SearchL10n.tr("Export as PDF")
        case .startRecording: SearchL10n.tr("Start recording")
        case .summarizeNotebook: SearchL10n.tr("Summarize this notebook")
        }
    }

    var systemImage: String {
        switch self {
        case .darkTheme: "moon"
        case .exportPDF: "square.and.arrow.up"
        case .startRecording: "mic"
        case .summarizeNotebook: "sparkles"
        }
    }

    /// Inkstead's own AI command is clearly labeled as AI and hidden when AI is off.
    var isAI: Bool { self == .summarizeNotebook }

    var accessibilityIdentifier: String {
        switch self {
        case .darkTheme: "switcher.cmd.darkTheme"
        case .exportPDF: "switcher.cmd.exportPDF"
        case .startRecording: "switcher.cmd.startRecording"
        case .summarizeNotebook: "switcher.cmd.summarize"
        }
    }

    private var searchTerms: [String] {
        switch self {
        case .darkTheme: [title, "dark", "theme", "light", "appearance"]
        case .exportPDF: [title, "export", "pdf", "share"]
        case .startRecording: [title, "record", "recording", "audio", "voice", "mic"]
        case .summarizeNotebook: [title, "summarize", "summary", "ai", "notebook"]
        }
    }

    static func matching(query: String, isAIEnabled: Bool) -> [QuickSwitcherCommand] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return allCases.filter { command in
            if command.isAI && !isAIEnabled { return false }
            guard !needle.isEmpty else { return true }
            return command.searchTerms.contains {
                $0.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
            }
        }
    }
}

/// The quick switcher (ORG-11): type part of a name, press Return to open
/// the first match. With an empty query it shows recent items and commands.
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

    private var isAIEnabled: Bool {
        guard let ai = libraryAI(store.backend) else { return false }
        return ai.engineConfig(.summarize).engine != .off
    }

    private var matchingCommands: [QuickSwitcherCommand] {
        QuickSwitcherCommand.matching(query: trimmed, isAIEnabled: isAIEnabled)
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
                    if !items.isEmpty || !trimmed.isEmpty {
                        Section {
                            ForEach(items) { entry in
                                InkTapArea(inList: true) { choose(entry) } label: { SwitcherRow(entry: entry) }
                                    .listRowBackground(colors.surface)
                                    .accessibilityIdentifier("switcher.item")
                            }
                            if canCreate {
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
                            if !trimmed.isEmpty {
                                InkTapArea(inList: true, action: searchEverywhere) {
                                    Label {
                                        Text(verbatim: SearchL10n.format("Search everywhere for “%@”", trimmed))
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

                    if !matchingCommands.isEmpty {
                        Section {
                            ForEach(matchingCommands) { command in
                                InkTapArea(inList: true) {
                                    run(command)
                                } label: {
                                    SwitcherCommandRow(
                                        command: command,
                                        isDarkThemeOn: AppSettings.shared.theme == .dark
                                    )
                                }
                                .listRowBackground(colors.surface)
                                .accessibilityIdentifier(command.accessibilityIdentifier)
                            }
                        } header: {
                            Text(search: "Commands")
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .overlay {
                    if items.isEmpty, trimmed.isEmpty, matchingCommands.isEmpty {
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
        } else if let command = matchingCommands.first, !trimmed.isEmpty {
            run(command)
        } else if canCreate {
            create()
        } else if !trimmed.isEmpty {
            searchEverywhere()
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

    private func searchEverywhere() {
        let queryToOpen = trimmed
        dismiss()
        store.openSearch(query: queryToOpen)
    }

    private func run(_ command: QuickSwitcherCommand) {
        dismiss()
        store.runQuickCommand(command)
    }
}

private struct SwitcherCommandRow: View {
    let command: QuickSwitcherCommand
    let isDarkThemeOn: Bool

    @Environment(\.inkColors) private var colors

    var body: some View {
        HStack(spacing: Tokens.Spacing.s3) {
            Image(systemName: command.systemImage)
                .foregroundStyle(colors.accent)
                .frame(width: 24)
            Text(verbatim: command.title)
                .foregroundStyle(colors.onSurface)
                .lineLimit(wrappingAtLargeSizes: 1)
            Spacer(minLength: Tokens.Spacing.s2)
            if command.isAI {
                Text(ai: "AI")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(colors.onAccentContainer)
                    .padding(.horizontal, Tokens.Spacing.s2)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(colors.accentContainer))
                    .overlay(Capsule().strokeBorder(colors.accent, lineWidth: 1))
            } else if command == .darkTheme, isDarkThemeOn {
                Text(search: "On")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .frame(minHeight: Tokens.Size.hitTarget)
        .contentShape(Rectangle())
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
