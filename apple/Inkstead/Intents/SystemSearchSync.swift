// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Keeping Spotlight in line with the core's list of titles (ORG-08); pure, with the index behind a
// protocol, so the tests run it with a fake index.

/// A note or notebook as Spotlight sees it.
struct SystemSearchEntry: Hashable, Sendable {
    /// `<library id>:<path>`, the Spotlight identifier.
    var id: String
    var path: String
    var title: String
    var notebook: Bool
    var modifiedMs: Int64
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

/// Where the titles go: Core Spotlight in the app, a fake in the tests.
protocol SpotlightIndexing {
    /// Removes every title of these libraries.
    func removeDomains(_ domains: [String]) async throws
    func remove(_ ids: [String]) async throws
    func add(_ entries: [SystemSearchEntry], domain: String) async throws
}

/// What this session put in Spotlight, and bringing it in line with the core's list.
final class SystemSearchSync {
    static let batch = 500
    private(set) var indexed: [String: SystemSearchEntry] = [:]

    /// Brings the index in line with `listed`. A failed listing (a core error) changes nothing: an
    /// error must not empty Spotlight. An id is forgotten only once its removal succeeded, so a
    /// title that must leave (an encrypted note, a locked notebook, the setting off) is removed
    /// again on the retry. Returns false when something failed and a retry is due.
    func apply(_ listed: Result<[SystemSearchEntry], Error>, to index: SpotlightIndexing, domain: String) async -> Bool {
        guard case .success(let now) = listed else { return false }
        let plan = SystemSearchPlan.make(indexed: indexed, now: now)
        var ok = true
        if !plan.remove.isEmpty {
            do {
                try await index.remove(plan.remove)
                for id in plan.remove { indexed[id] = nil }
            } catch {
                ok = false
            }
        }
        for start in stride(from: 0, to: plan.index.count, by: Self.batch) {
            let batch = Array(plan.index[start..<min(start + Self.batch, plan.index.count)])
            do {
                try await index.add(batch, domain: domain)
                for entry in batch { indexed[entry.id] = entry }
            } catch {
                ok = false
            }
        }
        return ok
    }
}
