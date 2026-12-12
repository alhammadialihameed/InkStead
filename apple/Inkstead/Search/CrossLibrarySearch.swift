// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Whether Search looks in the currently open library or across all libraries on this device (`5:search`, `5:search-none`).
enum SearchLibraryScope: String, CaseIterable, Identifiable, Hashable {
    case thisLibrary
    case allLibraries

    var id: String { rawValue }

    var title: String {
        switch self {
        case .thisLibrary: SearchL10n.tr("This library")
        case .allLibraries: SearchL10n.tr("All libraries")
        }
    }
}

/// One registered library on this device that Search can query and open.
struct RegisteredLibraryTarget: Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var path: String
    /// Shared library folder name under `CoreBridge.sharedLibrariesURL`, or nil for this device's own library.
    var sharedFolder: String?
    /// True when the own library lives in a picked cloud folder.
    var cloudFolder: Bool
    var isCurrent: Bool
    /// True when App Lock or library protection blocks reading this library right now.
    var isLocked: Bool

    var isShared: Bool { sharedFolder != nil }
}

/// A search hit tagged with the library it came from.
struct ScopedSearchHit: Identifiable, Hashable {
    var libraryID: String
    var libraryName: String
    var sharedFolder: String?
    var isCurrentLibrary: Bool
    var hit: InkSourceHit

    var id: String { "\(libraryID)|\(hit.id)" }
}

/// One note, notebook or file in the search results, scoped to its library.
struct ScopedSearchGroup: Identifiable, Hashable {
    var libraryID: String
    var libraryName: String
    var sharedFolder: String?
    var isCurrentLibrary: Bool
    var path: String
    var title: String
    var kind: EntryKind
    var hits: [ScopedSearchHit]

    var id: String { "\(libraryID)|\(path)" }

    /// Groups scoped hits by `(libraryID, path)`, preserving order of first appearance.
    static func group(_ results: [ScopedSearchHit]) -> [ScopedSearchGroup] {
        var order: [String] = []
        var groups: [String: ScopedSearchGroup] = [:]
        for scoped in results {
            let key = "\(scoped.libraryID)|\(scoped.hit.path)"
            if groups[key] == nil {
                order.append(key)
                groups[key] = ScopedSearchGroup(
                    libraryID: scoped.libraryID,
                    libraryName: scoped.libraryName,
                    sharedFolder: scoped.sharedFolder,
                    isCurrentLibrary: scoped.isCurrentLibrary,
                    path: scoped.hit.path,
                    title: scoped.hit.title,
                    kind: scoped.hit.kind,
                    hits: []
                )
            }
            groups[key]?.hits.append(scoped)
        }
        return order.compactMap { groups[$0] }
    }
}

/// Aggregated result of a single-library or cross-library search pass.
struct CrossLibrarySearchOutcome {
    var hits: [ScopedSearchHit]
    var pendingPages: Int
    var searchedLibraryCount: Int
    var skippedLockedLibraries: Int

    static let empty = CrossLibrarySearchOutcome(
        hits: [],
        pendingPages: 0,
        searchedLibraryCount: 0,
        skippedLockedLibraries: 0
    )
}

/// Discovers registered libraries on this device and searches across them via `LibraryBackend` / `CoreBridge`.
enum CrossLibrarySearcher {
    /// Builds the list of all registered libraries on this device, current library first.
    @MainActor
    static func registeredTargets(
        store: LibraryStore,
        allowsSensitiveUI: Bool? = nil
    ) -> [RegisteredLibraryTarget] {
        let unlocked = allowsSensitiveUI ?? AppLockController.shared.allowsSensitiveUI
        let ownURL = LibraryStore.libraryURL
        let ownPath = ownURL.path(percentEncoded: false)
        let ownTarget = RegisteredLibraryTarget(
            id: "own",
            name: CLB.tr("My library"),
            path: ownPath,
            sharedFolder: nil,
            cloudFolder: LibraryStore.isInFolder,
            isCurrent: store.isOwnLibraryOpen,
            isLocked: !unlocked
        )

        var seenPaths: Set<String> = [ownPath]
        var others: [RegisteredLibraryTarget] = []
        let openShared = LibraryStore.openSharedFolder

        for ref in store.sharedLibraries {
            let folder = URL(fileURLWithPath: ref.path).lastPathComponent
            guard seenPaths.insert(ref.path).inserted else { continue }
            let isCurrent = !store.isOwnLibraryOpen && openShared == folder
            others.append(
                RegisteredLibraryTarget(
                    id: ref.id.isEmpty ? folder : ref.id,
                    name: ref.name.isEmpty ? folder : ref.name,
                    path: ref.path,
                    sharedFolder: folder,
                    cloudFolder: false,
                    isCurrent: isCurrent,
                    isLocked: !unlocked
                )
            )
        }

        var all = [ownTarget] + others.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        if let currentIndex = all.firstIndex(where: \.isCurrent), currentIndex != 0 {
            let current = all.remove(at: currentIndex)
            all.insert(current, at: 0)
        }
        return all
    }

    /// Searches either the current library or all registered libraries, applying `filterSet` per library.
    static func search(
        targets: [RegisteredLibraryTarget],
        scope: SearchLibraryScope,
        coreQuery: String,
        rawQuery: String,
        filterSet: SearchFilterSet,
        limitPerLibrary: Int = 200,
        openBackend: (RegisteredLibraryTarget) throws -> LibraryBackend?
    ) -> CrossLibrarySearchOutcome {
        let activeTargets: [RegisteredLibraryTarget]
        switch scope {
        case .thisLibrary:
            if let current = targets.first(where: \.isCurrent) {
                activeTargets = [current]
            } else if let first = targets.first {
                activeTargets = [first]
            } else {
                return .empty
            }
        case .allLibraries:
            activeTargets = targets
        }

        var allHits: [ScopedSearchHit] = []
        var pendingPages = 0
        var searchedCount = 0
        var skippedLocked = 0

        for target in activeTargets {
            // Respect App Lock: never read or surface hits from a locked library.
            if target.isLocked {
                skippedLocked += 1
                continue
            }
            guard let backend = try? openBackend(target) else { continue }
            searchedCount += 1

            let (allItems, folderColors) = collectAllItems(in: "", backend: backend)
            var byPath: [String: LibraryEntry] = [:]
            for item in allItems { byPath[item.path] = item }

            let rawResult: InkSearchResults
            if coreQuery.isEmpty {
                let titleHits = allItems.map { item in
                    InkSourceHit(
                        path: item.path,
                        title: item.shownName,
                        kind: item.kind,
                        source: .title,
                        snippet: item.shownName,
                        line: 0,
                        page: nil,
                        pageID: nil,
                        target: nil,
                        atMs: nil,
                        endMs: nil,
                        speaker: nil,
                        boxes: [],
                        likely: false
                    )
                }
                rawResult = InkSearchResults(hits: titleHits, pendingPages: 0)
            } else if let sources = backend as? SourceSearchBackend {
                var found = (try? sources.searchAll(coreQuery, limit: limitPerLibrary)) ?? .empty
                found.hits = NotebookPictureReader.place(found.hits, library: backend)
                rawResult = found
            } else {
                rawResult = InkSearchResults(textHits: (try? backend.search(coreQuery, limit: limitPerLibrary)) ?? [])
            }

            for hit in rawResult.hits where byPath[hit.path] == nil {
                if let entry = try? backend.item(hit.path) { byPath[hit.path] = entry }
            }

            // Title hits have no transcript. Resolve recording ownership inside this unlocked library only.
            var recordings = Set<String>()
            if filterSet.kind == .recording, let audio = backend as? AudioLibraryBackend,
               rawResult.hits.contains(where: { $0.kind == .notebook && $0.source == .title }) {
                recordings = Set(audio.audioUsage().filter { $0.recordings > 0 }.map(\.path))
            }
            let filtered = filterSet.filterHits(
                rawResult.hits,
                query: rawQuery,
                entriesByPath: byPath,
                folderColors: folderColors,
                recordings: recordings
            )
            pendingPages += rawResult.pendingPages
            allHits.append(contentsOf: filtered.map {
                ScopedSearchHit(
                    libraryID: target.id,
                    libraryName: target.name,
                    sharedFolder: target.sharedFolder,
                    isCurrentLibrary: target.isCurrent,
                    hit: $0
                )
            })
        }

        return CrossLibrarySearchOutcome(
            hits: allHits,
            pendingPages: pendingPages,
            searchedLibraryCount: searchedCount,
            skippedLockedLibraries: skippedLocked
        )
    }

    static func collectAllItems(in folder: String, backend: LibraryBackend) -> ([LibraryEntry], [String: String]) {
        let entries = (try? backend.listFolder(folder, sort: SortSpec())) ?? []
        var items: [LibraryEntry] = []
        var colors: [String: String] = [:]
        for entry in entries {
            if entry.kind == .folder {
                if let c = entry.color, !c.isEmpty { colors[entry.path] = c }
                let (childItems, childColors) = collectAllItems(in: entry.path, backend: backend)
                items.append(contentsOf: childItems)
                colors.merge(childColors) { _, new in new }
            } else {
                items.append(entry)
            }
        }
        return (items, colors)
    }
}
