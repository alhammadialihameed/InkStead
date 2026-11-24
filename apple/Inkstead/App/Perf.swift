// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import os

/// Timing for the places where the app waits on the core: signposts for
/// Instruments (Points of Interest) and a log line for anything slow, so
/// `log stream --predicate 'subsystem == "org.inkstead.app" AND category == "perf"'`
/// shows where the main thread stalls.
enum Perf {
    static let log = Logger(subsystem: "org.inkstead.app", category: "perf")
    static let signposter = OSSignposter(subsystem: "org.inkstead.app", category: .pointsOfInterest)

    /// UI tests (`-ui.quietLogs`, from `UITestLaunch.fresh()`): no line or signpost per measured
    /// call or per frame. Under XCTest's element queries a run of those got the process
    /// quarantined for its logging volume, and XCTest's own fault callback then crashed the app
    /// (`__LIBTRACE_CLIENT_QUARANTINED_DUE_TO_HIGH_LOGGING_VOLUME__`). The budget intervals and the
    /// two-second summaries stay, for PerfUITests.
    static let quiet = ProcessInfo.processInfo.arguments.contains("-ui.quietLogs")

    /// Calls slower than this are logged; in performance runs (`-perf.frames`)
    /// every measured call over 2 ms, to see where a frame goes.
    static let slowThreshold: Duration = ProcessInfo.processInfo.arguments.contains("-perf.frames")
        ? .milliseconds(2) : .milliseconds(16)

    /// Runs `body`, logging it when it is slow and marking it for Instruments.
    @discardableResult
    static func measure<T>(_ name: StaticString, _ body: () throws -> T) rethrows -> T {
        if quiet { return try body() }
        let state = signposter.beginInterval(name)
        let start = ContinuousClock.now
        defer {
            let elapsed = ContinuousClock.now - start
            signposter.endInterval(name, state)
            if elapsed > slowThreshold {
                let main = Thread.isMainThread
                log.notice("slow \(name, privacy: .public): \(milliseconds(elapsed), privacy: .public) ms\(main ? " on the main thread" : "", privacy: .public)")
            }
        }
        return try body()
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var marks: [String: ContinuousClock.Instant] = [:]
    nonisolated(unsafe) private static var intervals: [String: OSSignpostIntervalState] = [:]

    /// The intervals measured against the budgets (`docs/perf/budgets.md`),
    /// named once so the UI tests' signpost metrics find them.
    enum Mark {
        static let openNotebook: StaticString = "open notebook"
        static let back: StaticString = "back"
        static let goToPage: StaticString = "go to page"
    }

    /// Starts timing something that ends elsewhere, such as a screen opening.
    static func begin(_ key: String) {
        lock.lock()
        marks[key] = .now
        lock.unlock()
    }

    /// Ends what `begin` started and logs how long it took, once.
    static func end(_ key: String) {
        lock.lock()
        let start = marks.removeValue(forKey: key)
        lock.unlock()
        guard let start else { return }
        log.notice("\(key, privacy: .public) took \(milliseconds(ContinuousClock.now - start), privacy: .public) ms")
    }

    /// Starts a budgeted interval, also as a signpost interval for
    /// Instruments and `XCTOSSignpostMetric`. Starting it again restarts it.
    static func begin(_ name: StaticString) {
        let key = "\(name)"
        let state = signposter.beginInterval(name)
        lock.lock()
        marks[key] = .now
        intervals[key] = state
        lock.unlock()
    }

    /// Ends a budgeted interval when the next frame is on screen: what the
    /// person sees is the frame, not the state change before it.
    static func endAtNextFrame(_ name: StaticString) {
        DispatchQueue.main.async {
            MainActor.assumeIsolated { FrameClock.shared.afterNextFrame { end(name) } }
        }
    }

    /// Ends a budgeted interval now.
    static func end(_ name: StaticString) {
        let key = "\(name)"
        lock.lock()
        let start = marks.removeValue(forKey: key)
        let state = intervals.removeValue(forKey: key)
        lock.unlock()
        guard let start, let state else { return }
        signposter.endInterval(name, state)
        log.notice("\(key, privacy: .public) took \(milliseconds(ContinuousClock.now - start), privacy: .public) ms")
    }

    /// The pen or finger moved and the wet ink changed: `touchTime` is the
    /// event's timestamp (`UITouch.timestamp`). The time to the frame that
    /// shows it is added to the ink latency numbers.
    @MainActor
    static func inkChanged(touchTime: TimeInterval) {
        guard FrameClock.shared.isMeasuring else { return }
        FrameClock.shared.inkChanged(touchTime: touchTime)
    }

    /// Debug builds: logs every time the main thread does not answer for
    /// more than a quarter second, with how long it was stuck.
    static func startHangWatch() {
        #if DEBUG
        let thread = Thread {
            while true {
                let answered = DispatchSemaphore(value: 0)
                let start = ContinuousClock.now
                DispatchQueue.main.async { answered.signal() }
                if answered.wait(timeout: .now() + 0.25) == .timedOut, !quiet {
                    answered.wait()
                    log.notice("main thread hung for \(milliseconds(ContinuousClock.now - start), privacy: .public) ms")
                }
                Thread.sleep(forTimeInterval: 0.1)
            }
        }
        thread.name = "org.inkstead.hangwatch"
        thread.qualityOfService = .utility
        thread.start()
        #endif
    }

    /// Time since this process started, from the kernel's start time.
    static func sinceProcessStart() -> Duration {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return .zero }
        let start = info.kp_proc.p_un.__p_starttime
        let started = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        return .milliseconds(Int((Date().timeIntervalSince1970 - started) * 1000))
    }

    static func milliseconds(_ duration: Duration) -> Int {
        Int(duration.components.seconds * 1000) + Int(duration.components.attoseconds / 1_000_000_000_000_000)
    }
}
