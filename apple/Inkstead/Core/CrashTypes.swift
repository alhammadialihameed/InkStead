// SPDX-License-Identifier: GPL-3.0-or-later

// Crash reporting without tracking (PLT-14, M9). The core keeps the reports,
// cleans every text in them and sends them (CoreAdapter+Crash.swift). Without
// the core, crashes are still caught and kept as files, and offered once a
// core that can clean them is linked.

import Foundation

/// `privacy.crashReports`: whether a report is sent.
enum CrashSetting: String, CaseIterable, Identifiable {
    case never
    /// Ask on the next launch: the default.
    case ask
    case always

    static let key = "privacy.crashReports"

    var id: String { rawValue }

    /// Anything unknown is "ask", so a damaged value never sends on its own.
    static func parse(_ value: String?) -> CrashSetting {
        CrashSetting(rawValue: value?.trimmingCharacters(in: .whitespaces) ?? "") ?? .ask
    }

    var title: String {
        switch self {
        case .never: CL.tr("Never send")
        case .ask: CL.tr("Ask each time")
        case .always: CL.tr("Always send")
        }
    }
}

/// `privacy.crashReports.endpoint`: where a report goes.
struct CrashEndpoint: Equatable {
    enum Kind: String, CaseIterable, Identifiable {
        case inkstead, email, custom
        var id: String { rawValue }

        var title: String {
            switch self {
            case .inkstead: CL.tr("Inkstead crash server")
            case .email: CL.tr("Email")
            case .custom: CL.tr("My own server (GlitchTip or Sentry)")
            }
        }
    }

    var kind: Kind = .inkstead
    /// The email address or the DSN.
    var address = ""

    static let key = "privacy.crashReports.endpoint"

    /// Stored as `inkstead`, `mailto:<address>` or the DSN, as in the core.
    static func parse(_ value: String?) -> CrashEndpoint {
        let v = value?.trimmingCharacters(in: .whitespaces) ?? ""
        if v.hasPrefix("mailto:") {
            return CrashEndpoint(kind: .email, address: String(v.dropFirst(7)).trimmingCharacters(in: .whitespaces))
        }
        if v == "email" { return CrashEndpoint(kind: .email) }
        if v.hasPrefix("https://") || v.hasPrefix("http://") { return CrashEndpoint(kind: .custom, address: v) }
        return CrashEndpoint()
    }

    var value: String {
        let a = address.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .inkstead: return "inkstead"
        case .email: return "mailto:\(a)"
        case .custom: return a
        }
    }

    /// Whether the endpoint has a valid destination: a DSN for a custom
    /// server (`https://key@host/project`), an explicit email address, or
    /// the build's `INKSTEAD_CRASH_EMAIL` when the core reports one.
    var isValid: Bool {
        isValid(using: CrashCore.endpointValid)
    }

    func isValid(using validator: (CrashEndpoint) -> Bool?) -> Bool {
        if let valid = validator(self) { return valid }
        return fallbackIsValid
    }

    var fallbackIsValid: Bool {
        let a = address.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .inkstead: return true
        case .email: return a.contains("@")
        case .custom:
            return a.range(of: #"^https?://[^@/\s]+@[^/\s]+(/[^\s]*)?/[A-Za-z0-9]+/?$"#, options: .regularExpression) != nil
        }
    }
}

/// A report in the list; `id` is local only and never sent.
struct CrashSummary: Identifiable, Equatable {
    let id: String
    let createdMs: Int64
    let kind: String
    let title: String
    let early: Bool
}

/// A report as an email, for the mail app.
struct CrashMail: Equatable {
    let to: String
    let subject: String
    let body: String
    let mailtoURL: String
}

enum CrashLaunchAction: Equatable {
    case nothing
    /// Show the prompt.
    case ask
    /// "Always": send them.
    case send
}

/// The crash folder of the core. Sending is network: call it off the main
/// thread.
protocol CrashBackend: AnyObject {
    func record(_ crash: CaughtCrash, previousRun: Bool) throws -> String
    /// Newest first.
    func reports() -> [CrashSummary]
    /// Exactly what would be sent.
    func view(_ id: String) throws -> String
    func delete(_ id: String) throws
    func deleteAll() throws
    func markOffered() throws
    func launchAction(_ setting: CrashSetting) -> CrashLaunchAction
    /// Throws when it couldn't go; the report then stays.
    func send(_ id: String, to endpoint: CrashEndpoint) throws
    func sendAll(to endpoint: CrashEndpoint) throws -> Int
    func email(_ id: String, to endpoint: CrashEndpoint) throws -> CrashMail
    /// Right after recording the last run's crashes.
    func launchBegin(nowMs: Int64) -> (safeMode: Bool, earlyCrashes: Int)
    /// After 10 seconds, or when the app leaves the screen sooner.
    func launchSettled()
}

/// What the app tells the core about itself.
struct CrashDeviceContext: Equatable {
    var appVersion: String
    /// `appstore`, `testflight`, `dev`.
    var channel: String
    var osName: String
    var osVersion: String
    var deviceModel: String
    var memoryMB: UInt64
}

/// The prompt's answers: the setting to store and whether to send now.
enum CrashPromptRules {
    /// "Always send from now on" only counts with Send; Not now sends
    /// nothing and leaves the setting.
    static func answer(current: CrashSetting, send: Bool, alwaysTicked: Bool) -> (setting: CrashSetting, send: Bool) {
        send && alwaysTicked ? (.always, true) : (current, send)
    }
}

/// Safe mode (PLT-14): after two launches in a row that didn't live 10
/// seconds. Set once at launch, before the library opens; read by tab
/// restore, the AI and sync.
enum SafeMode {
    nonisolated(unsafe) static var active = false
}

/// MetricKit's call stack tree (`MXCallStackTree.jsonRepresentation()`) as
/// frames: the thread the crash is attributed to, newest frame first.
enum CallStackFrames {
    static func frames(fromJSON data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let stacks = root["callStacks"] as? [[String: Any]] else { return [] }
        let stack = stacks.first { ($0["threadAttributed"] as? Bool) == true } ?? stacks.first
        var out: [String] = []
        var images: [String] = []
        var frame = (stack?["callStackRootFrames"] as? [[String: Any]])?.first
        while let f = frame, out.count < PendingCrashes.maxFrames {
            let binary = f["binaryName"] as? String ?? "?"
            let address = (f["address"] as? NSNumber)?.uint64Value ?? 0
            let offset = (f["offsetIntoBinaryTextSegment"] as? NSNumber)?.uint64Value ?? 0
            out.append("\(out.count) \(binary) 0x\(String(address, radix: 16)) + \(offset)")
            // The binary's UUID and where its text started: the image the
            // server needs for the address (debug_meta; size unknown here).
            if let uuid = f["binaryUUID"] as? String, address >= offset {
                let line = "image type=macho debug_id=\(uuid) addr=0x\(String(address - offset, radix: 16)) size=0x0 file=\(binary)"
                if !images.contains(line) { images.append(line) }
            }
            frame = (f["subFrames"] as? [[String: Any]])?.first
        }
        return out + images
    }
}

/// Strings of crash reporting. They live in Resources/Crash.xcstrings (en,
/// nl, ar) and follow the in-app language like `L10n`.
enum CL {
    static let table = "Crash"

    static func tr(_ key: String.LocalizationValue) -> String {
        let settings = AppSettings.shared
        return String(localized: key, table: table, bundle: settings.stringsBundle, locale: settings.locale)
    }
}
