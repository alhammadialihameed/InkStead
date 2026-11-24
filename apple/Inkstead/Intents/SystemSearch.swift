// SPDX-License-Identifier: GPL-3.0-or-later

import AppIntents
import CoreSpotlight
import Foundation

// Titles in system search (ORG-08, Q-ORG-10): note and notebook titles go
// into Spotlight, so a note can be found from the home screen. The core says
// which titles may go in (`system_search_items`): titles only, never content;
// never an encrypted note, anything in an encrypted folder, or an encrypted
// or locked notebook; nothing while "Titles in system search" is off.
//
// Privacy: the titles stay in the device's own Spotlight index (each entry
// is local to this device); the note's text is never handed over.

/// A note or notebook as Spotlight sees it.
struct SystemSearchEntry: Hashable, Sendable {
    /// `<library id>:<path>`, the Spotlight identifier.
    var id: String
    var path: String
    var title: String
    var notebook: Bool
    var modifiedMs: Int64
}

protocol SystemSearchBackend: AnyObject {
    var systemSearchLibraryID: String { get }
    /// Every title that may be in Spotlight now; empty while the setting is off.
    func systemSearchItems() throws -> [SystemSearchEntry]
    /// One entry, or nil when it may not be shown.
    func systemSearchItem(_ path: String) -> SystemSearchEntry?
    /// The path a Spotlight identifier names in this library.
    func systemSearchPath(_ id: String) -> String?
}

/// What to add and remove so Spotlight matches the core's list; pure, so the tests run it.
struct SystemSearchPlan: Equatable {
    var index: [SystemSearchEntry] = []
    var remove: [String] = []

    /// `indexed` is what this session put in, by identifier, with title and change time.
    static func make(indexed: [String: SystemSearchEntry], now: [SystemSearchEntry]) -> SystemSearchPlan {
        let ids = Set(now.map(\.id))
        return SystemSearchPlan(
            index: now.filter { indexed[$0.id] != $0 },
            remove: indexed.keys.filter { !ids.contains($0) }.sorted()
        )
    }
}

// MARK: - The entity Spotlight shows

struct NoteTitleEntity: IndexedEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: LocalizedStringResource("Note", table: "Knowledge"))
    static let defaultQuery = NoteTitleQuery()

    let id: String
    let title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }

    /// The title and nothing else.
    var attributeSet: CSSearchableItemAttributeSet {
        let set = CSSearchableItemAttributeSet(contentType: .text)
        set.title = title
        set.displayName = title
        return set
    }

    init(_ entry: SystemSearchEntry) {
        id = entry.id
        title = entry.title
    }
}

struct NoteTitleQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [NoteTitleEntity] {
        guard let library = AssistantLibrary.current as? SystemSearchBackend else { return [] }
        return identifiers.compactMap { id in
            library.systemSearchPath(id).flatMap(library.systemSearchItem).map(NoteTitleEntity.init)
        }
    }

    func suggestedEntities() async throws -> [NoteTitleEntity] { [] }
}

/// Tapping a title in Spotlight opens the note (after unlocking when app lock is on).
struct OpenNoteTitleIntent: OpenIntent {
    static let title = LocalizedStringResource("Open a note", table: "Knowledge")
    static let isDiscoverable = false

    @Parameter(title: LocalizedStringResource("Note", table: "Knowledge"))
    var target: NoteTitleEntity

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let path = SpotlightKeeper.path(of: target.id) else { throw AssistantFailure.notFound }
        AssistantRequests.post(.open(path))
        return .result()
    }
}

// MARK: - Keeping Spotlight up to date

/// Keeps the open library's titles in Spotlight: all of them when the library opens, then
/// what changed, a moment after the last change.
@MainActor
final class SpotlightKeeper {
    static let shared = SpotlightKeeper()
    nonisolated static let lastLibraryKey = "systemSearch.library"

    /// The path a Spotlight identifier names in the library last put in Spotlight; works before
    /// the library has opened (a tap that launches the app). The format is the core's
    /// (`system_search_id`).
    nonisolated static func path(of id: String, defaults: UserDefaults = .standard) -> String? {
        guard let library = defaults.string(forKey: lastLibraryKey), id.hasPrefix(library + ":") else { return nil }
        let path = String(id.dropFirst(library.count + 1))
        return path.isEmpty ? nil : path
    }

    private weak var library: SystemSearchBackend?
    private var libraryID = ""
    private var indexed: [String: SystemSearchEntry] = [:]
    private var subscription: LibraryEventSubscription?
    private var pending: Task<Void, Never>?
    /// The first full pass has started (after launch).
    private(set) var ready = false

    /// Where the first full pass waits for the library to be on screen.
    private let gate: StartupGate

    private let defaults: UserDefaults

    init(gate: StartupGate = .shared, defaults: UserDefaults = .standard) {
        self.gate = gate
        self.defaults = defaults
    }

    func attach(_ backend: LibraryBackend) {
        guard let search = backend as? SystemSearchBackend else { return }
        attach(search, events: (backend as? SyncBackend)?.events)
    }

    func attach(_ search: SystemSearchBackend, events: LibraryEventHub?) {
        library = search
        let id = search.systemSearchLibraryID
        let previous = defaults.string(forKey: Self.lastLibraryKey)
        defaults.set(id, forKey: Self.lastLibraryKey)
        libraryID = id
        indexed = [:]
        subscription = events?.subscribe { [weak self] event in
            guard event.kind == .tree || event.kind == .settings else { return }
            Task { @MainActor in self?.changed() }
        }
        // What an earlier session (or another library) left behind goes first. All of it waits
        // until the library is on screen (#258): listing every title reads the whole library.
        var stale = [id]
        if let previous, previous != id { stale.append(previous) }
        ready = false
        pending?.cancel()
        gate.later("launch: spotlight titles") { [weak self] in
            guard let self, self.libraryID == id else { return }
            self.pending = Task {
                try? await CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: stale)
                self.ready = true
                await self.refresh()
            }
        }
    }

    /// Something in the library changed; Spotlight follows two seconds after the last change.
    /// Before the first full pass has started there is nothing to bring up to date.
    func changed() {
        guard library != nil, ready else { return }
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            await refresh()
        }
    }

    private func refresh() async {
        guard let library else { return }
        let now = await Task.detached(priority: .utility) { (try? library.systemSearchItems()) ?? [] }.value
        guard !Task.isCancelled else { return }
        let plan = SystemSearchPlan.make(indexed: indexed, now: now)
        let index = CSSearchableIndex.default()
        if !plan.remove.isEmpty {
            try? await index.deleteSearchableItems(withIdentifiers: plan.remove)
            for id in plan.remove { indexed[id] = nil }
        }
        let domain = libraryID
        for start in stride(from: 0, to: plan.index.count, by: 500) {
            let batch = Array(plan.index[start..<min(start + 500, plan.index.count)])
            let items = batch.map { entry in
                let entity = NoteTitleEntity(entry)
                let set = entity.attributeSet
                set.contentModificationDate = Date(timeIntervalSince1970: Double(entry.modifiedMs) / 1000)
                set.associateAppEntity(entity)
                return CSSearchableItem(uniqueIdentifier: entry.id, domainIdentifier: domain, attributeSet: set)
            }
            if (try? await index.indexSearchableItems(items)) != nil {
                for entry in batch { indexed[entry.id] = entry }
            }
        }
    }
}
