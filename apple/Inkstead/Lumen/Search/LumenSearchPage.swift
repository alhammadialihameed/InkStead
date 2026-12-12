// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// What the Lumen Search place shows, worked out by `SearchScreen` from the same search as the classic place.
struct LumenSearchState {
    /// Words typed or a filter set.
    var hasActiveSearch: Bool
    /// The results answer what is asked now (no search still running for it).
    var isSettled: Bool
    /// The search the results answer; a new one brings the rows in again.
    var resultKey: String
    /// The hits of the open source tab.
    var shownHits: [ScopedSearchHit]
    /// Every hit, for the source tabs' counts.
    var allHits: [InkSourceHit]
    var query: String
    /// What the no-results title names: the words, or the query the filters make.
    var term: String
    var hasFilters: Bool
    var scope: SearchLibraryScope
    /// "3 pages are still being recognized…", while there are some.
    var pendingText: String?
    var showsLockedNotebooks: Bool
    var showsLockedLibraries: Bool
    var recent: [String]
    var saved: [SavedSearchEntry]
}

/// What the Lumen Search place's buttons do, the same actions as the classic place.
struct LumenSearchActions {
    var submit: () -> Void
    var open: (ScopedSearchHit) -> Void
    var save: () -> Void
    var clearFilters: () -> Void
    var applySaved: (SavedSearchEntry) -> Void
    var renameSaved: (SavedSearchEntry) -> Void
    var deleteSaved: (SavedSearchEntry) -> Void
    var removeRecent: (String) -> Void
    var clearRecent: () -> Void
}

/// The Lumen Search place (`LumenFlags.search`; design proto/lumen/gen/places/search.js): one page on the grouped
/// canvas with the field, the filter chips, the kind chips, and once something is asked the source tabs, the count and
/// the results card; before that the recent and saved searches. iPad shows the place's title in the page; iPhone has
/// it in the navigation bar (the Lumen shell's Search tab).
struct LumenSearchPage<Filters: View>: View {
    @Binding var query: String
    @Binding var kind: SearchKindFilter
    @Binding var source: SearchSourceTab
    @Binding var scope: SearchLibraryScope
    let focus: FocusState<Bool>.Binding
    let state: LumenSearchState
    let actions: LumenSearchActions
    /// The filter chips: library, folder, tag, date, color and titles only.
    @ViewBuilder let filters: () -> Filters

    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Namespace private var kindPill
    @Namespace private var sourceLine
    /// The result set that arrived last, and when: rows of a new set arrive one after another; rows scrolled to
    /// later show at once.
    @State private var arrival: (key: String, at: Date) = ("", .distantPast)

    private var regular: Bool { sizeClass == .regular }

    /// Whether rows coming in now arrive one after another: a set not seen before, or one that just arrived.
    private var animatesRows: Bool {
        state.resultKey != arrival.key || Date.now.timeIntervalSince(arrival.at) < LumenSearchMotion.window
    }
    private var groups: [ScopedSearchGroup] { ScopedSearchGroup.group(state.shownHits) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if regular { header.padding(.bottom, 18) }
                InkSearchField(
                    Text(search: "Search, also handwriting"),
                    text: $query,
                    cancelLabel: Text("Cancel"),
                    focus: focus,
                    fieldIdentifier: "search.field",
                    onSubmit: actions.submit
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

                chipRow { filters() }
                    .padding(.top, Tokens.Spacing.s3)
                if state.hasActiveSearch {
                    sourceTabs.padding(.top, 14)
                }
                chipRow { kindChips }
                    .padding(.top, Tokens.Spacing.s2)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(Text(verbatim: LumenSearchStrings.tr("Show only")))

                banners
                content
            }
            .padding(.horizontal, regular ? 28 : Tokens.Spacing.s4)
            .padding(.top, regular ? Tokens.Spacing.s4 : Tokens.Spacing.s2)
            .padding(.bottom, Tokens.Spacing.s8)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.immediately)
        .lumenCanvas(.grouped)
        .onChange(of: state.resultKey, initial: true) { _, key in arrival = (key, .now) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search.lumen")
    }

    /// iPad: the place's title, large, in the page (`t-large`).
    private var header: some View {
        Text(verbatim: L10n.tr("Search"))
            .font(.largeTitle.weight(.bold))
            .foregroundStyle(colors.onSurface)
            .accessibilityAddTraits(.isHeader)
    }

    /// A row of chips that scrolls sideways; on iPhone to the screen's edges.
    private func chipRow<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Tokens.Spacing.s2) { content() }
                .padding(.vertical, 2)
                .padding(.horizontal, regular ? 0 : Tokens.Spacing.s4)
        }
        .padding(.horizontal, regular ? 0 : -Tokens.Spacing.s4)
    }

    // MARK: Kind chips

    /// All, then the kinds the library has (notes, notebooks, files), one of them on, the pill sliding between them.
    private var kindChips: some View {
        ForEach(SearchKindFilter.lumenKinds) { item in
            InkTapArea {
                withAnimation(InkMotion.lumen(LumenMotion.selection)) { kind = item }
            } label: {
                Text(verbatim: item.summaryTitle)
                    .font(.subheadline)
                    .padding(.horizontal, 14)
                    .frame(minHeight: Tokens.Size.hitTarget)
                    .contentShape(Capsule())
                    .lumenSelectionPill(kind == item, in: Capsule(), namespace: kindPill)
                    .background {
                        if kind != item { Capsule().fill(colors.surfaceRaised) }
                    }
            }
            .accessibilityAddTraits(kind == item ? .isSelected : [])
            .accessibilityIdentifier("search.kind.\(item.rawValue)")
        }
    }

    // MARK: Source tabs

    /// Where the words were found (`pl-stabs`): All, Handwriting, Audio, PDF, Typed and Scans with their counts; the
    /// open one in the label color with a line under it, sliding to the next.
    private var sourceTabs: some View {
        VStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Spacing.s1) {
                    ForEach(SearchSourceTab.allCases) { tab in
                        sourceTab(tab)
                    }
                }
            }
            Rectangle().fill(colors.outline).frame(height: 0.5).accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: LumenSearchStrings.tr("Found in")))
    }

    private func sourceTab(_ tab: SearchSourceTab) -> some View {
        let count = tab.count(in: state.allHits)
        let isOn = source == tab
        return InkTapArea {
            withAnimation(InkMotion.lumen(LumenMotion.selection)) { source = tab }
        } label: {
            HStack(spacing: 5) {
                Text(verbatim: tab.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isOn ? colors.onSurface : colors.onSurfaceMuted)
                if count > 0 {
                    Text(verbatim: L10n.number(count))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(colors.onSurfaceMuted)
                        .monospacedDigit()
                }
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .frame(minHeight: Tokens.Size.hitTarget)
            .overlay(alignment: .bottom) {
                if isOn {
                    Capsule()
                        .fill(colors.onSurface)
                        .frame(height: 2)
                        .matchedGeometryEffect(id: "line", in: sourceLine)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("search.source.\(tab.rawValue)")
    }

    // MARK: Banners

    @ViewBuilder
    private var banners: some View {
        IndexBanner()
            .padding(.top, Tokens.Spacing.s3)
        if state.hasActiveSearch {
            if let pending = state.pendingText {
                LumenSearchBanner(kind: .warning, systemImage: "hourglass", text: pending)
                    .padding(.top, Tokens.Spacing.s2)
                    .accessibilityIdentifier("search.pending")
            }
            if state.showsLockedNotebooks {
                LumenSearchBanner(kind: .info, systemImage: "lock",
                                  text: SearchL10n.tr("Handwriting in locked notebooks can’t be found while they are locked."))
                    .padding(.top, Tokens.Spacing.s2)
                    .accessibilityIdentifier("search.locked")
            }
            if state.showsLockedLibraries {
                LumenSearchBanner(kind: .info, systemImage: "lock.shield",
                                  text: SearchL10n.tr("Locked libraries are skipped while App Lock is active."))
                    .padding(.top, Tokens.Spacing.s2)
                    .accessibilityIdentifier("search.lockedLibraries")
            }
        }
    }

    // MARK: Content

    @ViewBuilder
    private var content: some View {
        if !state.hasActiveSearch {
            LumenSearchStart(state: state, query: $query, actions: actions)
                .padding(.top, Tokens.Spacing.s5)
        } else if state.shownHits.isEmpty, state.isSettled {
            noResults
        } else if state.shownHits.isEmpty {
            // The first search is still running: nothing yet, rather than "0 results".
            EmptyView()
        } else {
            countRow.padding(.top, Tokens.Spacing.s4).padding(.bottom, 10)
            LumenSearchResults(groups: groups, query: state.query, showsAllLibraries: state.scope == .allLibraries,
                               resultKey: state.resultKey, animates: animatesRows, onOpen: actions.open)
        }
    }

    /// "12 results in 4 items", the number rolling to the new count, and Save search.
    private var countRow: some View {
        let count = state.shownHits.count
        return HStack(alignment: .center, spacing: Tokens.Spacing.s3) {
            Text(verbatim: SearchL10n.format("%lld results", count) + " "
                 + SearchL10n.format("in %lld items", groups.count))
                .font(.footnote.weight(.medium))
                .foregroundStyle(colors.onSurfaceMuted)
                .inkRollingCount(count, lumen: true)
                .accessibilityIdentifier("search.count")
            Spacer(minLength: Tokens.Spacing.s2)
            InkButton(variant: .secondary, action: actions.save) {
                Label(SearchL10n.tr("Save search"), systemImage: "folder.badge.gearshape")
            }
            .controlSize(.small)
            .accessibilityIdentifier("search.save")
        }
        .padding(.horizontal, 2)
    }

    /// Nothing found: what to try, Search all libraries (in This library) and Clear filters (with a filter on).
    private var noResults: some View {
        let term = state.term
        return LumenSearchEmptyState(
            title: state.scope == .allLibraries
                ? SearchL10n.format("Nothing found in any library for ‘%@’.", term)
                : SearchL10n.format("Nothing found for ‘%@’.", term),
            message: SearchL10n.tr("Check the spelling, try another source tab, or remove a filter.")
        ) {
            if state.scope == .thisLibrary {
                InkButton(variant: .secondary) {
                    scope = .allLibraries
                } label: {
                    Label(SearchL10n.tr("Search all libraries"), systemImage: "books.vertical")
                }
                .accessibilityIdentifier("search.tryAllLibraries")
            }
            if state.hasFilters || source != .all {
                InkButton(variant: .secondary) {
                    source = .all
                    actions.clearFilters()
                } label: {
                    Text(verbatim: L10n.tr("Clear filters"))
                }
                .accessibilityIdentifier("search.clearFilters")
            }
        }
        .padding(.top, Tokens.Spacing.s5)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search.empty")
    }
}

/// The place's title: iPad shows it large in the page (the bar keeps none), iPhone in the navigation bar, large, as
/// the Lumen shell's other tabs.
struct LumenSearchTitle: ViewModifier {
    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        if sizeClass == .regular {
            content
                .navigationTitle(Text("Search"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(removing: .title)
        } else {
            content
                .navigationTitle(Text("Search"))
                .navigationBarTitleDisplayMode(.large)
        }
    }
}

/// Before anything is asked: what Search finds, the recent searches as chips and the saved searches as a card of rows;
/// with neither, the empty state.
private struct LumenSearchStart: View {
    let state: LumenSearchState
    @Binding var query: String
    let actions: LumenSearchActions

    @Environment(\.inkColors) private var colors

    private let intro = SearchL10n.tr("Search finds typed text, handwriting, PDF text, scans and spoken words. Use \"quotes\" for a phrase, -word to leave a word out, or in:handwriting, in:audio, in:pdf for one source.")

    var body: some View {
        if state.recent.isEmpty, state.saved.isEmpty {
            LumenSearchEmptyState(title: L10n.tr("Search your library"), message: intro) { EmptyView() }
                .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search.start")
        } else {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: intro)
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
                if !state.recent.isEmpty { recent.padding(.top, 18) }
                if !state.saved.isEmpty { saved.padding(.top, Tokens.Spacing.s6) }
            }
            .accessibilityElement(children: .contain)
        .accessibilityIdentifier("search.start")
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(verbatim: title)
            .font(.title3.weight(.bold))
            .foregroundStyle(colors.onSurface)
            .accessibilityAddTraits(.isHeader)
    }

    private var recent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                sectionHeader(L10n.tr("Recent searches"))
                Spacer()
                InkButton(variant: .quiet, action: actions.clearRecent) {
                    Text(search: "Clear")
                }
                .accessibilityIdentifier("search.recent.clear")
            }
            LumenSearchFlow {
                ForEach(state.recent, id: \.self) { item in
                    InkTapArea {
                        query = item
                    } label: {
                        Label {
                            Text(verbatim: item).lineLimit(1)
                        } icon: {
                            Image(systemName: "clock.arrow.circlepath")
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(colors.onSurface)
                        .padding(.horizontal, 14)
                        .frame(minHeight: Tokens.Size.hitTarget)
                        .background(Capsule().fill(colors.surfaceRaised))
                        .contentShape(Capsule())
                    }
                    .contextMenu {
                        InkMenuItemButton(role: .destructive) {
                            actions.removeRecent(item)
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                    .accessibilityIdentifier("search.recent")
                }
            }
        }
    }

    private var saved: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(SearchL10n.tr("Saved searches"))
            VStack(spacing: 0) {
                ForEach(Array(state.saved.enumerated()), id: \.element.id) { index, entry in
                    if index > 0 {
                        Rectangle().fill(colors.outline).frame(height: 0.5)
                            .padding(.leading, LumenSearchResultRow.textInset)
                            .accessibilityHidden(true)
                    }
                    savedRow(entry)
                }
            }
            .padding(.vertical, Tokens.Spacing.s1)
            .lumenCard(radius: Tokens.Radius.card, padding: 0)
        }
    }

    private func savedRow(_ entry: SavedSearchEntry) -> some View {
        InkTapArea {
            actions.applySaved(entry)
        } label: {
            HStack(spacing: Tokens.Spacing.s3) {
                Image(systemName: "folder.badge.gearshape")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(colors.accent)
                    .frame(width: LumenSearchResultRow.iconSize, height: LumenSearchResultRow.iconSize)
                    .background(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(colors.tintSoft))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: entry.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(colors.onSurface)
                    let detail = SavedSearchQuery.summary(for: entry)
                    if !detail.isEmpty {
                        Text(verbatim: detail)
                            .font(.footnote)
                            .foregroundStyle(colors.onSurfaceMuted)
                            .lineLimit(wrappingAtLargeSizes: 1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(colors.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Tokens.Spacing.s4)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .contextMenu {
            InkMenuItemButton {
                actions.renameSaved(entry)
            } label: {
                Label("Rename…", systemImage: "pencil")
            }
            Divider()
            InkMenuItemButton(role: .destructive) {
                actions.deleteSaved(entry)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
        .accessibilityIdentifier("search.saved")
    }
}
