// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

/// Today: the date and the notes, notebooks and files opened or edited
/// today (PLT-07: recent notes first; cards due and today's tasks join them
/// once Study and Tasks exist). "Nothing for today yet" only shows when
/// nothing was touched today.
struct TodayView: View {
    var body: some View {
        // The Lumen Today behind its flag (Lumen/Today); the screen below otherwise, unchanged.
        if LumenFlags.shared.today {
            LumenTodayView()
        } else {
            ClassicTodayView()
        }
    }
}

/// Today before the Lumen design.
struct ClassicTodayView: View {
    @Environment(LibraryStore.self) private var store
    @Environment(\.inkColors) private var colors
    @State private var items: [LibraryEntry] = []
    @State private var isLoaded = false
    @State private var activityRevision = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Spacing.s8) {
                Text(Date.now, format: .dateTime.weekday(.wide).month(.wide).day())
                    .font(.subheadline)
                    .foregroundStyle(colors.onSurfaceMuted)
                // M6: today's note, quick capture, tasks and agenda.
                TodayKnowledgeView(embedded: true)
                if !items.isEmpty {
                    VStack(alignment: .leading, spacing: Tokens.Spacing.s2) {
                        Text("Opened or edited today")
                            .font(.headline)
                            .foregroundStyle(colors.onSurface)
                            .accessibilityAddTraits(.isHeader)
                        LazyVStack(spacing: 0) {
                            ForEach(items) { entry in
                                InkTapArea { store.open(entry, from: L10n.tr("Today")) } label: { EntryRow(entry: entry) }
                                    .accessibilityIdentifier("today.item")
                                if entry.id != items.last?.id { Divider() }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Tokens.Spacing.s4)
        }
        .background(colors.surface)
        .navigationTitle(Text("Today"))
        .onReceive(NotificationCenter.default.publisher(for: RecentActivity.changedNotification).receive(on: RunLoop.main)) { _ in
            activityRevision += 1
        }
        .task(id: "\(store.revision)|\(activityRevision)") {
            guard let backend = store.backend else { return }
            let candidates = await Task.detached(priority: .userInitiated) {
                TodayItems.candidates(backend)
            }.value
            items = TodayItems.select(candidates)
            isLoaded = true
        }
    }
}

/// What Today lists: the items opened or edited today, on this device or
/// synced from another one, newest first.
enum TodayItems {
    /// How many folders and items the walk for edits looks at, so a huge
    /// library never makes Today slow.
    static let folderLimit = 200
    static let entryLimit = 5_000

    /// The core's recents plus the library's items, a bounded walk from the
    /// top. Runs off the main thread.
    static func candidates(_ backend: LibraryBackend) -> [LibraryEntry] {
        var result = (try? backend.recent(limit: 50)) ?? []
        var folders = [""]
        var visited = 0
        while !folders.isEmpty, visited < folderLimit, result.count < entryLimit {
            let folder = folders.removeFirst()
            visited += 1
            for entry in (try? backend.listFolder(folder, sort: SortSpec())) ?? [] {
                if entry.kind == .folder {
                    folders.append(entry.path)
                } else {
                    result.append(entry)
                }
            }
        }
        return result
    }

    /// The items whose last open or edit here, or whose file date (an edit
    /// synced from another device), falls on today in the device's time zone.
    static func select(_ entries: [LibraryEntry], now: Date = Date(), calendar: Calendar = .current,
                       defaults: UserDefaults = .standard) -> [LibraryEntry] {
        var seen = Set<String>()
        var timed: [(entry: LibraryEntry, time: Date)] = []
        for entry in entries where entry.kind != .folder && seen.insert(entry.path).inserted {
            let time = max(RecentActivity.date(for: entry, defaults: defaults), entry.modified)
            if calendar.isDate(time, inSameDayAs: now) {
                timed.append((entry, time))
            }
        }
        return timed.sorted { $0.time > $1.time }.map(\.entry)
    }
}
