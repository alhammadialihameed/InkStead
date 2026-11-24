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
    /// Work for the tick after the next (`inFrameAfterNext`).
    private var waitingLater: [() -> Void] = []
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

    /// Runs `body` in a frame of its own, after the one being built now.
    /// When the main thread runs past a frame's start, the display link
    /// fires as soon as it is free, in the same pass of the run loop, so
    /// work put off with `afterNextFrame` lands in the same late frame.
    /// Waiting one more tick puts it in the next frame (#180, #181).
    func inFrameAfterNext(_ body: @escaping () -> Void) {
        waitingLater.append(body)
        start()
    }

    /// Starts counting frames for the whole run (`-perf.frames`).
    func startIfMeasuring() {
        guard isMeasuring else { return }
        start()
        watchMainThread()
        measureFocusUpdates()
    }

    /// The canvas's part of a focus update: UIKit asks it for its focusable
    /// items (#261). Wraps the container only while measuring.
    func timedFocusItems(_ container: UIFocusItemContainer) -> UIFocusItemContainer {
        isMeasuring ? TimedFocusItems(container) : container
    }

    /// Times UIKit's focus updates (#261): after a scroll comes to rest, the
    /// focus system walks the editor's views on the main thread. Only while
    /// measuring (`-perf.frames`), never in a normal run.
    private func measureFocusUpdates() {
        let selector = #selector(UIFocusSystem.updateFocusIfNeeded)
        guard let method = class_getInstanceMethod(UIFocusSystem.self, selector) else { return }
        typealias Update = @convention(c) (AnyObject, Selector) -> Void
        let original = unsafeBitCast(method_getImplementation(method), to: Update.self)
        let measured: @convention(block) (AnyObject) -> Void = { system in
            Perf.measure("uikit: focus update") { original(system, selector) }
        }
        method_setImplementation(method, imp_implementationWithBlock(measured))
    }

    /// When the main thread last woke up.
    private var passStart: CFAbsoluteTime = 0

    /// Logs each pass of the main run loop that kept the thread busy for
    /// longer than a frame at 60 Hz: next to `late frame`, it tells work on
    /// the main thread from work elsewhere (the render server, the GPU).
    private func watchMainThread() {
        let activities = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue
        let observer = CFRunLoopObserverCreateWithHandler(nil, activities, true, 0) { [weak self] _, activity in
            guard let self else { return }
            let now = CFAbsoluteTimeGetCurrent()
            if activity == .afterWaiting {
                self.passStart = now
            } else if self.passStart > 0 {
                let ms = (now - self.passStart) * 1000
                if ms > 16, !Perf.quiet { Perf.log.notice("main thread busy \(Int(ms.rounded()), privacy: .public) ms") }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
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
        if !waiting.isEmpty || !waitingLater.isEmpty {
            let run = waiting
            waiting = waitingLater
            waitingLater.removeAll()
            run.forEach { $0() }
        }
        guard isMeasuring else {
            if waiting.isEmpty, waitingLater.isEmpty { stop() }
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
            if expected > 0, interval > expected * 1.5 {
                hitches += 1
                // Each one with its time, to line up with the work logged around it (not in UI
                // tests: the two-second summary counts them).
                if !Perf.quiet { Perf.log.notice("late frame \(Int((interval * 1000).rounded()), privacy: .public) ms") }
            }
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

/// Times how long a view's subtree takes to list its focusable items.
private final class TimedFocusItems: NSObject, UIFocusItemContainer {
    private let wrapped: UIFocusItemContainer

    init(_ wrapped: UIFocusItemContainer) {
        self.wrapped = wrapped
    }

    var coordinateSpace: UICoordinateSpace { wrapped.coordinateSpace }

    func focusItems(in rect: CGRect) -> [UIFocusItem] {
        Perf.measure("uikit: focus items in the canvas") { wrapped.focusItems(in: rect) }
    }
}
