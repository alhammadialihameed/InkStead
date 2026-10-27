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

    /// Calls slower than this are logged.
    static let slowThreshold: Duration = .milliseconds(16)

    /// Runs `body`, logging it when it is slow and marking it for Instruments.
    @discardableResult
    static func measure<T>(_ name: StaticString, _ body: () throws -> T) rethrows -> T {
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

    /// Debug builds: logs every time the main thread does not answer for
    /// more than a quarter second, with how long it was stuck.
    static func startHangWatch() {
        #if DEBUG
        let thread = Thread {
            while true {
                let answered = DispatchSemaphore(value: 0)
                let start = ContinuousClock.now
                DispatchQueue.main.async { answered.signal() }
                if answered.wait(timeout: .now() + 0.25) == .timedOut {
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
