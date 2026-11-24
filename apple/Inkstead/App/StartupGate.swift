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

    private(set) var isOpen = false
    private var waiting: [(name: StaticString, work: () -> Void)] = []

    /// The names of the work still waiting (for the tests).
    var waitingNames: [String] { waiting.map { "\($0.name)" } }

    /// Runs `work` once the gate is open: now when it already is.
    func later(_ name: StaticString, _ work: @escaping () -> Void) {
        if isOpen {
            Perf.measure(name, work)
        } else {
            waiting.append((name, work))
        }
    }

    /// Opens the gate and runs what waited, in the order it was queued.
    func open() {
        guard !isOpen else { return }
        isOpen = true
        let run = waiting
        waiting.removeAll()
        Perf.measure("launch: deferred work") {
            for item in run { Perf.measure(item.name, item.work) }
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
