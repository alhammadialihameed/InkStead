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
    case all, note, notebook, file, pdf, recording

    static let classicKinds: [Self] = [.all, .note, .notebook, .file]
    static let lumenKinds: [Self] = [.all, .notebook, .note, .pdf, .recording, .file]

    // The index has one file kind. A recording may also be embedded in a notebook.
    var clientOnly: Bool { self == .pdf || self == .recording }

    func matches(_ hit: InkSourceHit, recordings: Set<String>) -> Bool {
        switch self {
        case .pdf: return hit.kind == .file && hit.path.lowercased().hasSuffix(".pdf")
        case .recording:
            if hit.source == .transcript { return true }
            if hit.kind == .notebook, hit.source == .title { return recordings.contains(hit.path) }
            let ext = (hit.path as NSString).pathExtension.lowercased()
            return hit.kind == .file && ["aac", "m4a", "mp3", "wav", "flac", "ogg", "caf", "opus"].contains(ext)
        default: return true
        }
    }

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .all: "All"
        case .note: "Notes"
        case .notebook: "Notebooks"
        case .file: "Files"
        case .pdf: "PDFs"
        case .recording: "Recordings"
        }
    }

    var summaryTitle: String {
        switch self {
        case .all: SearchL10n.tr("All")
        case .note: SearchL10n.tr("Notes")
        case .notebook: SearchL10n.tr("Notebooks")
        case .file: SearchL10n.tr("Files")
        case .pdf: LumenSearchStrings.tr("PDFs")
        case .recording: LumenSearchStrings.tr("Recordings")
        }
    }

    /// The query sent to the core.
    func apply(to query: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard self != .all, !clientOnly, !trimmed.isEmpty else { return trimmed }
        return trimmed + " kind:" + rawValue
    }
}

/// Date filter for Search (flow 5): presets plus a custom date range.
enum SearchDateFilter: Equatable, Hashable {
    case any
    case openedLast7Days
    case createdLast7Days
    case createdLast30Days
    case custom(start: Date, end: Date)

    var isActive: Bool { self != .any }

    var title: String {
        switch self {
        case .any: return SearchL10n.tr("Date")
        case .openedLast7Days: return SearchL10n.tr("Opened in the last 7 days")
        case .createdLast7Days: return SearchL10n.tr("Created in the last 7 days")
        case .createdLast30Days: return SearchL10n.tr("Created in the last 30 days")
        case .custom(let start, let end):
            let formatter = DateFormatter()
            formatter.locale = AppSettings.shared.locale
            formatter.dateStyle = .short
            formatter.timeStyle = .none
            return "\(formatter.string(from: min(start, end))) – \(formatter.string(from: max(start, end)))"
        }
    }

    var token: String? {
        switch self {
        case .any: return nil
        case .openedLast7Days: return "opened-7d"
        case .createdLast7Days: return "created-7d"
        case .createdLast30Days: return "created-30d"
        case .custom(let start, let end):
            let low = Self.isoString(min(start, end))
            let high = Self.isoString(max(start, end))
            return "\(low)..\(high)"
        }
    }

    init?(token: String) {
        switch token {
        case "opened-7d": self = .openedLast7Days
        case "created-7d": self = .createdLast7Days
        case "created-30d": self = .createdLast30Days
        default:
            let parts = token.components(separatedBy: "..")
            guard parts.count == 2,
                  let start = Self.parseISO(parts[0]),
                  let end = Self.parseISO(parts[1]) else { return nil }
            self = .custom(start: start, end: end)
        }
    }

    func matches(entry: LibraryEntry, now: Date = .now, calendar: Calendar = .current) -> Bool {
        switch self {
        case .any:
            return true
        case .openedLast7Days:
            guard let cutoff = calendar.date(byAdding: .day, value: -7, to: now) else { return true }
            return entry.modified >= cutoff
        case .createdLast7Days:
            guard let cutoff = calendar.date(byAdding: .day, value: -7, to: now) else { return true }
            return entry.created >= cutoff
        case .createdLast30Days:
            guard let cutoff = calendar.date(byAdding: .day, value: -30, to: now) else { return true }
            return entry.created >= cutoff
        case .custom(let start, let end):
            let low = calendar.startOfDay(for: min(start, end))
            let highStart = calendar.startOfDay(for: max(start, end))
            guard let high = calendar.date(byAdding: .day, value: 1, to: highStart) else { return true }
            let modInRange = entry.modified >= low && entry.modified < high
            let createdInRange = entry.created >= low && entry.created < high
            return modInRange || createdInRange
        }
    }

    static func isoString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    static func parseISO(_ raw: String) -> Date? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}

/// Pure client-side filtering for Date, Color, and Titles only on search hits (flow 5).
struct SearchFilterSet: Equatable {
    var folder: String?
    var tag: String?
    var kind: SearchKindFilter = .all
    var date: SearchDateFilter = .any
    var color: FolderColor?
    var titlesOnly = false

    var hasAnyFilter: Bool {
        folder != nil || tag != nil || kind != .all || date.isActive || color != nil || titlesOnly
    }

    var hasClientOnlyFilter: Bool {
        kind.clientOnly || date.isActive || color != nil || titlesOnly
    }

    func filterHits(
        _ hits: [InkSourceHit],
        query: String,
        entriesByPath: [String: LibraryEntry],
        folderColors: [String: String],
        recordings: Set<String> = [],
        now: Date = .now
    ) -> [InkSourceHit] {
        var current = kind.clientOnly ? hits.filter { kind.matches($0, recordings: recordings) } : hits
        if titlesOnly {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let directTitle = current.filter { $0.source == .title }
            if !directTitle.isEmpty || trimmed.isEmpty {
                current = directTitle
            } else {
                var seen: Set<String> = []
                current = current.filter { hit in
                    guard seen.insert(hit.path).inserted else { return false }
                    return hit.title.range(of: trimmed, options: [.caseInsensitive, .diacriticInsensitive]) != nil
                }
            }
        }
        if date.isActive {
            current = current.filter { hit in
                guard let entry = entriesByPath[hit.path] else { return false }
                return date.matches(entry: entry, now: now)
            }
        }
        if let color {
            current = current.filter { hit in
                Self.resolvedColor(for: hit.path, entriesByPath: entriesByPath, folderColors: folderColors) == color.rawValue
            }
        }
        return current
    }

    /// Resolves an item's color directly or from its nearest colored ancestor folder.
    static func resolvedColor(
        for path: String,
        entriesByPath: [String: LibraryEntry],
        folderColors: [String: String]
    ) -> String? {
        if let own = entriesByPath[path]?.color, !own.isEmpty {
            return own
        }
        let parent = LibraryPath.parent(path)
        guard !parent.isEmpty else { return nil }
        for ancestor in LibraryPath.ancestors(parent).reversed() where !ancestor.isEmpty {
            if let folderColor = folderColors[ancestor], !folderColor.isEmpty {
                return folderColor
            }
        }
        return nil
    }
}

/// Pure helpers for building, summarizing and applying saved searches (smart folders, flow 5).
enum SavedSearchQuery {
    struct ParsedQuery: Equatable {
        var baseQuery: String
        var date: SearchDateFilter
        var color: FolderColor?
        var titlesOnly: Bool
    }

    static func extractExtendedFilters(from rawQuery: String) -> ParsedQuery {
        var date: SearchDateFilter = .any
        var color: FolderColor?
        var titlesOnly = false
        var remaining: [String] = []
        for token in rawQuery.split(whereSeparator: \.isWhitespace).map(String.init) {
            if token.lowercased() == "in:title" {
                titlesOnly = true
            } else if token.lowercased().hasPrefix("date:"),
                      let parsed = SearchDateFilter(token: String(token.dropFirst(5))) {
                date = parsed
            } else if token.lowercased().hasPrefix("color:"),
                      let parsed = FolderColor(rawValue: String(token.dropFirst(6)).lowercased()) {
                color = parsed
            } else {
                remaining.append(token)
            }
        }
        return ParsedQuery(
            baseQuery: remaining.joined(separator: " "),
            date: date,
            color: color,
            titlesOnly: titlesOnly
        )
    }

    static func encodeQuery(
        baseQuery: String,
        date: SearchDateFilter = .any,
        color: FolderColor? = nil,
        titlesOnly: Bool = false
    ) -> String {
        var parts: [String] = []
        let trimmed = baseQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        if let dateToken = date.token { parts.append("date:\(dateToken)") }
        if let color { parts.append("color:\(color.rawValue)") }
        if titlesOnly { parts.append("in:title") }
        return parts.joined(separator: " ")
    }

    static func coreQuery(
        query: String,
        kind: SearchKindFilter,
        folder: String? = nil,
        tag: String? = nil
    ) -> String {
        var parts: [String] = []
        let parsed = extractExtendedFilters(from: query)
        let trimmed = parsed.baseQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        if let folder = cleanOptional(folder) {
            let escaped = folder.contains(" ") ? "\"\(folder)\"" : folder
            parts.append("folder:\(escaped)")
        }
        if let tag = cleanOptional(tag.map(TagActions.clean)) {
            parts.append("tag:\(tag)")
        }
        if kind != .all, !kind.clientOnly {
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
        tag: String? = nil,
        date: SearchDateFilter = .any,
        color: FolderColor? = nil,
        titlesOnly: Bool = false
    ) -> SavedSearchEntry {
        SavedSearchEntry(
            id: id,
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            query: encodeQuery(baseQuery: query, date: date, color: color, titlesOnly: titlesOnly),
            folder: cleanOptional(folder),
            tag: cleanOptional(tag.map(TagActions.clean)),
            kind: kindValue(for: kind)
        )
    }

    static func summary(for search: SavedSearchEntry) -> String {
        var parts: [String] = []
        let parsed = extractExtendedFilters(from: search.query)
        let trimmed = parsed.baseQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { parts.append(trimmed) }
        if let folder = cleanOptional(search.folder) { parts.append(folder) }
        if let tag = cleanOptional(search.tag.map(TagActions.clean)) { parts.append("#" + tag) }
        if let rawKind = search.kind, let filter = SearchKindFilter(rawValue: rawKind), filter != .all {
            parts.append(filter.summaryTitle)
        }
        if parsed.date.isActive { parts.append(parsed.date.title) }
        if let color = parsed.color { parts.append(color.title) }
        if parsed.titlesOnly { parts.append(SearchL10n.tr("Titles only")) }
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
    @State private var libraryScope = SearchLibraryScope.thisLibrary
    @State private var kind = SearchKindFilter.all
    @State private var folderFilter: String?
    @State private var tagFilter: String?
    @State private var dateFilter = SearchDateFilter.any
    @State private var colorFilter: FolderColor?
    @State private var titlesOnly = false
    @State private var showsCustomDates = false
    @State private var availableFolders: [LibraryEntry] = []
    @State private var tab = SearchSourceTab.all
    @State private var outcome = CrossLibrarySearchOutcome.empty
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

    private var filterSet: SearchFilterSet {
        SearchFilterSet(
            folder: folderFilter,
            tag: tagFilter,
            kind: kind,
            date: dateFilter,
            color: colorFilter,
            titlesOnly: titlesOnly
        )
    }

    private var effectiveQuery: String {
        SavedSearchQuery.coreQuery(query: trimmed, kind: kind, folder: folderFilter, tag: tagFilter)
    }

    private var searchKey: String {
        "\(libraryScope.rawValue)|\(kind.rawValue)|" + SavedSearchQuery.encodeQuery(baseQuery: effectiveQuery, date: dateFilter, color: colorFilter, titlesOnly: titlesOnly)
    }

    private var hasActiveSearch: Bool { !trimmed.isEmpty || filterSet.hasAnyFilter }

    private var filteredHits: [InkSourceHit] {
        outcome.hits.map(\.hit)
    }

    private var shownScopedHits: [ScopedSearchHit] {
        outcome.hits.filter { tab.contains($0.hit.source) }
    }

    private var shownHits: [InkSourceHit] { shownScopedHits.map(\.hit) }

    /// The Lumen place instead of the classic one (`LumenFlags.search`); nil reads the flag. Tests set it.
    private let lumenOverride: Bool?

    init(lumenOverride: Bool? = nil) {
        self.lumenOverride = lumenOverride
    }

    /// Whether Search shows its Lumen place: only with the Search flag on.
    static func showsLumen(_ flags: LumenFlags) -> Bool { flags.search }

    private var showsLumen: Bool { lumenOverride ?? Self.showsLumen(LumenFlags.shared) }

    var body: some View {
        Group {
            if showsLumen {
                lumenPage
            } else {
                classicPage
            }
        }
        // Pages the background queue reads (HandwritingQueue.swift) fill in as they finish.
        .task(id: "\(searchKey)|\(store.revision)|\(store.indexState.ready)|\(queue.finished)") {
            await runSearch()
        }
        .task(id: store.revision) {
            await loadFolders()
        }
        .onChange(of: store.searchRequest, initial: true) { _, requested in
            guard let requested else { return }
            store.searchRequest = nil
            applySavedSearch(requested)
        }
        .sheet(isPresented: $showsCustomDates) {
            CustomDateRangeSheet(current: dateFilter) { chosen in
                dateFilter = chosen
                showsCustomDates = false
            }
            .inkThemed()
            .presentationSizing(.form)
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
                        tag: tagFilter,
                        date: dateFilter,
                        color: colorFilter,
                        titlesOnly: titlesOnly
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

    private var classicPage: some View {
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
                if hasActiveSearch, searchedQuery == searchKey {
                    Text(verbatim: SearchL10n.format("%lld results", shownScopedHits.count) + " " + SearchL10n.format("in %lld items", ScopedSearchGroup.group(shownScopedHits).count))
                        .font(.footnote)
                        .foregroundStyle(colors.onSurfaceMuted)
                }
                if hasActiveSearch {
                    InkButton(SearchL10n.tr("Save search"), variant: .secondary) {
                        beginSave()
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

            InkSegmentedControl(
                Text(search: "Search scope"),
                selection: $libraryScope,
                segments: SearchLibraryScope.allCases.map {
                    InkSegment($0, Text(verbatim: $0.title))
                }
            )
            .accessibilityIdentifier("search.scope")

            ScrollView(.horizontal, showsIndicators: false) {
                sourceTabs
            }
            ScrollView(.horizontal, showsIndicators: false) {
                filterBar
            }
            if filterSet.hasAnyFilter {
                activeFilterChips
            }
            IndexBanner()
            if pendingPages > 0, hasActiveSearch {
                pendingBanner
            }
            if queue.closedNotebooks > 0, hasActiveSearch {
                lockedNote
            }
            if outcome.skippedLockedLibraries > 0, hasActiveSearch {
                lockedLibrariesNote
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
                let count = source.count(in: filteredHits)
                FilterChip(
                    title: source.title, count: !hasActiveSearch ? nil : count,
                    isOn: tab == source, isDimmed: source != .all && count == 0 && hasActiveSearch
                ) {
                    tab = source
                }
                .accessibilityIdentifier("search.source.\(source.rawValue)")
            }
        }
        .padding(Tokens.Spacing.s1)
        .background(RoundedRectangle(cornerRadius: 13).fill(colors.surfaceSunken))
    }

    private var filterBar: some View {
        HStack(spacing: Tokens.Spacing.s2) {
            kindMenu
            folderMenu
            tagMenu
            dateMenu
            colorMenu
            titlesOnlyChip
        }
        .padding(.vertical, 2)
    }

    private var folderMenu: some View {
        InkMenuButton {
            folderMenuItems
        } label: {
            filterPillLabel(
                title: folderFilter.map { LibraryPath.lastComponent($0) } ?? SearchL10n.tr("Folder"),
                systemImage: "folder",
                isActive: folderFilter != nil
            )
        }
        .accessibilityIdentifier("search.filter.folderMenu")
    }

    private var tagMenu: some View {
        InkMenuButton {
            tagMenuItems
        } label: {
            filterPillLabel(
                title: tagFilter.map { "#" + TagActions.clean($0) } ?? SearchL10n.tr("Tag"),
                systemImage: "tag",
                isActive: tagFilter != nil
            )
        }
        .accessibilityIdentifier("search.filter.tagMenu")
    }

    private var dateMenu: some View {
        InkMenuButton {
            dateMenuItems
        } label: {
            filterPillLabel(
                title: dateFilter.title,
                systemImage: "calendar",
                isActive: dateFilter.isActive
            )
        }
        .accessibilityIdentifier("search.filter.dateMenu")
    }

    private var colorMenu: some View {
        InkMenuButton {
            colorMenuItems
        } label: {
            HStack(spacing: Tokens.Spacing.s1) {
                if let colorFilter {
                    Circle()
                        .fill(colorFilter.color)
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                    Text(verbatim: colorFilter.title)
                } else {
                    Image(systemName: "paintpalette")
                        .font(.caption)
                    Text(search: "Color")
                }
                Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(colorFilter == nil ? colors.onSurface : colors.onAccentContainer)
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s1)
            .frame(minHeight: 32)
            .background(Capsule().fill(colorFilter == nil ? colors.surfaceRaised : colors.accentContainer))
            .overlay(Capsule().strokeBorder(colorFilter == nil ? colors.outlineStrong : colors.accent, lineWidth: 1))
        }
        .accessibilityIdentifier("search.filter.colorMenu")
    }

    @ViewBuilder
    private var folderMenuItems: some View {
        InkMenuItemButton {
            folderFilter = nil
        } label: {
            Label(SearchL10n.tr("All folders"), systemImage: folderFilter == nil ? "checkmark" : "folder")
        }
        if !availableFolders.isEmpty { Divider() }
        ForEach(availableFolders) { folder in
            InkMenuItemButton {
                folderFilter = folder.path
            } label: {
                Label {
                    Text(verbatim: folder.path.split(separator: "/").joined(separator: " › "))
                } icon: {
                    Image(systemName: folderFilter == folder.path ? "checkmark" : "folder")
                }
            }
        }
    }

    @ViewBuilder
    private var tagMenuItems: some View {
        InkMenuItemButton {
            tagFilter = nil
        } label: {
            Label(SearchL10n.tr("All tags"), systemImage: tagFilter == nil ? "checkmark" : "tag")
        }
        if !store.tags.isEmpty { Divider() }
        ForEach(store.tags) { tag in
            InkMenuItemButton {
                tagFilter = tag.tag
            } label: {
                Label {
                    Text(verbatim: "#" + tag.tag)
                } icon: {
                    Image(systemName: tagFilter == tag.tag ? "checkmark" : "tag")
                }
            }
        }
    }

    @ViewBuilder
    private var dateMenuItems: some View {
        InkMenuItemButton { dateFilter = .any } label: {
            Label(SearchL10n.tr("Any date"), systemImage: dateFilter == .any ? "checkmark" : "calendar")
        }
        InkMenuItemButton { dateFilter = .openedLast7Days } label: {
            Label(SearchL10n.tr("Opened in the last 7 days"), systemImage: dateFilter == .openedLast7Days ? "checkmark" : "clock")
        }
        InkMenuItemButton { dateFilter = .createdLast7Days } label: {
            Label(SearchL10n.tr("Created in the last 7 days"), systemImage: dateFilter == .createdLast7Days ? "checkmark" : "calendar.badge.plus")
        }
        InkMenuItemButton { dateFilter = .createdLast30Days } label: {
            Label(SearchL10n.tr("Created in the last 30 days"), systemImage: dateFilter == .createdLast30Days ? "checkmark" : "calendar")
        }
        Divider()
        InkMenuItemButton { showsCustomDates = true } label: {
            Label(SearchL10n.tr("Choose dates…"), systemImage: "calendar.badge.clock")
        }
    }

    @ViewBuilder
    private var colorMenuItems: some View {
        InkMenuItemButton { colorFilter = nil } label: {
            Label(SearchL10n.tr("Any color"), systemImage: colorFilter == nil ? "checkmark" : "paintpalette")
        }
        Divider()
        ForEach(FolderColor.allCases) { color in
            InkMenuItemButton { colorFilter = color } label: {
                Label {
                    Text(verbatim: color.title)
                } icon: {
                    Image(systemName: colorFilter == color ? "checkmark.circle.fill" : "circle.fill")
                }
            }
        }
    }

    private var titlesOnlyChip: some View {
        InkTapArea {
            titlesOnly.toggle()
        } label: {
            HStack(spacing: Tokens.Spacing.s1) {
                Image(systemName: "textformat")
                    .font(.caption)
                Text(search: "Titles only")
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(titlesOnly ? colors.onAccentContainer : colors.onSurface)
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s1)
            .frame(minHeight: 32)
            .background(Capsule().fill(titlesOnly ? colors.accentContainer : colors.surfaceRaised))
            .overlay(Capsule().strokeBorder(titlesOnly ? colors.accent : colors.outlineStrong, lineWidth: 1))
        }
        .accessibilityAddTraits(titlesOnly ? .isSelected : [])
        .accessibilityIdentifier("search.filter.titlesOnly")
    }

    private func filterPillLabel(title: String, systemImage: String, isActive: Bool) -> some View {
        HStack(spacing: Tokens.Spacing.s1) {
            Image(systemName: systemImage)
                .font(.caption)
            Text(verbatim: title)
                .lineLimit(1)
            Image(systemName: "chevron.down").font(.caption2.weight(.semibold))
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(isActive ? colors.onAccentContainer : colors.onSurface)
        .padding(.horizontal, Tokens.Spacing.s3)
        .padding(.vertical, Tokens.Spacing.s1)
        .frame(minHeight: 32)
        .background(Capsule().fill(isActive ? colors.accentContainer : colors.surfaceRaised))
        .overlay(Capsule().strokeBorder(isActive ? colors.accent : colors.outlineStrong, lineWidth: 1))
    }

    private var kindMenu: some View {
        InkMenuButton {
            InkPicker(selection: $kind, kind: .inline) {
                ForEach(SearchKindFilter.classicKinds) { k in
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
            .overlay(Capsule().strokeBorder(kind == .all ? colors.outlineStrong : colors.accent, lineWidth: 1))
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
        HandwritingQueueRules.pending(core: outcome.pendingPages, pictures: queue.unreadPictures)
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

    private var lockedLibrariesNote: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.subheadline)
                .accessibilityHidden(true)
            Text(search: "Locked libraries are skipped while App Lock is active.")
                .font(.footnote)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(colors.onSurfaceMuted)
        .padding(.horizontal, Tokens.Spacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("search.lockedLibraries")
    }

    private var activeFilterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) {
                if kind != .all {
                    removableFilterChip(title: kind.summaryTitle, systemImage: "doc", id: "search.filter.kind") {
                        kind = .all
                    }
                }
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
                if dateFilter.isActive {
                    removableFilterChip(title: dateFilter.title, systemImage: "calendar", id: "search.filter.date") {
                        dateFilter = .any
                    }
                }
                if let color = colorFilter {
                    removableFilterChip(title: color.title, systemImage: "paintpalette", id: "search.filter.color") {
                        colorFilter = nil
                    }
                }
                if titlesOnly {
                    removableFilterChip(title: SearchL10n.tr("Titles only"), systemImage: "textformat", id: "search.filter.titles") {
                        titlesOnly = false
                    }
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
            .overlay(Capsule().strokeBorder(colors.accent, lineWidth: 1))
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityIdentifier(id)
    }

    @ViewBuilder
    private var content: some View {
        if !hasActiveSearch {
            recentList
        } else if shownScopedHits.isEmpty, !isSearching, searchedQuery == searchKey {
            let term = trimmed.isEmpty && kind.clientOnly ? kind.summaryTitle : (trimmed.isEmpty ? effectiveQuery : trimmed)
            InkEmptyState(
                systemImage: "magnifyingglass",
                title: Text(verbatim: libraryScope == .allLibraries
                    ? SearchL10n.format("Nothing found in any library for ‘%@’.", term.isEmpty ? searchKey : term)
                    : SearchL10n.format("Nothing found for ‘%@’.", term.isEmpty ? searchKey : term)),
                message: Text(search: "Check the spelling, try another source tab, or remove a filter."),
                secondary: libraryScope == .thisLibrary
                    ? InkEmptyState.Action(
                        label: Text(search: "Search all libraries"),
                        identifier: "search.tryAllLibraries"
                    ) {
                        libraryScope = .allLibraries
                    }
                    : nil
            )
        } else {
            resultList
        }
    }

    private var resultList: some View {
        // The items as cards in two columns, each filled in turn like the prototype's.
        let groups = ScopedSearchGroup.group(shownScopedHits)
        let showLibrary = libraryScope == .allLibraries
        return GeometryReader { proxy in
            let columns = proxy.size.width >= 700 && !dynamicTypeSize.isAccessibilitySize ? 2 : 1
            ScrollView {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(0..<columns, id: \.self) { column in
                        LazyVStack(spacing: 14) {
                            ForEach(Array(groups.enumerated()).filter { $0.offset % columns == column }, id: \.element.id) { _, group in
                                SearchGroupView(group: group, showLibraryName: showLibrary || !group.isCurrentLibrary, onOpen: open)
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
        let parsed = SavedSearchQuery.extractExtendedFilters(from: saved.query)
        query = parsed.baseQuery
        kind = SavedSearchQuery.kindFilter(for: saved.kind)
        folderFilter = saved.folder
        tagFilter = saved.tag
        dateFilter = parsed.date
        colorFilter = parsed.color
        titlesOnly = parsed.titlesOnly
        tab = .all
        fieldFocused = false
    }

    /// Save search: asks for the smart folder's name, the words or what the filters make.
    private func beginSave() {
        saveSearchName = trimmed.isEmpty
            ? SavedSearchQuery.summary(for: SavedSearchQuery.entry(
                name: "", query: trimmed, kind: kind, folder: folderFilter, tag: tagFilter,
                date: dateFilter, color: colorFilter, titlesOnly: titlesOnly
            ))
            : trimmed
        savingSearch = true
    }

    private func remember() {
        recent = RecentSearches.add(trimmed, to: recent)
        RecentSearches.save(recent)
    }

    /// Opens the item at the hit: switches library first when the hit lives in
    /// another library (respecting App Lock), then opens the page, recording, PDF page or note line.
    private func open(_ scoped: ScopedSearchHit) {
        guard AppLockController.shared.allowsSensitiveUI else { return }
        remember()
        if !scoped.isCurrentLibrary {
            store.switchLibrary(toShared: scoped.sharedFolder)
        }
        let hit = scoped.hit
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

    private func loadFolders() async {
        guard let backend = store.backend else {
            availableFolders = []
            return
        }
        let box = UncheckedSendable(backend)
        let folders = await Task.detached(priority: .utility) { () -> [LibraryEntry] in
            Self.collectFolders(in: "", backend: box.value)
        }.value
        guard !Task.isCancelled else { return }
        availableFolders = folders
    }

    private nonisolated static func collectFolders(in folder: String, backend: LibraryBackend) -> [LibraryEntry] {
        let entries = (try? backend.listFolder(folder, sort: SortSpec())) ?? []
        var result: [LibraryEntry] = []
        for entry in entries where entry.kind == .folder {
            result.append(entry)
            result.append(contentsOf: collectFolders(in: entry.path, backend: backend))
        }
        return result
    }

    private func runSearch() async {
        let coreQuery = effectiveQuery
        let rawQuery = trimmed
        let key = searchKey
        let scope = libraryScope
        let activeFilters = filterSet
        guard hasActiveSearch, let backend = store.backend else {
            outcome = .empty
            searchedQuery = ""
            return
        }
        // Wait for typing to pause.
        try? await Task.sleep(for: .milliseconds(80))
        guard !Task.isCancelled else { return }
        isSearching = true
        let targets = CrossLibrarySearcher.registeredTargets(store: store)
        let box = UncheckedSendable(backend)
        let found = await Task.detached(priority: .userInitiated) { () -> CrossLibrarySearchOutcome in
            CrossLibrarySearcher.search(
                targets: targets,
                scope: scope,
                coreQuery: coreQuery,
                rawQuery: rawQuery,
                filterSet: activeFilters
            ) { target in
                if target.isCurrent { return box.value }
                return try CoreBridge.openLibrary(path: target.path, cloudFolder: target.cloudFolder)
            }
        }.value
        guard !Task.isCancelled else { return }
        outcome = found
        searchedQuery = key
        isSearching = false
    }
}

// MARK: Lumen (LumenFlags.search)

extension SearchScreen {
    /// The Lumen place: the same search, filters and actions as the classic page, drawn by `LumenSearchPage`.
    private var lumenPage: some View {
        LumenSearchPage(query: $query, kind: $kind, source: $tab, scope: $libraryScope, focus: $fieldFocused,
                        state: lumenState, actions: lumenActions) {
            lumenFilters
        }
        .modifier(LumenSearchTitle())
    }

    private var lumenState: LumenSearchState {
        let term = trimmed.isEmpty && kind.clientOnly ? kind.summaryTitle : (trimmed.isEmpty ? effectiveQuery : trimmed)
        return LumenSearchState(
            hasActiveSearch: hasActiveSearch,
            isSettled: !isSearching && searchedQuery == searchKey,
            resultKey: searchedQuery + "|" + tab.rawValue,
            shownHits: shownScopedHits,
            allHits: filteredHits,
            query: trimmed,
            term: term.isEmpty ? searchKey : term,
            hasFilters: filterSet.hasAnyFilter,
            scope: libraryScope,
            pendingText: pendingPages > 0
                ? SearchL10n.format("%lld pages are still being recognized. Results fill in as they finish.", pendingPages)
                    + (pausedReason.map { " " + $0 } ?? "")
                : nil,
            showsLockedNotebooks: queue.closedNotebooks > 0,
            showsLockedLibraries: outcome.skippedLockedLibraries > 0,
            recent: recent,
            saved: store.savedSearches
        )
    }

    private var lumenActions: LumenSearchActions {
        LumenSearchActions(
            submit: remember,
            open: open,
            save: beginSave,
            clearFilters: {
                kind = .all
                folderFilter = nil
                tagFilter = nil
                dateFilter = .any
                colorFilter = nil
                titlesOnly = false
            },
            applySaved: applySavedSearch,
            renameSaved: { saved in
                renameSavedSearchName = saved.name
                renamingSavedSearch = saved
            },
            deleteSaved: { saved in store.deleteSavedSearch(id: saved.id) },
            removeRecent: { item in
                recent.removeAll { $0 == item }
                RecentSearches.save(recent)
            },
            clearRecent: {
                recent = []
                RecentSearches.save(recent)
            }
        )
    }

    /// The filter chips (filter-menu-chip): which libraries, folder, tag, date and color with the classic menus, and
    /// Titles only.
    @ViewBuilder
    private var lumenFilters: some View {
        let clear = Text(verbatim: LumenSearchStrings.tr("Clear filter"))
        LumenSearchFilter(Text(verbatim: libraryScope.title), value: nil, clearLabel: clear, onClear: {}) {
            ForEach(SearchLibraryScope.allCases) { item in
                InkMenuItemButton { libraryScope = item } label: {
                    Label(item.title, systemImage: libraryScope == item ? "checkmark" : "books.vertical")
                }
            }
        }
        .accessibilityIdentifier("search.scope")
        LumenSearchFilter(Text(search: "Folder"), value: folderFilter.map { Text(verbatim: LibraryPath.lastComponent($0)) },
                          clearLabel: clear, onClear: { folderFilter = nil }) { folderMenuItems }
            .accessibilityIdentifier("search.filter.folderMenu")
        LumenSearchFilter(Text(search: "Tag"), value: tagFilter.map { Text(verbatim: "#" + TagActions.clean($0)) },
                          clearLabel: clear, onClear: { tagFilter = nil }) { tagMenuItems }
            .accessibilityIdentifier("search.filter.tagMenu")
        LumenSearchFilter(Text(search: "Date"), value: dateFilter.isActive ? Text(verbatim: dateFilter.title) : nil,
                          clearLabel: clear, onClear: { dateFilter = .any }) { dateMenuItems }
            .accessibilityIdentifier("search.filter.dateMenu")
        LumenSearchFilter(Text(search: "Color"), value: colorFilter.map { Text(verbatim: $0.title) },
                          clearLabel: clear, onClear: { colorFilter = nil }) { colorMenuItems }
            .accessibilityIdentifier("search.filter.colorMenu")
        LumenSearchChip(title: Text(search: "Titles only"), selected: titlesOnly) { titlesOnly.toggle() }
            .accessibilityIdentifier("search.filter.titlesOnly")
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

/// One result: the item's title, library badge (in All libraries), and folder,
/// then up to three hits with their place.
private struct SearchGroupView: View {
    let group: ScopedSearchGroup
    let showLibraryName: Bool
    let onOpen: (ScopedSearchHit) -> Void

    @Environment(\.inkColors) private var colors

    private var snippets: [ScopedSearchHit] {
        group.hits.filter { !SnippetText.plain($0.hit.snippet).trimmingCharacters(in: .whitespaces).isEmpty }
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
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: group.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(colors.onSurface)
                            .lineLimit(wrappingAtLargeSizes: 1)
                        HStack(spacing: Tokens.Spacing.s2) {
                            if showLibraryName {
                                HStack(spacing: 4) {
                                    Image(systemName: group.sharedFolder == nil ? "books.vertical" : "person.2")
                                        .font(.caption2)
                                        .accessibilityHidden(true)
                                    Text(verbatim: group.libraryName)
                                        .font(.caption.weight(.medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(colors.accent)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(colors.accentContainer))
                                .accessibilityIdentifier("search.result.library")
                            }
                            let folder = LibraryPath.parent(group.path)
                            if !folder.isEmpty {
                                Text(verbatim: folder.split(separator: "/").joined(separator: " › "))
                                    .font(.caption)
                                    .foregroundStyle(colors.onSurfaceMuted)
                                    .lineLimit(wrappingAtLargeSizes: 1)
                            }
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
                ForEach(snippets.prefix(3)) { scoped in
                    InkTapArea {
                        onOpen(scoped)
                    } label: {
                        SourceHitRow(hit: scoped.hit, isCurrentLibrary: scoped.isCurrentLibrary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, Tokens.Spacing.s2)
                            .background(RoundedRectangle(cornerRadius: Tokens.Radius.m).fill(colors.surface))
                            .contentShape(Rectangle())
                    }
                    .accessibilityIdentifier("search.hit.\(scoped.hit.source.rawValue)")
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
    var isCurrentLibrary = true

    @Environment(\.inkColors) private var colors
    @Environment(LibraryStore.self) private var store

    private var showsInk: Bool { isCurrentLibrary && hit.source == .handwriting && hit.kind == .notebook && store.backend != nil }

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

/// Custom date range picker for Search (flow 5), using design-system inputs.
private struct CustomDateRangeSheet: View {
    let current: SearchDateFilter
    let onApply: (SearchDateFilter) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.inkColors) private var colors
    @State private var fromText = ""
    @State private var toText = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    InkTextField(Text(search: "From (YYYY-MM-DD)"), text: $fromText, leftToRight: true)
                        .accessibilityIdentifier("search.date.from")
                    InkTextField(Text(search: "To (YYYY-MM-DD)"), text: $toText, leftToRight: true)
                        .accessibilityIdentifier("search.date.to")
                } header: {
                    Text(search: "Date range")
                } footer: {
                    if let error {
                        Text(verbatim: error)
                            .foregroundStyle(colors.danger)
                    } else {
                        Text(search: "Enter dates as YYYY-MM-DD.")
                            .foregroundStyle(colors.onSurfaceMuted)
                    }
                }
                Section {
                    InkButton(SearchL10n.tr("Last 14 days"), variant: .secondary) {
                        applyPreset(days: 14)
                    }
                    .frame(maxWidth: .infinity)
                    InkButton(SearchL10n.tr("Last 90 days"), variant: .secondary) {
                        applyPreset(days: 90)
                    }
                    .frame(maxWidth: .infinity)
                } header: {
                    Text(search: "Quick ranges")
                }
            }
            .navigationTitle(Text(search: "Choose dates"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    InkBarButton("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    InkBarButton(SearchL10n.tr("Apply")) { submit() }
                        .accessibilityIdentifier("search.date.apply")
                }
            }
            .onAppear {
                let now = Date()
                if case .custom(let start, let end) = current {
                    fromText = SearchDateFilter.isoString(start)
                    toText = SearchDateFilter.isoString(end)
                } else {
                    let start = Calendar.current.date(byAdding: .day, value: -30, to: now) ?? now
                    fromText = SearchDateFilter.isoString(start)
                    toText = SearchDateFilter.isoString(now)
                }
            }
        }
    }

    private func applyPreset(days: Int) {
        let now = Date()
        let start = Calendar.current.date(byAdding: .day, value: -days, to: now) ?? now
        onApply(.custom(start: start, end: now))
    }

    private func submit() {
        guard let start = SearchDateFilter.parseISO(fromText),
              let end = SearchDateFilter.parseISO(toText) else {
            error = SearchL10n.tr("Use the format YYYY-MM-DD for both dates.")
            return
        }
        onApply(.custom(start: start, end: end))
    }
}
