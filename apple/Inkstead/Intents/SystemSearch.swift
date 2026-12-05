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

protocol SystemSearchBackend: AnyObject {
    var systemSearchLibraryID: String { get }
    /// Every title that may be in Spotlight now; empty while the setting is off.
    func systemSearchItems() throws -> [SystemSearchEntry]
    /// One entry, or nil when it may not be shown.
    func systemSearchItem(_ path: String) -> SystemSearchEntry?
    /// The path a Spotlight identifier names in this library.
    func systemSearchPath(_ id: String) -> String?
    /// "Titles in system search" for this library (Q-ORG-10; per library, synced, on).
    var systemSearchOn: Bool { get }
    func setSystemSearchOn(_ on: Bool) throws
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
        guard let library = ProtectedSettings.string(lastLibraryKey, in: defaults), id.hasPrefix(library + ":") else { return nil }
        let path = String(id.dropFirst(library.count + 1))
        return path.isEmpty ? nil : path
    }

    private weak var library: SystemSearchBackend?
    private var libraryID = ""
    private var sync = SystemSearchSync()
    private var subscription: LibraryEventSubscription?
    private var pending: Task<Void, Never>?
    /// The first full pass has started (after launch).
    private(set) var ready = false

    /// Where the first full pass waits for the library to be on screen.
    private let gate: StartupGate

    private let defaults: UserDefaults
    private let index: SpotlightIndexing
    /// How long to wait before trying a failed removal or addition again.
    private let retryDelay: Duration

    init(gate: StartupGate = .shared, defaults: UserDefaults = .standard,
         index: SpotlightIndexing = CoreSpotlightIndex(), retryDelay: Duration = .seconds(30)) {
        self.gate = gate
        self.defaults = defaults
        self.index = index
        self.retryDelay = retryDelay
    }

    /// The work running now or waiting to run (for the tests).
    var pendingWork: Task<Void, Never>? { pending }

    /// "Titles in system search" for the open library (Q-ORG-10). Off removes the library's titles
    /// from Spotlight; on puts them back.
    var isOn: Bool { library?.systemSearchOn ?? false }

    func setOn(_ on: Bool) throws {
        guard let library else { return }
        try library.setSystemSearchOn(on)
        guard ready else { return }
        pending?.cancel()
        pending = Task { await refresh() }
    }

    func attach(_ backend: LibraryBackend) {
        guard let search = backend as? SystemSearchBackend else { return }
        attach(search, events: (backend as? SyncBackend)?.events)
    }

    func attach(_ search: SystemSearchBackend, events: LibraryEventHub?) {
        library = search
        let id = search.systemSearchLibraryID
        let previous = ProtectedSettings.string(Self.lastLibraryKey, in: defaults)
        defaults.set(id, forKey: Self.lastLibraryKey)
        libraryID = id
        sync = SystemSearchSync()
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
            self.pending = Task { await self.firstPass(removing: stale) }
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

    /// Removes what earlier sessions left (until that succeeds: it may hold titles that must not
    /// stay), then puts the library's titles in.
    private func firstPass(removing domains: [String]) async {
        while !Task.isCancelled {
            do {
                try await index.removeDomains(domains)
                break
            } catch {
                try? await Task.sleep(for: retryDelay)
            }
        }
        guard !Task.isCancelled else { return }
        ready = true
        await refresh()
    }

    private func refresh() async {
        guard let library else { return }
        let listed = await Task.detached(priority: .utility) { Result { try library.systemSearchItems() } }.value
        guard !Task.isCancelled else { return }
        let ok = await sync.apply(listed, to: index, domain: libraryID)
        guard !ok, !Task.isCancelled else { return }
        // A removal or an addition failed, or the core could not list: try again later.
        let delay = retryDelay
        pending = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await refresh()
        }
    }
}

/// Core Spotlight, as `SystemSearchSync` uses it.
struct CoreSpotlightIndex: SpotlightIndexing {
    func removeDomains(_ domains: [String]) async throws {
        try await CSSearchableIndex.default().deleteSearchableItems(withDomainIdentifiers: domains)
    }

    func remove(_ ids: [String]) async throws {
        try await CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: ids)
    }

    func add(_ entries: [SystemSearchEntry], domain: String) async throws {
        let items = await MainActor.run {
            entries.map { entry in
                let entity = NoteTitleEntity(entry)
                let set = entity.attributeSet
                set.contentModificationDate = Date(timeIntervalSince1970: Double(entry.modifiedMs) / 1000)
                set.associateAppEntity(entity)
                return CSSearchableItem(uniqueIdentifier: entry.id, domainIdentifier: domain, attributeSet: set)
            }
        }
        try await CSSearchableIndex.default().indexSearchableItems(items)
    }
}
