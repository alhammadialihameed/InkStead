// SPDX-License-Identifier: GPL-3.0-or-later

import QuartzCore
import UIKit
import os

/// Frame timing for the budgets in `docs/perf/budgets.md`: a display link
/// that counts frames that came late (hitches) and, for the wet ink, the
/// time from a touch event to the frame that shows it. It runs only when
/// the app is started with `-perf.frames` (performance runs and UI tests),
/// and logs a summary every two seconds of activity under the `perf`
/// category:
/// `log stream --predicate 'subsystem == "org.inkstead.app" AND category == "perf"'`.
@MainActor
final class FrameClock: NSObject {
    static let shared = FrameClock()

    /// Measuring frames and ink latency (`-perf.frames`).
    let isMeasuring = ProcessInfo.processInfo.arguments.contains("-perf.frames")

    private var link: CADisplayLink?
    private var waiting: [() -> Void] = []
    private var lastTimestamp: CFTimeInterval = 0
    /// Touch timestamps whose ink waits for its frame.
    private var pendingInk: [TimeInterval] = []

    private var frames = 0
    private var hitches = 0
    private var worstFrameMS = 0.0
    private var inkLatencies: [Double] = []
    private var windowStart: CFTimeInterval = 0
    /// The launch is logged once: when the first frame starts, and when the
    /// frame after it does, which is when the first screen is shown (#258).
    private var launchLogged = false
    private var shownLogged = false

    func inkChanged(touchTime: TimeInterval) {
        pendingInk.append(touchTime)
        start()
    }

    /// Runs `body` once the next frame has been handed to the display.
    func afterNextFrame(_ body: @escaping () -> Void) {
        waiting.append(body)
        start()
    }

    /// Starts counting frames for the whole run (`-perf.frames`).
    func startIfMeasuring() {
        if isMeasuring { start() }
    }

    private func start() {
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
        lastTimestamp = 0
    }

    @objc private func tick(_ link: CADisplayLink) {
        // The changes made before this callback show in the frame at
        // `targetTimestamp`.
        if !pendingInk.isEmpty {
            for t in pendingInk { inkLatencies.append((link.targetTimestamp - t) * 1000) }
            pendingInk.removeAll()
        }
        if !waiting.isEmpty {
            let run = waiting
            waiting.removeAll()
            run.forEach { $0() }
        }
        guard isMeasuring else {
            if waiting.isEmpty { stop() }
            return
        }
        if !launchLogged {
            launchLogged = true
            Perf.log.notice("first frame \(Perf.milliseconds(Perf.sinceProcessStart()), privacy: .public) ms after launch")
        }
        let expected = link.targetTimestamp - link.timestamp
        if lastTimestamp > 0, !shownLogged {
            shownLogged = true
            Perf.log.notice("first screen shown \(Perf.milliseconds(Perf.sinceProcessStart()), privacy: .public) ms after launch")
        }
        if lastTimestamp > 0 {
            let interval = link.timestamp - lastTimestamp
            frames += 1
            worstFrameMS = max(worstFrameMS, interval * 1000)
            // A frame that took more than one and a half refresh intervals
            // left the previous one on screen: a hitch.
            if expected > 0, interval > expected * 1.5 { hitches += 1 }
        } else {
            windowStart = link.timestamp
        }
        lastTimestamp = link.timestamp
        if link.timestamp - windowStart >= 2 { report() }
    }

    private func report() {
        defer {
            frames = 0
            hitches = 0
            worstFrameMS = 0
            inkLatencies.removeAll()
            windowStart = lastTimestamp
        }
        guard frames > 0 else { return }
        var line = "frames \(frames), hitches \(hitches), worst \(Int(worstFrameMS.rounded())) ms"
        if !inkLatencies.isEmpty {
            let sorted = inkLatencies.sorted()
            let p50 = sorted[sorted.count / 2]
            let p95 = sorted[min(sorted.count - 1, sorted.count * 95 / 100)]
            line += String(format: ", ink latency p50 %.1f ms p95 %.1f ms (%d events)", p50, p95, sorted.count)
        }
        Perf.log.notice("\(line, privacy: .public)")
    }

    private func stop() {
        link?.invalidate()
        link = nil
    }
}
