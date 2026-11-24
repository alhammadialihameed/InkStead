// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// A request from outside the app (Siri, Shortcuts, a link, a widget) that waits for the app
/// lock's unlock (M9, UI-26).
enum WaitingRequest: Codable, Equatable {
    /// "Open a note" (ORG-20), or a quick note written while locked, opened once unlocked.
    case openNote(String)
    /// "Start a recording".
    case record
    /// inkstead://daily.
    case daily
    /// A quick capture with "Quick capture while locked" off.
    case capture(kind: String, via: String)
}

/// The requests waiting for the unlock, in turn and kept on disk: one slot lost the first of two
/// requests, and every one when the system ended the app in the meantime. After the unlock they
/// are handed on one at a time, each when the one before it has been handled.
@MainActor
final class WaitingRequests {
    static let shared = WaitingRequests()

    private let defaults: UserDefaults
    private let key: String
    private(set) var items: [WaitingRequest]

    init(defaults: UserDefaults = .standard, key: String = "applock.waiting") {
        self.defaults = defaults
        self.key = key
        items = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([WaitingRequest].self, from: $0) } ?? []
    }

    func add(_ request: WaitingRequest) {
        if items.last == request { return }
        items.append(request)
        save()
    }

    /// The request whose turn it is, taken off the queue.
    func take() -> WaitingRequest? {
        guard !items.isEmpty else { return nil }
        let first = items.removeFirst()
        save()
        return first
    }

    /// Hands the next request to the app, unless the lock is on.
    func handOn() {
        guard !items.isEmpty, !AppLockController.shared.isLockedNow, let next = take() else { return }
        switch next {
        case .openNote(let path):
            AssistantRequests.post(.open(path))
        case .record:
            AssistantRequests.post(.record)
        case .daily:
            KnowledgeActions.shared.request = .daily
        case .capture(let kind, let via):
            KnowledgeActions.shared.request = .capture(kind: kind, via: via)
        }
    }

    private func save() {
        if items.isEmpty {
            defaults.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: key)
        }
    }
}
