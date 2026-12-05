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
/// are handed on one at a time, each on a later turn of the main queue than the one before it.
/// A request waits 10 minutes at most, a recording 2: an old "Start a recording" never turns the
/// microphone on days later.
@MainActor
final class WaitingRequests {
    static let shared = WaitingRequests()

    /// A request and when it came.
    struct Entry: Codable, Equatable {
        var request: WaitingRequest
        var at: Date
    }

    /// How long a request waits for the unlock.
    static let maxAge: TimeInterval = 10 * 60
    /// How long "Start a recording" waits: the microphone only for a request just made.
    static let recordMaxAge: TimeInterval = 2 * 60

    /// Whether `entry` may still be handed on at `now` (a clock set back counts as too old).
    nonisolated static func isFresh(_ entry: Entry, now: Date) -> Bool {
        let age = now.timeIntervalSince(entry.at)
        return age >= 0 && age <= (entry.request == .record ? recordMaxAge : maxAge)
    }

    private let defaults: UserDefaults
    private let key: String
    private(set) var entries: [Entry]
    /// Where a request goes once its turn comes; the app by default.
    var deliver: @MainActor (WaitingRequest) -> Void = WaitingRequests.deliverToApp
    /// Whether the app lock is on now.
    var lockedNow: @MainActor () -> Bool = { AppLockController.shared.isLockedNow }
    /// A request is on its way to the app: the next waits for a later turn.
    private var handing = false

    var items: [WaitingRequest] { entries.map(\.request) }

    init(defaults: UserDefaults = .standard, key: String = "applock.waiting") {
        self.defaults = defaults
        self.key = key
        // What an older version kept (requests without a time) is dropped: its age is unknown.
        entries = ProtectedSettings.data(key, in: defaults).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    func add(_ request: WaitingRequest, now: Date = Date()) {
        if entries.last?.request == request {
            entries[entries.count - 1].at = now
        } else {
            entries.append(Entry(request: request, at: now))
        }
        save()
    }

    /// The request whose turn it is, taken off the queue; requests too old to hand on go with it.
    func take(now: Date = Date()) -> WaitingRequest? {
        let before = entries.count
        entries.removeAll { !Self.isFresh($0, now: now) }
        guard !entries.isEmpty else {
            if before > 0 { save() }
            return nil
        }
        let first = entries.removeFirst()
        save()
        return first.request
    }

    /// Hands the next request to the app on the next turn of the main queue, unless the lock is
    /// on. Called again by each request's handler once it is handled, so the queue never empties
    /// in one pass, with each request's screen replacing the one before.
    func handOn() {
        guard !handing, !entries.isEmpty else { return }
        handing = true
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                handing = false
                guard !lockedNow(), let next = take() else { return }
                deliver(next)
            }
        }
    }

    static func deliverToApp(_ request: WaitingRequest) {
        switch request {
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
        if entries.isEmpty {
            defaults.removeObject(forKey: key)
        } else if let data = try? JSONEncoder().encode(entries) {
            defaults.set(data, forKey: key)
        }
    }
}
