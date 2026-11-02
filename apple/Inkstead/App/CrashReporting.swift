// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation
import MetricKit
import Observation
import UIKit

/// Crash reporting for the app (PLT-14): catches Objective-C exceptions and
/// fatal signals (a Swift trap is SIGTRAP), takes MetricKit's crash and hang
/// diagnostics on the next launch, hands everything to the core, decides
/// safe mode and asks according to `privacy.crashReports`. No SDK, and
/// nothing leaves the iPad unless the person taps Send or chose "always".
@MainActor
@Observable
final class CrashCenter {
    static let shared = CrashCenter()

    private(set) var backend: CrashBackend?
    /// The prompt on this launch is due.
    var promptDue = false
    /// This launch runs in safe mode; the prompt says so.
    var safeModeShown = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var settled = false
    @ObservationIgnored private var metrics: CrashMetrics?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    nonisolated static var folder: URL {
        URL.cachesDirectory.appending(path: "crash-reports", directoryHint: .isDirectory)
    }

    var setting: CrashSetting {
        get { CrashSetting.parse(defaults.string(forKey: CrashSetting.key)) }
        set { defaults.set(newValue.rawValue, forKey: CrashSetting.key) }
    }

    var endpoint: CrashEndpoint {
        get { CrashEndpoint.parse(defaults.string(forKey: CrashEndpoint.key)) }
        set { defaults.set(newValue.value, forKey: CrashEndpoint.key) }
    }

    /// First thing at launch, before the library opens.
    func start() {
        let now = Self.nowMs
        CrashCapture.install(dir: Self.folder, launchMs: now)
        guard let backend = CrashCore.install(dir: Self.folder, context: Self.context, nowMs: now) else { return }
        self.backend = backend
        PendingCrashes.drain(Self.folder) { crash in (try? backend.record(crash, previousRun: true)) != nil }
        let launch = backend.launchBegin(nowMs: now)
        SafeMode.active = launch.safeMode
        safeModeShown = launch.safeMode
        // The launch went well after 10 seconds, or when the app leaves the
        // screen sooner.
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(10))
            self.settle()
        }
        NotificationCenter.default.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { CrashCenter.shared.settle() }
        }
        let metrics = CrashMetrics()
        self.metrics = metrics
        MXMetricManager.shared.add(metrics)
        decide()
        CrashCore.log("app.start")
    }

    /// Asks, sends or does nothing for the waiting reports.
    func decide() {
        guard let backend else { return }
        switch backend.launchAction(setting) {
        case .ask:
            promptDue = true
        case .send:
            // By email that needs the mail app, so it asks instead.
            if endpoint.kind == .email {
                promptDue = true
            } else {
                let endpoint = endpoint
                Task.detached { _ = try? backend.sendAll(to: endpoint) }
            }
        case .nothing:
            if safeModeShown { promptDue = true }
        }
    }

    private func settle() {
        guard !settled, let backend else { return }
        settled = true
        Task.detached { backend.launchSettled() }
    }

    /// The prompt closed.
    func closePrompt() {
        try? backend?.markOffered()
        promptDue = false
        safeModeShown = false
    }

    /// MetricKit delivered diagnostics of earlier runs.
    nonisolated func received(_ crashes: [CaughtCrash]) {
        Task { @MainActor in
            guard let backend = self.backend, !crashes.isEmpty else { return }
            for crash in crashes { _ = try? backend.record(crash, previousRun: true) }
            if !self.promptDue { self.decide() }
        }
    }

    nonisolated static var nowMs: Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

    private static var context: CrashDeviceContext {
        var info = utsname()
        uname(&info)
        let model = withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        #if DEBUG
        let channel = "dev"
        #else
        let channel = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" ? "testflight" : "appstore"
        #endif
        let device = UIDevice.current
        return CrashDeviceContext(
            appVersion: AppInfo.version,
            channel: channel,
            osName: device.systemName,
            osVersion: device.systemVersion,
            deviceModel: model,
            memoryMB: ProcessInfo.processInfo.physicalMemory / (1024 * 1024)
        )
    }
}

/// MetricKit's crash and hang diagnostics, delivered on a later launch.
final class CrashMetrics: NSObject, MXMetricManagerSubscriber {
    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        var crashes: [CaughtCrash] = []
        for payload in payloads {
            let at = Int64(payload.timeStampEnd.timeIntervalSince1970 * 1000)
            for d in payload.crashDiagnostics ?? [] {
                let type = [d.exceptionType.map { "exception \($0)" }, d.signal.map { "signal \($0)" }]
                    .compactMap { $0 }.joined(separator: ", ")
                crashes.append(CaughtCrash(
                    kind: "metrickit", type: type.isEmpty ? "crash" : type, message: d.terminationReason ?? "",
                    frames: CallStackFrames.frames(fromJSON: d.callStackTree.jsonRepresentation()), createdMs: at, early: false
                ))
            }
            for d in payload.hangDiagnostics ?? [] {
                crashes.append(CaughtCrash(
                    kind: "metrickit", type: "hang", message: "\(Int(d.hangDuration.converted(to: .seconds).value)) s",
                    frames: CallStackFrames.frames(fromJSON: d.callStackTree.jsonRepresentation()), createdMs: at, early: false
                ))
            }
        }
        CrashCenter.shared.received(crashes)
    }
}

/// The handlers that write a file while the process dies. The signal
/// handler only calls `open`, `write` and `backtrace_symbols_fd` on buffers
/// made beforehand: nothing in it allocates.
enum CrashCapture {
    nonisolated(unsafe) private static var installed = false
    nonisolated(unsafe) private static var dir = URL(fileURLWithPath: "/")
    nonisolated(unsafe) private static var launchMs: Int64 = 0
    /// The file a signal writes, as a C string.
    nonisolated(unsafe) private static var signalPath: UnsafeMutablePointer<CChar>?
    /// The first lines of a signal's file, per signal number.
    nonisolated(unsafe) private static var headers = [UnsafeMutablePointer<CChar>?](repeating: nil, count: 32)
    /// Room for the frames of a signal, made beforehand.
    nonisolated(unsafe) private static var frameBuffer: UnsafeMutablePointer<UnsafeMutableRawPointer?>?
    nonisolated(unsafe) private static var previousException: (@convention(c) (NSException) -> Void)?

    static let signals: [(Int32, String)] = [
        (SIGABRT, "SIGABRT"), (SIGSEGV, "SIGSEGV"), (SIGBUS, "SIGBUS"),
        (SIGILL, "SIGILL"), (SIGTRAP, "SIGTRAP"), (SIGFPE, "SIGFPE"),
    ]

    static func install(dir: URL, launchMs: Int64) {
        guard !installed else { return }
        installed = true
        Self.dir = dir
        Self.launchMs = launchMs
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        frameBuffer = .allocate(capacity: 64)
        signalPath = strdup(dir.appending(path: "\(PendingCrashes.prefix)0-signal.txt").path(percentEncoded: false))
        for (number, name) in signals where number < 32 {
            // Created ms 0: the next launch takes the file's date.
            headers[Int(number)] = strdup("signal\n\(name)\n\n0\nstart=\(launchMs)\n")
            signal(number, crashSignalHandler)
        }
        previousException = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            let now = CrashCenter.nowMs
            PendingCrashes.write(CaughtCrash(
                kind: "swift-exception", type: exception.name.rawValue, message: exception.reason ?? "",
                frames: exception.callStackSymbols, createdMs: now, early: now - CrashCapture.launchMs < 10_000
            ), in: CrashCapture.dir)
            CrashCapture.previousException?(exception)
        }
    }

    fileprivate static func writeSignal(_ number: Int32) {
        guard let path = signalPath, let frames = frameBuffer, number >= 0, number < 32,
              let header = headers[Int(number)] else { return }
        let fd = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
        guard fd >= 0 else { return }
        _ = write(fd, header, strlen(header))
        let count = backtrace(frames, 64)
        backtrace_symbols_fd(frames, count, fd)
        close(fd)
    }
}

/// Writes the signal's file, then lets the system end the process as it
/// would have, so its own crash log is kept too.
private func crashSignalHandler(_ number: Int32) {
    CrashCapture.writeSignal(number)
    signal(number, SIG_DFL)
    raise(number)
}
