// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Work that can wait until the app is on screen (#258, budget: a usable
/// library within 1.5 s of a cold start). Loading the local AI models, the
/// AI index, the system model, Spotlight's titles and emptying the trash
/// are queued here at launch and start a few seconds after the first frame,
/// so they don't compete with the core, SwiftUI and the restored note for
/// the main thread, the disk and the CPU. Work queued after that runs at
/// once. Each piece is a signpost interval (Points of Interest), so a
/// launch trace shows when it ran.
@MainActor
final class StartupGate {
    static let shared = StartupGate()
    /// How long after the first frame the deferred work starts.
    static let delay: Duration = .seconds(3)

    /// The launch is over (the gate opened); work still waits while a document opens.
    private(set) var isOpen = false
    private var waiting: [(name: StaticString, work: () -> Void)] = []
    private var holds: [String: Int] = [:]
    private var limits: [String: [UUID]] = [:]

    /// After the first page is on screen the open animation still runs; work waits this much longer.
    static let settle: Duration = .seconds(1)
    /// A hold nobody released (an open that failed) stops holding after this.
    static let holdLimit: Duration = .seconds(10)

    /// The names of the work still waiting (for the tests).
    var waitingNames: [String] { waiting.map { "\($0.name)" } }

    /// A document is opening: nothing runs until each hold is released.
    func hold(_ reason: String) {
        holds[reason, default: 0] += 1
    }

    func release(_ reason: String) {
        guard let n = holds[reason] else { return }
        holds[reason] = n > 1 ? n - 1 : nil
        runWaiting()
    }

    /// Runs `work` once the gate is open and no document is opening: now when that is so.
    func later(_ name: StaticString, _ work: @escaping () -> Void) {
        if isOpen, holds.isEmpty {
            Perf.measure(name, work)
        } else {
            waiting.append((name, work))
        }
    }

    /// Opens the gate and runs what waited, in the order it was queued, unless a document is
    /// opening.
    func open() {
        guard !isOpen else { return }
        isOpen = true
        runWaiting()
    }

    private func runWaiting() {
        guard isOpen, holds.isEmpty, !waiting.isEmpty else { return }
        let run = waiting
        waiting.removeAll()
        Perf.measure("launch: deferred work") {
            for item in run { Perf.measure(item.name, item.work) }
        }
    }

    /// A document starts opening (#258): start-up work (models, indexing) waits until its first
    /// page is on screen and has settled.
    func opening(_ reason: String) {
        hold(reason)
        let token = UUID()
        limits[reason, default: []].append(token)
        Task { @MainActor in
            try? await Task.sleep(for: Self.holdLimit)
            guard let i = self.limits[reason]?.firstIndex(of: token) else { return }
            self.limits[reason]?.remove(at: i)
            self.release(reason)
        }
    }

    /// The document's first page is on screen.
    func opened(_ reason: String) {
        guard var tokens = limits[reason], !tokens.isEmpty else { return }
        tokens.removeFirst()
        limits[reason] = tokens
        Task { @MainActor in
            try? await Task.sleep(for: Self.settle)
            self.release(reason)
        }
    }

    /// Opens the gate `delay` after the first frame, and marks that frame
    /// for Instruments.
    func openAfterFirstFrame(delay: Duration = StartupGate.delay) {
        FrameClock.shared.afterNextFrame {
            Perf.signposter.emitEvent("launch: first frame")
            Task { @MainActor in
                try? await Task.sleep(for: delay)
                self.open()
            }
        }
    }
}
