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

    var summaryTitle: String {
        switch self {
        case .all: SearchL10n.tr("All")
        case .note: SearchL10n.tr("Notes")
        case .notebook: SearchL10n.tr("Notebooks")
        case .file: SearchL10n.tr("Files")
        }
    }

    /// The query sent to the core.
    func apply(to query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard self != .all, !trimmed.isEmpty else { return trimmed }
        return trimmed + " kind:" + rawValue
    }
}

/// Pure helpers for building, summarizing and applying saved searches (smart folders, flow 5).
enum SavedSearchQuery {
    static func coreQuery(
        query: String,
        kind: SearchKindFilter,
        folder: String? = nil,
        tag: String? = nil
    ) -> String {
        var parts: [String] = []
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        if let folder = cleanOptional(folder) {
            let escaped = folder.contains(" ") ? "\"\(folder)\"" : folder
            parts.append("folder:\(escaped)")
        }
        if let tag = cleanOptional(tag.map(TagActions.clean)) {
            parts.append("tag:\(tag)")
        }
        if kind != .all {
            parts.append("kind:\(kind.rawValue)")
        }
        return parts.joined(separator: " ")
    }

    static func kindFilter(for raw: String?) -> SearchKindFilter {
        guard let raw else { return .all }
        return SearchKindFilter(rawValue: raw) ?? .all
    }

    static func kindValue(for filter: SearchKindFilter) -> String? {
        filter == .all ? nil : filter.rawValue
    }

    static func entry(
        id: String = "",
        name: String,
        query: String,
        kind: SearchKindFilter,
        folder: String? = nil,
        tag: String? = nil
    ) -> SavedSearchEntry {
        SavedSearchEntry(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            query: query.trimmingCharacters(in: .whitespacesAndNewlines),
            folder: cleanOptional(folder),
            tag: cleanOptional(tag.map(TagActions.clean)),
            kind: kindValue(for: kind)
        )
    }

    static func summary(for search: SavedSearchEntry) -> String {
        var parts: [String] = []
        let trimmed = search.query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        if let folder = cleanOptional(search.folder) { parts.append(folder) }
        if let tag = cleanOptional(search.tag.map(TagActions.clean)) { parts.append("#" + tag) }
        if let rawKind = search.kind, let filter = SearchKindFilter(rawValue: rawKind), filter != .all {
            parts.append(filter.summaryTitle)
        }
        return parts.joined(separator: " · ")
    }

    private static func cleanOptional(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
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
    @State private var folderFilter: String?
    @State private var tagFilter: String?
    @State private var tab = SearchSourceTab.all
    @State private var results = InkSearchResults.empty
    @State private var searchedQuery = ""
    @State private var isSearching = false
    @State private var recent = RecentSearches.load()
    @State private var savingSearch = false
    @State private var saveSearchName = ""
    @State private var renamingSavedSearch: SavedSearchEntry?
    @State private var renameSavedSearchName = ""
    private let queue = HandwritingQueue.shared
    @FocusState private var fieldFocused: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var effectiveQuery: String {
        SavedSearchQuery.coreQuery(query: trimmed, kind: kind, folder: folderFilter, tag: tagFilter)
    }

    private var hasActiveSearch: Bool { !effectiveQuery.isEmpty }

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
        // The page shows "Search" itself, large, with the count beside it.
        .toolbar(removing: .title)
        // Pages the background queue reads (HandwritingQueue.swift) fill in as they finish.
        .task(id: "\(query)|\(kind.rawValue)|\(folderFilter ?? "")|\(tagFilter ?? "")|\(store.revision)|\(store.indexState.ready)|\(queue.finished)") {
            await runSearch()
        }
        .onChange(of: store.searchRequest, initial: true) { _, requested in
            guard let requested else { return }
            store.searchRequest = nil
            applySavedSearch(requested)
        }
        .inkAlert(
            Text(search: "Save search"),
            isPresented: $savingSearch,
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { saveSearchName = "" },
                InkAlertAction(Text("Save")) {
                    let entry = SavedSearchQuery.entry(
                        name: saveSearchName,
                        query: trimmed,
                        kind: kind,
                        folder: folderFilter,
                        tag: tagFilter
                    )
                    if store.saveSearch(entry) != nil {
                        saveSearchName = ""
                    }
                },
            ],
            field: AnyView(
                InkTextField(Text(search: "Smart folder name"), text: $saveSearchName)
                    .accessibilityIdentifier("search.saveNameField")
            )
        )
        .inkAlert(
            Text(search: "Rename saved search"),
            isPresented: Binding(get: { renamingSavedSearch != nil }, set: { if !$0 { renamingSavedSearch = nil } }),
            actions: [
                InkAlertAction(Text("Cancel"), role: .cancel) { renamingSavedSearch = nil },
                InkAlertAction(Text("Rename")) {
                    guard var updated = renamingSavedSearch else { return }
                    renamingSavedSearch = nil
                    updated.name = renameSavedSearchName
                    store.saveSearch(updated)
                },
            ],
            field: AnyView(
                InkTextField(Text(search: "Smart folder name"), text: $renameSavedSearchName)
                    .accessibilityIdentifier("search.renameSavedField")
            )
        )
        .onAppear {
            if !hasActiveSearch { fieldFocused = true }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s3) {
            // "Search" and the count, as in the prototype's header.
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Spacing.s3) {
                Text("Search")
                    .font(.title.bold())
                    .foregroundStyle(colors.onSurface)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if hasActiveSearch, searchedQuery == effectiveQuery {
                    Text(verbatim: SearchL10n.format("%lld results", shownHits.count) + " " + SearchL10n.format("in %lld items", SearchGroup.group(shownHits).count))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                if hasActiveSearch {
                    InkButton(SearchL10n.tr("Save search"), variant: .secondary) {
                        saveSearchName = trimmed.isEmpty ? SavedSearchQuery.summary(for: SavedSearchQuery.entry(name: "", query: trimmed, kind: kind, folder: folderFilter, tag: tagFilter)) : trimmed
                        savingSearch = true
                    }
                    .controlSize(.small)
                    .accessibilityIdentifier("search.save")
                }
            }
            InkSearchField(
                Text(search: "Search, also handwriting"),
                text: $query,
                cancelLabel: Text("Cancel"),
                focus: $fieldFocused,
                fieldIdentifier: "search.field",
                onSubmit: remember
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)

            // Kind beside the source tabs when both fit; else on its own row under the tabs, which scroll
            // sideways, so it isn't carried off the screen with them (batch 11, largest size and Arabic).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Tokens.Spacing.s3) {
                    sourceTabs
                    kindMenu
                }
                VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        sourceTabs
                    }
                    kindMenu
                }
            }
            if folderFilter != nil || tagFilter != nil {
                activeFilterChips
            }
            IndexBanner()
            if pendingPages > 0, hasActiveSearch {
                pendingBanner
            }
            if queue.closedNotebooks > 0, hasActiveSearch {
                lockedNote
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, Tokens.Spacing.s4)
        .padding(.bottom, Tokens.Spacing.s2)
        .frame(maxWidth: 1100)
        .frame(maxWidth: .infinity)
    }

    /// The source tabs on one sunken track, the open one raised.
    private var sourceTabs: some View {
        HStack(spacing: Tokens.Spacing.s1) {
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
        }
        .padding(Tokens.Spacing.s1)
        .background(RoundedRectangle(cornerRadius: 13).fill(colors.surfaceSunken))
    }

    private var kindMenu: some View {
        InkMenuButton {
            InkPicker(selection: $kind, kind: .inline) {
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
            // It grows with the text instead of cutting the word off (UI-21).
            .padding(.vertical, Tokens.Spacing.s1)
            .frame(minHeight: 32)
            .background(Capsule().fill(kind == .all ? colors.surfaceRaised : colors.accentContainer))
            .overlay(Capsule().strokeBorder(kind == .all ? colors.outline : Color.clear, lineWidth: 1))
        }
        .accessibilityIdentifier("search.kind")
    }

    private var pendingBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "text.viewfinder")
                .font(.subheadline)
            Text(verbatim: SearchL10n.format("%lld pages are still being recognized. Results fill in as they finish.", pendingPages)
                + (pausedReason.map { " " + $0 } ?? ""))
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(colors.onSurface)
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(colors.warningContainer))
        .accessibilityIdentifier("search.pending")
    }

    /// Pages with handwriting the core still reads, and pictures on
    /// notebook pages the app still reads (the core counts only the first).
    private var pendingPages: Int {
        HandwritingQueueRules.pending(core: results.pendingPages, pictures: queue.unreadPictures)
    }

    /// Why the count stands still, when the reason lasts.
    private var pausedReason: String? {
        switch queue.pause {
        case .recording: SearchL10n.tr("Paused while you record.")
        case .lowPower: SearchL10n.tr("Paused while Low Power Mode is on.")
        case .hot: SearchL10n.tr("Paused while the iPad cools down.")
        case .waitsForCharger: SearchL10n.tr("Waits for the charger, or until the iPad is left alone for a while.")
        case .writing, .touching, .background, nil: nil
        }
    }

    /// Locked and encrypted notebooks are not read for search.
    private var lockedNote: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock")
                .font(.subheadline)
                .accessibilityHidden(true)
            Text(search: "Handwriting in locked notebooks can’t be found while they are locked.")
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(colors.onSurfaceMuted)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("search.locked")
    }

    private var activeFilterChips: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            if let folder = folderFilter {
                removableFilterChip(title: folder, systemImage: "folder", id: "search.filter.folder") {
                    folderFilter = nil
                }
            }
            if let tag = tagFilter {
                removableFilterChip(title: "#" + TagActions.clean(tag), systemImage: "tag", id: "search.filter.tag") {
                    tagFilter = nil
                }
            }
        }
    }

    private func removableFilterChip(title: String, systemImage: String, id: String, onRemove: @escaping () -> Void) -> some View {
        InkTapArea(action: onRemove) {
            HStack(spacing: Tokens.Spacing.s1) {
                Image(systemName: systemImage)
                    .font(.caption)
                Text(verbatim: title)
                    .font(.footnote.weight(.medium))
                    .lineLimit(1)
                Image(systemName: "xmark")
                    .font(.caption2.weight(.semibold))
            }
            .foregroundStyle(colors.onAccentContainer)
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s1)
            .frame(minHeight: 32)
            .background(Capsule().fill(colors.accentContainer))
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier(id)
    }

    @ViewBuilder
    private var content: some View {
        if !hasActiveSearch {
            recentList
        } else if shownHits.isEmpty, !isSearching, searchedQuery == effectiveQuery {
            InkEmptyState(
                systemImage: "magnifyingglass",
                title: Text(verbatim: SearchL10n.format("Nothing found for ‘%@’.", effectiveQuery)),
                message: Text(search: "Check the spelling, try another source tab, or remove a filter.")
            )
        } else {
            resultList
        }
    }

    private var resultList: some View {
        // The items as cards in two columns, each filled in turn like the prototype's.
        let groups = SearchGroup.group(shownHits)
        return GeometryReader { proxy in
            let columns = proxy.size.width >= 700 && !dynamicTypeSize.isAccessibilitySize ? 2 : 1
            ScrollView {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(0..<columns, id: \.self) { column in
                        LazyVStack(spacing: 14) {
                            ForEach(Array(groups.enumerated()).filter { $0.offset % columns == column }, id: \.element.id) { _, group in
                                SearchGroupView(group: group, onOpen: open)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .top)
                    }
                }
                .padding(.horizontal, 28)
                .padding(.vertical, Tokens.Spacing.s3)
                .frame(maxWidth: 1100)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .accessibilityIdentifier("search.results")
    }

    @ViewBuilder
    private var recentList: some View {
        if store.savedSearches.isEmpty, recent.isEmpty {
            ContentUnavailableView {
                Label("Search your library", systemImage: "magnifyingglass")
            } description: {
                Text(search: "Search finds typed text, handwriting, PDF text, scans and spoken words. Use \"quotes\" for a phrase, -word to leave a word out, or in:handwriting, in:audio, in:pdf for one source.")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List {
                if !store.savedSearches.isEmpty {
                    Section {
                        ForEach(store.savedSearches) { saved in
                            InkTapArea(inList: true) {
                                applySavedSearch(saved)
                            } label: {
                                HStack(spacing: Tokens.Spacing.s3) {
                                    Image(systemName: "folder.badge.gearshape")
                                        .foregroundStyle(colors.accent)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(verbatim: saved.name)
                                            .font(.body.weight(.medium))
                                            .foregroundStyle(colors.onSurface)
                                        let detail = SavedSearchQuery.summary(for: saved)
                                        if !detail.isEmpty {
                                            Text(verbatim: detail)
                                                .font(.caption)
                                                .foregroundStyle(colors.onSurfaceMuted)
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                InkMenuItemButton(role: .destructive) {
                                    store.deleteSavedSearch(id: saved.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                InkMenuItemButton {
                                    renameSavedSearchName = saved.name
                                    renamingSavedSearch = saved
                                } label: {
                                    Label("Rename…", systemImage: "pencil")
                                }
                                Divider()
                                InkMenuItemButton(role: .destructive) {
                                    store.deleteSavedSearch(id: saved.id)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                            .listRowBackground(colors.surface)
                            .accessibilityIdentifier("search.saved")
                        }
                    } header: {
                        Text(search: "Saved searches")
                    }
                }
                if !recent.isEmpty {
                    Section {
                        ForEach(recent, id: \.self) { item in
                            InkTapArea(inList: true) {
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
                            InkBarButton("Clear") {
                                recent = []
                                RecentSearches.save(recent)
                            }
                            .font(.footnote)
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
    }

    private func applySavedSearch(_ saved: SavedSearchEntry) {
        query = saved.query
        kind = SavedSearchQuery.kindFilter(for: saved.kind)
        folderFilter = saved.folder
        tagFilter = saved.tag
        tab = .all
        fieldFocused = false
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
        case .scan where hit.kind == .notebook:
            // A scan on a notebook page: that page, the words boxed.
            store.open(path: hit.path, from: origin, pageID: hit.pageID, searchBoxes: hit.boxes.map(\.rect))
        case .pdf, .scan:
            store.open(path: hit.path, from: origin, pageID: hit.page.map { String($0) })
        case .text, .title:
            store.open(path: hit.path, line: hit.kind == .note ? hit.line : nil, from: origin)
        }
    }

    private func runSearch() async {
        let coreQuery = effectiveQuery
        guard !coreQuery.isEmpty, let backend = store.backend else {
            results = .empty
            searchedQuery = ""
            return
        }
        // Wait for typing to pause.
        try? await Task.sleep(for: .milliseconds(80))
        guard !Task.isCancelled else { return }
        isSearching = true
        let found = await Task.detached(priority: .userInitiated) { () -> InkSearchResults in
            if let sources = backend as? SourceSearchBackend {
                var found = (try? sources.searchAll(coreQuery, limit: 200)) ?? .empty
                // Words on a notebook's scans: on the page that carries them.
                found.hits = NotebookPictureReader.place(found.hits, library: backend)
                return found
            }
            return InkSearchResults(textHits: (try? backend.search(coreQuery, limit: 200)) ?? [])
        }.value
        guard !Task.isCancelled else { return }
        results = found
        searchedQuery = coreQuery
        isSearching = false
    }
}

/// A source tab: raised on the track when open, with its count.
private struct FilterChip: View {
    let title: String
    var count: Int?
    let isOn: Bool
    var isDimmed = false
    let action: () -> Void

    @Environment(\.inkColors) private var colors

    var body: some View {
        InkTapArea(action: action) {
            HStack(spacing: 6) {
                Text(verbatim: title)
                    .fontWeight(.semibold)
                if let count {
                    Text(verbatim: "\(count)")
                        .fontWeight(.medium)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
            }
            .font(.subheadline)
            .foregroundStyle(colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: 36)
            .background {
                if isOn {
                    RoundedRectangle(cornerRadius: Tokens.Radius.m)
                        .fill(colors.surfaceRaised)
                        .shadow(color: .black.opacity(0.08), radius: 1.5, y: 1)
                }
            }
            .opacity(isDimmed ? 0.5 : 1)
            .contentShape(Rectangle())
        }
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
        VStack(alignment: .leading, spacing: 10) {
            InkTapArea {
                if let first = group.hits.first { onOpen(first) }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: group.kind.systemImage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.accent)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(SearchResultTokens.matchFill(colors)))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: group.title)
                            .font(.subheadline.weight(.semibold))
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
                    if snippets.count > 3 {
                        Text(verbatim: SearchL10n.format("%lld more", snippets.count - 3))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(colors.accent)
                    }
                }
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("search.result")

            VStack(spacing: 6) {
                ForEach(snippets.prefix(3)) { hit in
                    InkTapArea {
                        onOpen(hit)
                    } label: {
                        SourceHitRow(hit: hit)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, Tokens.Spacing.s2)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surface))
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("search.hit.\(hit.source.rawValue)")
                }
            }
        }
        .padding(Tokens.Spacing.s3)
        .background(RoundedRectangle(cornerRadius: Tokens.Radius.l).fill(colors.surfaceRaised))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l).strokeBorder(SearchResultTokens.cardEdge(colors)))
    }
}

/// A hit's place and snippet; handwriting in a notebook as a strip of its
/// ink with the word ringed (flow 5).
private struct SourceHitRow: View {
    let hit: InkSourceHit

    @Environment(\.inkColors) private var colors
    @Environment(LibraryStore.self) private var store

    private var showsInk: Bool { hit.source == .handwriting && hit.kind == .notebook && store.backend != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Spacing.s1) {
            HStack(spacing: Tokens.Spacing.s1) {
                Image(systemName: SearchHitLabel.systemImage(hit.source))
                    .font(.caption)
                    .foregroundStyle(colors.accent)
                    .accessibilityHidden(true)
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
            if showsInk, let library = store.backend {
                InkHitCrop(hit: hit, library: library)
            } else {
                HighlightedSnippet(snippet: hit.snippet)
                    .italic(hit.source == .handwriting)
            }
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
            .foregroundStyle(colors.onSurface)
            .lineLimit(lineLimit)
            .multilineTextAlignment(.leading)
    }

    private var attributed: AttributedString {
        var result = AttributedString()
        for part in SnippetText.parts(snippet) {
            var piece = AttributedString(part.text)
            if part.isMatch {
                // Dark ink on the yellow mark in every theme, for contrast.
                piece.foregroundColor = Tokens.Ink.inkBlack
                piece.backgroundColor = Tokens.Ink.hlYellow
                piece.inlinePresentationIntent = .stronglyEmphasized
            }
            result.append(piece)
        }
        return result
    }
}
