// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Recent and Pinned in the Lumen design (board places/library), behind LumenFlags.library. They list what
// RecentScreen and PinnedScreen list, read the same way, and open items the same way; only the look is new: the kind
// chips, Recent in groups by day, Pinned as Lumen tiles, and on an iPad the place's large heading.

/// When a recent item was last opened or edited here, as a group of the Recent list.
enum LumenRecentGroup: Int, CaseIterable, Identifiable, Sendable {
    case today, yesterday, thisWeek, earlier

    var id: Int { rawValue }

    static func of(_ date: Date, now: Date = Date(), calendar: Calendar = .current) -> LumenRecentGroup {
        if calendar.isDate(date, inSameDayAs: now) { return .today }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return .yesterday
        }
        if let weekAgo = calendar.date(byAdding: .day, value: -7, to: calendar.startOfDay(for: now)), date >= weekAgo {
            return .thisWeek
        }
        return .earlier
    }

    var title: String {
        switch self {
        case .today: LumenLibraryStrings.tr("Today")
        case .yesterday: LumenLibraryStrings.tr("Yesterday")
        case .thisWeek: LumenLibraryStrings.tr("Earlier this week")
        case .earlier: LumenLibraryStrings.tr("Earlier")
        }
    }

    /// `entries` in their groups, each in the order it came in (newest first), without empty groups.
    static func grouped(_ entries: [LibraryEntry], now: Date = Date(),
                        date: (LibraryEntry) -> Date = { RecentActivity.date(for: $0) }) -> [(LumenRecentGroup, [LibraryEntry])] {
        let byGroup = Dictionary(grouping: entries) { of(date($0), now: now) }
        return allCases.compactMap { group in byGroup[group].map { (group, $0) } }
    }
}

/// Recently opened or edited items, newest first, in groups by day (ORG-13, item C2).
struct LumenRecentScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var loadedAccess: LumenAccess?
    @State private var recents: [LibraryEntry] = []
    private var items: [LibraryEntry] { loadedAccess == LumenAccess(store) ? recents : [] }
    @State private var isLoaded = false
    @State private var activityRevision = 0
    @State private var kind: LumenKind = .all

    var body: some View {
        Group {
            if isLoaded, items.isEmpty {
                InkEmptyState(systemImage: "clock", title: "Notes you open show up here.")
            } else {
                List {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s4) {
                        if sizeClass != .compact {
                            LumenPlaceHeading(title: Text("Recent"),
                                              line: Text(verbatim: LumenLibraryStrings.tr("The last 50 things you opened.")))
                        }
                        LumenKindChips(entries: items, kind: $kind)
                    }
                    .listRowBackground(colors.surface)
                    .listRowSeparator(.hidden)
                    let shown = items.filter(kind.matches)
                    if shown.isEmpty, isLoaded {
                        LumenNothingOfKind { kind = .all }
                            .listRowBackground(colors.surface)
                            .listRowSeparator(.hidden)
                    }
                    ForEach(LumenRecentGroup.grouped(shown), id: \.0) { group, entries in
                        Section {
                            ForEach(entries) { entry in
                                InkTapArea(inList: true) { store.open(entry, from: L10n.tr("Recent")) } label: {
                                    LumenEntryRow(entry: entry, showsPosition: true)
                                }
                                .listRowBackground(colors.surfaceRaised)
                                .accessibilityIdentifier("recent.item")
                            }
                        } header: {
                            Text(verbatim: group.title)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(colors.onSurfaceMuted)
                                .accessibilityAddTraits(.isHeader)
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .navigationTitle(Text("Recent"))
        .navigationBarTitleDisplayMode(sizeClass != .compact ? .inline : .automatic)
        .toolbar {
            if !items.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    InkBarButton("Clear Recent") {
                        RecentActivity.clear()
                        recents = []
                    }
                    .accessibilityIdentifier("recent.clear")
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: RecentActivity.changedNotification).receive(on: RunLoop.main)) { _ in
            activityRevision += 1
        }
        .task(id: LumenReadKey(store, activity: activityRevision)) {
            let access = LumenAccess(store)
            guard !access.locked, let backend = store.backend else {
                recents = []
                return
            }
            do {
                let recents = try await Task.detached(priority: .userInitiated) { try backend.recent(limit: 50) }.value
                guard !Task.isCancelled, access == LumenAccess(store) else { return }
                loadedAccess = access
                self.recents = RecentActivity.visible(recents).filter(LumenLibraryPrivacy(store.encryption).allows)
                isLoaded = true
            } catch {
                guard !Task.isCancelled, access == LumenAccess(store) else { return }
                recents = []
                store.show(error.userMessage)
            }
        }
    }
}

/// Every pinned item, in the order they were pinned, as Lumen tiles.
struct LumenPinnedScreen: View {
    @Environment(LibraryStore.self) private var store
    @Environment(LibraryNavigator.self) private var navigator
    @Environment(\.inkColors) private var colors
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var pins: [LibraryEntry] = []
    @State private var loadedAccess: LumenAccess?
    private var items: [LibraryEntry] { loadedAccess == LumenAccess(store) ? pins : [] }
    @State private var isLoaded = false
    @State private var kind: LumenKind = .all
    @ScaledMetric(relativeTo: .subheadline) private var tileScale: CGFloat = 1

    private var columns: [GridItem] {
        let minimum = LumenTileMetrics.width(isCompact: sizeClass == .compact) * min(max(tileScale, 1), 2.2)
        return [GridItem(.adaptive(minimum: minimum, maximum: minimum * 1.2), spacing: Tokens.Spacing.s5, alignment: .top)]
    }

    var body: some View {
        Group {
            if isLoaded, items.isEmpty {
                InkEmptyState(systemImage: LibrarySection.pinned.systemImage, title: LibrarySection.pinned.placeholderMessage)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s5) {
                        if sizeClass != .compact {
                            LumenPlaceHeading(title: Text(LibrarySection.pinned.title),
                                              line: Text(verbatim: LumenLibraryStrings.tr("Pinned items also stay on top of All notes.")))
                        }
                        LumenKindChips(entries: items, kind: $kind)
                        let shown = items.filter(kind.matches)
                        if shown.isEmpty, isLoaded { LumenNothingOfKind { kind = .all } }
                        LazyVGrid(columns: columns, alignment: .leading, spacing: Tokens.Spacing.s6) {
                            ForEach(shown) { entry in
                                InkTapArea { open(entry) } label: { LumenEntryTile(entry: entry) }
                                    .contextMenu { LooksMenuItems(entry: entry) }
                                    .modifier(PinAction(entry: entry))
                                    .accessibilityIdentifier("pinned.item")
                            }
                        }
                    }
                    .padding(Tokens.Spacing.s6)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colors.surface)
        .navigationTitle(LibrarySection.pinned.title)
        .navigationBarTitleDisplayMode(sizeClass != .compact ? .inline : .automatic)
        .task(id: LumenReadKey(store)) {
            let access = LumenAccess(store)
            guard !access.locked, let backend = store.backend else { return }
            let entries = await Task.detached(priority: .userInitiated) { (try? backend.pinnedItems()) ?? [] }.value
            guard !Task.isCancelled, access == LumenAccess(store) else { return }
            pins = entries.filter(LumenLibraryPrivacy(store.encryption).allows)
            loadedAccess = access
            isLoaded = true
        }
    }

    private func open(_ entry: LibraryEntry) {
        if entry.kind == .folder {
            navigator.push(.folder(entry.path))
        } else {
            store.open(entry, from: L10n.tr("Pinned"))
        }
    }
}
