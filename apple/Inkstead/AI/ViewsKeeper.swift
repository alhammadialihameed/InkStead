// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

// "Keep views up to date" (AUD-23 step 4) on iPad and iPhone. Notes that change are remembered;
// once a note has been quiet for a minute the core updates its out-of-date views, in the
// background, with the core's own rule (the setting, the switch, long notes only while charging).
// Views are made on the device only, so nothing leaves it.

/// Which notes changed when; pure, so the tests run it.
struct ViewsSchedule {
    static let quietSeconds: TimeInterval = 60
    private(set) var changed: [String: Date] = [:]

    /// A note's text changed. Views themselves and other files are not notes with views.
    mutating func noteChanged(_ path: String, at time: Date) {
        guard path.hasSuffix(".md") || path.hasSuffix(".md.age") || path.hasSuffix(".ink"),
              !path.contains(".views/") else { return }
        changed[path] = time
    }

    /// The notes quiet long enough, with how long; they leave the schedule.
    mutating func due(at now: Date) -> [(path: String, quietMs: UInt64)] {
        let ready = changed.filter { now.timeIntervalSince($0.value) >= Self.quietSeconds }
        for path in ready.keys { changed[path] = nil }
        return ready.map { (path: $0.key, quietMs: UInt64(now.timeIntervalSince($0.value) * 1000)) }
            .sorted { $0.path < $1.path }
    }
}

@MainActor
final class ViewsKeeper {
    static let shared = ViewsKeeper()

    private var schedule = ViewsSchedule()
    private var subscription: LibraryEventSubscription?
    private var timer: Timer?
    private weak var library: LibraryBackend?

    /// Starts listening to the open library's changes.
    func attach(_ backend: LibraryBackend) {
        library = backend
        schedule = ViewsSchedule()
        subscription = (backend as? SyncBackend)?.events.subscribe { event in
            guard event.kind == .document, let path = event.path else { return }
            Task { @MainActor in ViewsKeeper.shared.noteChanged(path) }
        }
        UIDevice.current.isBatteryMonitoringEnabled = true
    }

    private func noteChanged(_ path: String) {
        schedule.noteChanged(path, at: Date())
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { _ in
            Task { @MainActor in ViewsKeeper.shared.tick() }
        }
    }

    private func tick() {
        let due = schedule.due(at: Date())
        if schedule.changed.isEmpty {
            timer?.invalidate()
            timer = nil
        }
        guard !due.isEmpty, let ai = (library as? AILibraryBackend)?.ai else { return }
        let state = UIDevice.current.batteryState
        let charging = state == .charging || state == .full
        Task.detached(priority: .background) {
            for note in due {
                _ = try? ai.updateStaleViews(path: note.path, quietMs: note.quietMs, charging: charging)
            }
        }
    }
}
