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

/// The kind filter in the Kind menu; it adds `kind:` to the query.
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

/// The source tabs above the results (flow 5, AUD-14); each shows its count.
enum SearchSourceTab: String, CaseIterable, Identifiable {
    case all, handwriting, audio, pdf, typed, scans

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: SearchL10n.tr("All")
        case .handwriting: SearchL10n.tr("Handwriting")
        case .audio: SearchL10n.tr("Audio")
        case .pdf: SearchL10n.tr("PDF")
        case .typed: SearchL10n.tr("Typed")
        case .scans: SearchL10n.tr("Scans")
        }
    }

    func contains(_ source: InkHitSource) -> Bool {
        switch self {
        case .all: true
        case .handwriting: source == .handwriting
        case .audio: source == .transcript
        case .pdf: source == .pdf
        case .typed: source == .text || source == .title
        case .scans: source == .scan
        }
    }

    func count(in hits: [InkSourceHit]) -> Int {
        hits.filter { contains($0.source) }.count
    }
}

/// One note, notebook or file in the results with its hits.
struct SearchGroup: Identifiable, Hashable {
    var path: String
    var title: String
    var kind: EntryKind
    var hits: [InkSourceHit]

    var id: String { path }

    /// Groups hits by path, keeping the core's order of first appearance.
    static func group(_ results: [InkSourceHit]) -> [SearchGroup] {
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

/// Where a hit sits, as its label shows it ("Handwriting, p. 3", "Audio, 16:44").
enum SearchHitLabel {
    static func text(_ hit: InkSourceHit) -> String {
        switch hit.source {
        case .handwriting:
            if let page = hit.page { return SearchL10n.format("Handwriting, p. %lld", page + 1) }
            return SearchL10n.tr("Handwriting")
        case .scan:
            if let page = hit.page { return SearchL10n.format("Scan, p. %lld", page + 1) }
            return SearchL10n.tr("Scan, photo")
        case .pdf:
            return SearchL10n.format("PDF, p. %lld", (hit.page ?? 0) + 1)
        case .transcript:
            let at = UInt64(max(0, hit.atMs ?? 0))
            return SearchL10n.format("Audio, %@", AudioTime.clock(at))
        case .text:
            return SearchL10n.format("Text, line %lld", hit.line + 1)
        case .title:
            return SearchL10n.tr("Name")
        }
    }

    static func systemImage(_ source: InkHitSource) -> String {
        switch source {
        case .handwriting: "scribble"
        case .scan: "doc.viewfinder"
        case .pdf: "doc.richtext"
        case .transcript: "waveform"
        case .text: "text.alignleft"
        case .title: "textformat"
        }
    }
}

/// Search everything (flow 5, ORG-09 and AUD-14): typed text, names,
/// handwriting, scans, PDF text and spoken words.
struct SearchScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors

    @State private var query = ""
    @State private var kind = SearchKindFilter.all
    @State private var tab = SearchSourceTab.all
    @State private var results = InkSearchResults.empty
    @State private var searchedQuery = ""
    @State private var isSearching = false
    @State private var recent = RecentSearches.load()
    @FocusState private var fieldFocused: Bool

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var shownHits: [InkSourceHit] { results.hits.filter { tab.contains($0.source) } }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(colors.outline)
            content
        }
        .background(colors.surface)
        .navigationTitle(Text("Search"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(query)|\(kind.rawValue)|\(store.revision)|\(store.indexState.ready)") {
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
                    Text(search: "Search, also handwriting")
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
                    ForEach(SearchSourceTab.allCases) { source in
                        let count = source.count(in: results.hits)
                        FilterChip(
                            title: source.title, count: trimmed.isEmpty ? nil : count,
                            isOn: tab == source, isDimmed: source != .all && count == 0 && !trimmed.isEmpty
                        ) {
                            tab = source
                        }
                        .accessibilityIdentifier("search.source.\(source.rawValue)")
                    }
                    kindMenu
                }
            }
            IndexBanner()
            if results.pendingPages > 0, !trimmed.isEmpty {
                pendingBanner
            }
        }
        .padding(.horizontal, Tokens.Spacing.s4)
        .padding(.vertical, Tokens.Spacing.s3)
        .frame(maxWidth: 820)
        .frame(maxWidth: .infinity)
    }

    private var kindMenu: some View {
        Menu {
            Picker(selection: $kind) {
                ForEach(SearchKindFilter.allCases) { k in
                    Text(k.title).tag(k)
                }
            } label: {
                Text(search: "Kind")
            }
        } label: {
            HStack(spacing: Tokens.Spacing.s1) {
                if kind == .all {
                    Text(search: "Kind")
                } else {
                    Text(kind.title)
                }
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(kind == .all ? colors.onSurface : colors.onAccentContainer)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(height: 32)
            .background(Capsule().fill(kind == .all ? colors.surfaceRaised : colors.accentContainer))
            .overlay(Capsule().strokeBorder(kind == .all ? colors.outline : Color.clear, lineWidth: 1))
        }
        .accessibilityIdentifier("search.kind")
    }

    private var pendingBanner: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            ProgressView()
                .controlSize(.small)
            Text(verbatim: SearchL10n.format("%lld pages are still being recognized. Results fill in as they finish.", results.pendingPages))
                .font(.footnote)
                .foregroundStyle(colors.onSurfaceMuted)
        }
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surfaceSunken))
        .accessibilityIdentifier("search.pending")
    }

    @ViewBuilder
    private var content: some View {
        if trimmed.isEmpty {
            recentList
        } else if shownHits.isEmpty, !isSearching, searchedQuery == trimmed {
            ContentUnavailableView {
                Label("Nothing found", systemImage: "magnifyingglass")
            } description: {
                Text(search: "Check the spelling, try another source tab, or remove a filter.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            resultList
        }
    }

    private var resultList: some View {
        let groups = SearchGroup.group(shownHits)
        return List {
            Section {
                ForEach(groups) { group in
                    SearchGroupView(group: group, onOpen: open)
                        .listRowBackground(colors.surface)
                        .listRowSeparatorTint(colors.outline)
                }
            } header: {
                Text(verbatim: SearchL10n.format("%lld results", shownHits.count) + " " + SearchL10n.format("in %lld items", groups.count))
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
                Text(search: "Search finds typed text, handwriting, PDF text, scans and spoken words. Use \"quotes\" for a phrase, -word to leave a word out, or in:handwriting, in:audio, in:pdf for one source.")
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

    /// Opens the item at the hit: the page with the words boxed, the
    /// recording a little before the word, the PDF page or the note line.
    private func open(_ hit: InkSourceHit) {
        remember()
        let origin = L10n.tr("Search")
        switch hit.source {
        case .transcript:
            if hit.kind == .notebook, let rec = hit.target {
                // Start 2 s before the word (ORG-09).
                let at = UInt64(max(0, (hit.atMs ?? 0) - 2000))
                let link = InkTimeLink(
                    notebook: hit.path, rec: rec, ext: "m4a", atMs: at, filePath: hit.path + "/audio/" + rec + ".m4a"
                )
                store.open(timeLink: link, from: origin)
            } else {
                store.open(path: hit.path, from: origin)
            }
        case .handwriting:
            if hit.kind == .notebook {
                store.open(path: hit.path, from: origin, pageID: hit.pageID, searchBoxes: hit.boxes.map(\.rect))
            } else {
                store.open(path: hit.path, from: origin, pageID: hit.page.map { String($0) })
            }
        case .pdf, .scan:
            store.open(path: hit.path, from: origin, pageID: hit.page.map { String($0) })
        case .text, .title:
            store.open(path: hit.path, line: hit.kind == .note ? hit.line : nil, from: origin)
        }
    }

    private func runSearch() async {
        let text = trimmed
        guard !text.isEmpty, let backend = store.backend else {
            results = .empty
            searchedQuery = ""
            return
        }
        // Wait for typing to pause.
        try? await Task.sleep(for: .milliseconds(80))
        guard !Task.isCancelled else { return }
        isSearching = true
        let coreQuery = kind.apply(to: text)
        let found = await Task.detached(priority: .userInitiated) { () -> InkSearchResults in
            if let sources = backend as? SourceSearchBackend {
                return (try? sources.searchAll(coreQuery, limit: 200)) ?? .empty
            }
            return InkSearchResults(textHits: (try? backend.search(coreQuery, limit: 200)) ?? [])
        }.value
        guard !Task.isCancelled else { return }
        results = found
        searchedQuery = text
        isSearching = false
    }
}

private struct FilterChip: View {
    let title: String
    var count: Int?
    let isOn: Bool
    var isDimmed = false
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        Button(action: action) {
            HStack(spacing: Tokens.Spacing.s1) {
                Text(verbatim: title)
                if let count {
                    Text(verbatim: "\(count)")
                        .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurfaceMuted)
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(isOn ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(height: 32)
            .background(Capsule().fill(isOn ? colors.accentContainer : colors.surfaceRaised))
            .overlay(Capsule().strokeBorder(isOn ? Color.clear : colors.outline, lineWidth: 1))
            .opacity(isDimmed ? 0.5 : 1)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// One result: the item's title and folder, then up to three hits with
/// their place.
private struct SearchGroupView: View {
    let group: SearchGroup
    let onOpen: (InkSourceHit) -> Void

    @Environment(\.inkColors) private var colors

    private var snippets: [InkSourceHit] {
        group.hits.filter { !SnippetText.plain($0.snippet).trimmingCharacters(in: .whitespaces).isEmpty }
    }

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
                            .lineLimit(wrappingAtLargeSizes: 1)
                        let folder = LibraryPath.parent(group.path)
                        if !folder.isEmpty {
                            Text(verbatim: folder.split(separator: "/").joined(separator: " › "))
                                .font(.caption)
                                .foregroundStyle(colors.onSurfaceMuted)
                                .lineLimit(wrappingAtLargeSizes: 1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("search.result")

            ForEach(snippets.prefix(3)) { hit in
                Button {
                    onOpen(hit)
                } label: {
                    SourceHitRow(hit: hit)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.leading, 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("search.hit.\(hit.source.rawValue)")
            }
            if snippets.count > 3 {
                Text(verbatim: SearchL10n.format("%lld more", snippets.count - 3))
                    .font(.caption)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.leading, 28)
            }
        }
        .padding(.vertical, Tokens.Spacing.s1)
    }
}

/// A hit's place and snippet.
private struct SourceHitRow: View {
    let hit: InkSourceHit

    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Tokens.Spacing.s1) {
                Image(systemName: SearchHitLabel.systemImage(hit.source))
                    .font(.caption)
                    .foregroundStyle(colors.accent)
                Text(verbatim: SearchHitLabel.text(hit))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(colors.onSurfaceMuted)
                if let speaker = hit.speaker, !speaker.isEmpty {
                    Text(verbatim: "· " + speaker)
                        .font(.caption)
                        .foregroundStyle(colors.onSurfaceMuted)
                        .lineLimit(wrappingAtLargeSizes: 1)
                }
            }
            HighlightedSnippet(snippet: hit.snippet)
                .italic(hit.source == .handwriting)
            if hit.likely {
                Text(search: "Matched a likely reading")
                    .font(.caption2)
                    .foregroundStyle(colors.onSurfaceMuted)
            }
        }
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
