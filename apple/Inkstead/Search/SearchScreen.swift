// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Recent searches, kept per device (ORG-10).
enum RecentSearches {
    static let key = "search.recent"
    static let limit = 20

    static func load(_ defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: key) ?? []
    }

    /// Puts `query` first, without duplicates, keeping the last `limit`.
    static func add(_ query: String, to list: [String]) -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return list }
        var result = list.filter { $0 != trimmed }
        result.insert(trimmed, at: 0)
        return Array(result.prefix(limit))
    }

    static func save(_ list: [String], _ defaults: UserDefaults = .standard) {
        defaults.set(list, forKey: key)
    }
}

/// The kind filters above the results; each adds `kind:` to the query.
enum SearchKindFilter: String, CaseIterable, Identifiable {
    case all, note, notebook, file

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All"
        case .note: "Notes"
        case .notebook: "Notebooks"
        case .file: "Files"
        }
    }

    /// The query sent to the core.
    func apply(to query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard self != .all, !trimmed.isEmpty else { return trimmed }
        return trimmed + " kind:" + rawValue
    }
}

/// One note or file in the results with its matching lines.
struct SearchGroup: Identifiable, Hashable {
    var path: String
    var title: String
    var kind: EntryKind
    var hits: [SearchResult]

    var id: String { path }

    /// Groups hits by path, keeping the core's order of first appearance.
    static func group(_ results: [SearchResult]) -> [SearchGroup] {
        var order: [String] = []
        var groups: [String: SearchGroup] = [:]
        for hit in results {
            if groups[hit.path] == nil {
                order.append(hit.path)
                groups[hit.path] = SearchGroup(path: hit.path, title: hit.title, kind: hit.kind, hits: [])
            }
            groups[hit.path]?.hits.append(hit)
        }
        return order.compactMap { groups[$0] }
    }
}

/// Full-text search over the library (flow 5, ORG-10).
struct SearchScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var query = ""
    @State private var filter = SearchKindFilter.all
    @State private var groups: [SearchGroup] = []
    @State private var hitCount = 0
    @State private var searchedQuery = ""
    @State private var isSearching = false
    @State private var recent = RecentSearches.load()
    @FocusState private var fieldFocused: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(colors.outline)
            content
        }
        .background(colors.surface)
        .navigationTitle(Text("Search"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(query)|\(filter.rawValue)|\(store.revision)|\(store.indexState.ready)") {
            await runSearch()
        }
        .onAppear { fieldFocused = true }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            HStack(spacing: Tokens.Spacing.s2) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(colors.onSurfaceMuted)
                TextField(text: $query) {
                    Text("Search notes, notebooks and files")
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($fieldFocused)
                .onSubmit(remember)
                .accessibilityIdentifier("search.field")
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text("Clear"))
                }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(height: Tokens.Size.hitTarget)
            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(colors.surfaceSunken))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s2) {
                    ForEach(SearchKindFilter.allCases) { kind in
                        FilterChip(title: kind.title, isOn: filter == kind) { filter = kind }
                            .accessibilityIdentifier("search.filter.\(kind.rawValue)")
                    }
                }
            }
            IndexBanner()
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .frame(maxWidth: 820)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var content: some View {
        if trimmed.isEmpty {
            recentList
        } else if groups.isEmpty, !isSearching, searchedQuery == trimmed {
            ContentUnavailableView {
                Label("Nothing found", systemImage: "magnifyingglass")
            } description: {
                Text("Try other words, or remove a filter.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            results
        }
    }

    private var results: some View {
        List {
            Section {
                ForEach(groups) { group in
                    SearchGroupView(group: group) { hit in
                        remember()
                        store.open(path: hit.path, line: hit.kind == .note ? hit.line : nil, from: L10n.tr("Search"))
                    }
                    .listRowBackground(colors.surface)
                    .listRowSeparatorTint(colors.outline)
                }
            } header: {
                Text("\(hitCount) results")
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .accessibilityIdentifier("search.results")
    }

    @ViewBuilder
    private var recentList: some View {
        if recent.isEmpty {
            ContentUnavailableView {
                Label("Search your library", systemImage: "magnifyingglass")
            } description: {
                Text("Use \"quotes\" for a phrase, -word to leave a word out, tag:#name, path:folder or title:word.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                Section {
                    ForEach(recent, id: \.self) { item in
                        Button {
                            query = item
                        } label: {
                            Label {
                                Text(verbatim: item).foregroundStyle(colors.onSurface)
                            } icon: {
                                Image(systemName: "clock.arrow.circlepath").foregroundStyle(colors.onSurfaceMuted)
                            }
                        }
                        .listRowBackground(colors.surface)
                    }
                    .onDelete { offsets in
                        recent.remove(atOffsets: offsets)
                        RecentSearches.save(recent)
                    }
                } header: {
                    HStack {
                        Text("Recent searches")
                        Spacer()
                        Button("Clear") {
                            recent = []
                            RecentSearches.save(recent)
                        }
                        .font(.footnote)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    private func remember() {
        recent = RecentSearches.add(trimmed, to: recent)
        RecentSearches.save(recent)
    }

    private func runSearch() async {
        let text = trimmed
        guard !text.isEmpty, let backend = store.backend else {
            groups = []
            hitCount = 0
            searchedQuery = ""
            return
        }
        // Wait for typing to pause.
        try? await Task.sleep(for: .milliseconds(80))
        guard !Task.isCancelled else { return }
        isSearching = true
        let coreQuery = filter.apply(to: text)
        let found = await Task.detached(priority: .userInitiated) {
            (try? backend.search(coreQuery, limit: 200)) ?? []
        }.value
        guard !Task.isCancelled else { return }
        groups = SearchGroup.group(found)
        hitCount = found.count
        searchedQuery = text
        isSearching = false
    }
}

private struct FilterChip: View {
    let title: LocalizedStringKey
    let isOn: Bool
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
                .padding(.horizontal, Tokens.Spacing.s3)
                .frame(height: 32)
                .background(Capsule().fill(isOn ? colors.accentContainer : colors.surfaceRaised))
                .overlay(Capsule().strokeBorder(isOn ? Color.clear : colors.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// One result: the item's title and path, then each matching line.
private struct SearchGroupView: View {
    let group: SearchGroup
    let onOpen: (SearchResult) -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
            Button {
                if let first = group.hits.first { onOpen(first) }
            } label: {
                HStack(spacing: Tokens.Spacing.s2) {
                    Image(systemName: group.kind.systemImage)
                        .foregroundStyle(colors.accent)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: group.title)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(1)
                        let folder = LibraryPath.parent(group.path)
                        if !folder.isEmpty {
                            Text(verbatim: folder.split(separator: "/").joined(separator: " › "))
                                .font(.caption)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.result")

            ForEach(group.hits.prefix(5)) { hit in
                if !SnippetText.plain(hit.snippet).trimmingCharacters(in: .whitespaces).isEmpty {
                    Button {
                        onOpen(hit)
                    } label: {
                        HighlightedSnippet(snippet: hit.snippet)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if group.hits.count > 5 {
                Text("\(group.hits.count - 5) more matches")
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.leading, 28)
            }
        }
        .padding(.vertical, Tokens.Spacing.s1)
    }
}

/// A snippet with the matches marked (U+0002 ... U+0003 from the core).
struct HighlightedSnippet: View {
    let snippet: String
    var lineLimit = 2

    @Environment(\.inkColors) private var colors

    var body: some View {
        Text(attributed)
            .font(.subheadline)
            .foregroundStyle(colors.onSurfaceMuted)
            .lineLimit(lineLimit)
            .multilineTextAlignment(.leading)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for part in SnippetText.parts(snippet) {
            var piece = AttributedString(part.text)
            if part.isMatch {
                piece.foregroundColor = colors.onSurface
                piece.backgroundColor = Tokens.Ink.hlYellow.opacity(0.45)
                piece.inlinePresentationIntent = .stronglyEmphasized
            }
            result.append(piece)
        }
        return result
    }
}
