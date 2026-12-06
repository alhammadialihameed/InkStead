// SPDX-License-Identifier: GPL-3.0-or-later

// The core's crash reports (M9, PLT-14), adapted to CrashTypes.swift.
// Compiled only when the core framework is linked; without it CrashCore
// has no backend and crashes wait as files.

import Foundation
#if canImport(InksteadCore)
import InksteadCore
#endif

/// The crash side of the core.
enum CrashCore {
    /// Starts crash reporting for this run; `dir` is `<caches>/crash-reports`.
    static func install(dir: URL, context: CrashDeviceContext, nowMs: Int64) -> CrashBackend? {
        #if canImport(InksteadCore)
        let ffi = CrashContext(
            appVersion: context.appVersion, channel: context.channel, osName: context.osName,
            osVersion: context.osVersion, deviceModel: context.deviceModel, memoryMb: context.memoryMB
        )
        guard let reports = try? installCrashReporting(dir: dir.path(percentEncoded: false), context: ffi, nowMs: nowMs) else { return nil }
        return CoreCrashBackend(reports)
        #else
        return nil
        #endif
    }

    /// A line in this run's crash log: an event name and maybe an error
    /// code, no other text.
    static func log(_ event: String, code: String? = nil) {
        #if canImport(InksteadCore)
        crashLog(event: event, code: code)
        #endif
    }

    /// Whether this build has the Inkstead crash server built in.
    static var hasBuiltInServer: Bool {
        #if canImport(InksteadCore)
        crashHasBuiltInServer()
        #else
        false
        #endif
    }

    /// Whether the endpoint has a valid destination according to the core
    /// (including any build-configured `INKSTEAD_CRASH_EMAIL`), or `nil`
    /// when the core is not linked.
    static func endpointValid(_ endpoint: CrashEndpoint) -> Bool? {
        #if canImport(InksteadCore)
        crashEndpointValid(endpoint: endpoint.ffi)
        #else
        nil
        #endif
    }

    static var canPanic: Bool { CoreBridge.isLinked }

    /// A deliberate panic in the core, for the developer row.
    static func testPanic() {
        #if canImport(InksteadCore)
        crashTestPanic()
        #endif
    }
}

#if canImport(InksteadCore)
private extension CrashEndpoint {
    var ffi: InksteadCore.CrashEndpoint {
        let kind: CrashEndpointKind = switch self.kind {
        case .inkstead: .inkstead
        case .email: .email
        case .custom: .custom
        }
        return InksteadCore.CrashEndpoint(kind: kind, address: address)
    }
}

final class CoreCrashBackend: CrashBackend {
    private let core: CrashReports

    init(_ reports: CrashReports) {
        core = reports
    }

    func record(_ crash: CaughtCrash, previousRun: Bool) throws -> String {
        try core.record(
            kind: crash.kind, errorType: crash.type, message: crash.message, frames: crash.frames,
            createdMs: crash.createdMs, previousRun: previousRun, early: crash.early
        )
    }

    func reports() -> [CrashSummary] {
        core.reports().map { CrashSummary(id: $0.id, createdMs: $0.createdMs, kind: $0.kind, title: $0.title, early: $0.early) }
    }

    func view(_ id: String) throws -> String {
        try core.view(id: id)
    }

    func delete(_ id: String) throws {
        try core.delete(id: id)
    }

    func deleteAll() throws {
        try core.deleteAll()
    }

    func markOffered() throws {
        try core.markOffered()
    }

    func launchAction(_ setting: CrashSetting) -> CrashLaunchAction {
        let ffi: InksteadCore.CrashSetting = switch setting {
        case .never: .never
        case .ask: .ask
        case .always: .always
        }
        return switch core.launchAction(setting: ffi) {
        case .nothing: .nothing
        case .ask: .ask
        case .send: .send
        }
    }

    func send(_ id: String, to endpoint: CrashEndpoint) throws {
        try core.send(id: id, endpoint: endpoint.ffi)
    }

    func sendAll(to endpoint: CrashEndpoint) throws -> Int {
        Int(try core.sendAll(endpoint: endpoint.ffi))
    }

    func email(_ id: String, to endpoint: CrashEndpoint) throws -> CrashMail {
        let mail = try core.email(id: id, endpoint: endpoint.ffi)
        return CrashMail(to: mail.to, subject: mail.subject, body: mail.body, mailtoURL: mail.mailtoUrl)
    }

    func launchBegin(nowMs: Int64) -> (safeMode: Bool, earlyCrashes: Int) {
        let launch = core.launchBegin(nowMs: nowMs)
        return (launch.safeMode, Int(launch.earlyCrashes))
    }

    func launchSettled() {
        core.launchSettled()
    }
}
#endif
