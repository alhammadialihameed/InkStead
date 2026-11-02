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

    /// A DSN for a custom server (`https://key@host/project`); an address,
    /// or none, by email.
    var isValid: Bool {
        let a = address.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .inkstead: return true
        case .email: return a.isEmpty || a.contains("@")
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

/// A crash the app caught or found, before the core cleaned it.
struct CaughtCrash: Equatable {
    /// `swift-exception`, `signal`, `metrickit`.
    var kind: String
    var type: String
    var message: String
    var frames: [String]
    var createdMs: Int64
    var early: Bool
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

/// A crash caught while the process dies, as a small file in the crash
/// folder (`pending-<ms>.txt`), until the next launch hands it to the core,
/// which cleans it. Lines: kind, type, message, created ms (0: take the
/// file's date), early (`1`, `0`, or `start=<launch ms>`), then one frame
/// per line.
enum PendingCrashes {
    static let maxFrames = 120
    static let prefix = "pending-"

    static func encode(_ crash: CaughtCrash) -> String {
        func line(_ s: String) -> String { s.replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ") }
        var lines = [line(crash.kind), line(crash.type), line(String(crash.message.prefix(2_000))), String(crash.createdMs), crash.early ? "1" : "0"]
        lines += crash.frames.prefix(maxFrames).map { line(String($0.prefix(500))) }
        return lines.joined(separator: "\n") + "\n"
    }

    /// `fileMs`: when the file was written, for a signal's file, which has
    /// no clock of its own.
    static func decode(_ text: String, fileMs: Int64 = 0) -> CaughtCrash? {
        let lines = text.components(separatedBy: "\n")
        guard lines.count >= 5, var created = Int64(lines[3]) else { return nil }
        if created == 0 { created = fileMs }
        let early: Bool
        if lines[4].hasPrefix("start="), let start = Int64(lines[4].dropFirst(6)) {
            early = created >= start && created - start < 10_000
        } else {
            early = lines[4] == "1"
        }
        return CaughtCrash(
            kind: lines[0], type: lines[1], message: lines[2],
            frames: lines.dropFirst(5).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
            createdMs: created, early: early
        )
    }

    static func write(_ crash: CaughtCrash, in dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? encode(crash).write(to: dir.appending(path: "\(prefix)\(crash.createdMs).txt"), atomically: false, encoding: .utf8)
    }

    /// The waiting files, oldest first; each goes once `take` returns true.
    static func drain(_ dir: URL, take: (CaughtCrash) -> Bool) {
        let fm = FileManager.default
        let files = ((try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.pathExtension == "txt" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for file in files {
            let date = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
            let crash = (try? String(contentsOf: file, encoding: .utf8)).flatMap { decode($0, fileMs: Int64(date.timeIntervalSince1970 * 1000)) }
            if crash == nil || take(crash!) { try? fm.removeItem(at: file) }
        }
    }
}

/// MetricKit's call stack tree (`MXCallStackTree.jsonRepresentation()`) as
/// frames: the thread the crash is attributed to, newest frame first.
enum CallStackFrames {
    static func frames(fromJSON data: Data) -> [String] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let stacks = root["callStacks"] as? [[String: Any]] else { return [] }
        let stack = stacks.first { ($0["threadAttributed"] as? Bool) == true } ?? stacks.first
        var out: [String] = []
        var frame = (stack?["callStackRootFrames"] as? [[String: Any]])?.first
        while let f = frame, out.count < PendingCrashes.maxFrames {
            let binary = f["binaryName"] as? String ?? "?"
            let address = (f["address"] as? NSNumber)?.uint64Value ?? 0
            let offset = (f["offsetIntoBinaryTextSegment"] as? NSNumber)?.uint64Value ?? 0
            out.append("\(out.count) \(binary) 0x\(String(address, radix: 16)) + \(offset)")
            frame = (f["subFrames"] as? [[String: Any]])?.first
        }
        return out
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
