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
    /// inkstead://open: the item with its page or line, and the window the link came to.
    case openItem(ItemLink.Target, window: String?)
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
        /// The window it came from; nil in what an older version saved.
        var window: String?
    }

    /// How long a request waits for the unlock.
    static let maxAge: TimeInterval = 10 * 60
    /// How long "Start a recording" waits: the microphone only for a request just made.
    static let recordMaxAge: TimeInterval = 2 * 60

    /// With this many waiting, requests that come as a link are refused, with a message: any app can send links.
    /// What already waits stays, and what the person asked for themselves (Siri, Shortcuts, the app icon, a quick
    /// note) always gets in. A widget's links can't be told apart from another app's, so they count as links.
    static let maxCount = 20

    /// Where a request came from.
    enum Origin {
        case person, link
    }

    /// Something that didn't happen, said once the app is unlocked and a library has loaded.
    enum Notice: String, CaseIterable {
        /// A link was refused: too many requests were waiting.
        case full
        /// A request waited longer than `maxAge`.
        case tooOld
        /// No window was left to open a link.
        case linkNotOpened

        @MainActor var text: String {
            switch self {
            case .full: XKL.tr("Some requests from links or widgets weren't done, because too many were waiting. Try them again.")
            case .tooOld: XKL.tr("Some requests waited too long and weren't done. Try them again.")
            case .linkNotOpened: XKL.tr("A link wasn't opened. Open it again.")
            }
        }
    }

    /// Whether `entry` may still be handed on at `now` (a clock set back counts as too old).
    nonisolated static func isFresh(_ entry: Entry, now: Date) -> Bool {
        let age = now.timeIntervalSince(entry.at)
        return age >= 0 && age <= (entry.request == .record ? recordMaxAge : maxAge)
    }

    private let defaults: UserDefaults
    private let key: String
    private(set) var entries: [Entry]
    /// Where a request goes once its turn comes; the app by default.
    var deliver: @MainActor (WaitingRequest, _ window: String?) -> Void = WaitingRequests.deliverToApp
    /// Whether the app lock is on now.
    var lockedNow: @MainActor () -> Bool = { AppLockController.shared.isLockedNow }
    /// Whether the app can take the next request: a library has loaded, and the one before it is taken.
    var ready: @MainActor () -> Bool = {
        LoadedWindows.hasLoaded && KnowledgeActions.shared.request == nil && AssistantRequests.pending == nil
    }
    /// Shows a message; false when no window can, and then it is kept.
    var notify: @MainActor (String) -> Bool = { LoadedWindows.show($0) }
    /// What still has to be said, kept on disk as the requests are.
    private(set) var notices: [Notice]
    /// A request is on its way to the app: the next waits for a later turn.
    private var handing = false

    var items: [WaitingRequest] { entries.map(\.request) }

    init(defaults: UserDefaults = .standard, key: String = "applock.waiting") {
        notices = (defaults.stringArray(forKey: key + ".notices") ?? []).compactMap(Notice.init(rawValue:))
        self.defaults = defaults
        self.key = key
        // What an older version kept (requests without a time) is dropped: its age is unknown.
        entries = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    /// Adds `request` after the ones that wait. False when it is refused (a link, with `maxCount` waiting): nothing
    /// that waits is dropped for it, and a message says so after the unlock.
    @discardableResult
    func add(
        _ request: WaitingRequest, from origin: Origin = .person, window: String? = nil, now: Date = Date()
    ) -> Bool {
        dropStale(now: now)
        if entries.last?.request == request {
            entries[entries.count - 1].at = now
            entries[entries.count - 1].window = window
            save()
            return true
        }
        var next = entries
        // Of the links to an item only the newest waits, so many links don't open one after another.
        if case .openItem = request {
            next.removeAll { if case .openItem = $0.request { true } else { false } }
        }
        if origin == .link, next.count >= Self.maxCount {
            note(.full)
            return false
        }
        entries = next + [Entry(request: request, at: now, window: window)]
        save()
        return true
    }

    /// Keeps `notice` until it has been shown.
    func note(_ notice: Notice) {
        guard !notices.contains(notice) else { return }
        notices.append(notice)
        saveNotices()
    }

    private func dropStale(now: Date) {
        let fresh = entries.filter { Self.isFresh($0, now: now) }
        guard fresh.count < entries.count else { return }
        entries = fresh
        save()
        note(.tooOld)
    }

    /// The request whose turn it is, taken off the queue; requests too old to hand on go with it.
    func take(now: Date = Date()) -> WaitingRequest? { takeEntry(now: now)?.request }

    private func takeEntry(now: Date = Date()) -> Entry? {
        dropStale(now: now)
        guard !entries.isEmpty else { return nil }
        let first = entries.removeFirst()
        save()
        return first
    }

    /// Hands the next request to the app on the next turn of the main queue, unless the lock is
    /// on. Called again by each request's handler once it is handled, so the queue never empties
    /// in one pass, with each request's screen replacing the one before. They stay on disk until a library has
    /// loaded. After the last one, what didn't happen is said.
    func handOn() {
        guard !handing, !entries.isEmpty || !notices.isEmpty else { return }
        handing = true
        DispatchQueue.main.async { [self] in
            MainActor.assumeIsolated {
                handing = false
                guard !lockedNow(), ready() else { return }
                if let next = takeEntry() {
                    deliver(next.request, next.window)
                } else {
                    showNotices()
                }
            }
        }
    }

    private func showNotices() {
        guard !notices.isEmpty, notify(notices.map(\.text).joined(separator: " ")) else { return }
        notices = []
        saveNotices()
    }

    static func deliverToApp(_ request: WaitingRequest, from window: String?) {
        switch request {
        case .openNote(let path):
            AssistantRequests.post(.open(path))
        case .record:
            AssistantRequests.post(.record)
        case .daily:
            KnowledgeActions.shared.open(.daily, in: LoadedWindows.target(preferring: window))
        case .capture(let kind, let via):
            KnowledgeActions.shared.open(.capture(kind: kind, via: via), in: LoadedWindows.target(preferring: window))
        case .openItem(let target, let window):
            // In the window the link came to, while that is in front; else in the first to take it.
            let shown = window.flatMap { InksteadWindows.isInFront($0) ? $0 : nil }
            if KnowledgeActions.shared.itemRequest == nil {
                KnowledgeActions.shared.postItem(target, window: shown)
            } else {
                // A newer link came meanwhile: only the newest opens.
                shared.handOn()
            }
        }
    }

    private func saveNotices() {
        if notices.isEmpty {
            defaults.removeObject(forKey: key + ".notices")
        } else {
            defaults.set(notices.map(\.rawValue), forKey: key + ".notices")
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
