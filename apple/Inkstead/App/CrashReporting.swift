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
        get { CrashSetting.parse(ProtectedSettings.string(CrashSetting.key, in: defaults)) }
        set { defaults.set(newValue.rawValue, forKey: CrashSetting.key) }
    }

    var endpoint: CrashEndpoint {
        get { CrashEndpoint.parse(ProtectedSettings.string(CrashEndpoint.key, in: defaults)) }
        set { defaults.set(newValue.value, forKey: CrashEndpoint.key) }
    }

    /// First thing at launch, before the library opens.
    func start() {
        // Test runs start and stop the unit tests' host within seconds: not crashes, and never safe mode.
        guard !TestSwitches.hostsUnitTests else { return }
        let now = Self.nowMs
        #if DEBUG
        // UI tests (SafeModeUITests): start from an empty crash folder.
        if ProcessInfo.processInfo.arguments.contains("-crash.reset") {
            try? FileManager.default.removeItem(at: Self.folder)
        }
        #endif
        CrashCapture.install(dir: Self.folder, launchMs: now)
        guard let backend = CrashCore.install(dir: Self.folder, context: Self.context, nowMs: now) else { return }
        self.backend = backend
        PendingCrashes.drain(Self.folder) { crash in (try? backend.record(crash, previousRun: true)) != nil }
        // The widget extension's crashes, from the app group.
        if let shared = SharedCrashes.folder {
            PendingCrashes.drain(shared) { crash in (try? backend.record(crash, previousRun: true)) != nil }
        }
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
        #if DEBUG
        // UI tests (SafeModeUITests): an early crash, a second after the
        // launch began, through the same signal handler as a real one.
        if ProcessInfo.processInfo.arguments.contains("-crash.injectAtLaunch") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                fatalError("injected early crash (UI test)")
            }
        }
        #endif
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
