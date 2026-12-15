// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import UIKit
#if canImport(InksteadCore)
import InksteadCore
#endif

extension Error {
    /// The text to show for an error. The core's errors carry a readable
    /// detail, but their generated `localizedDescription` is the Swift value
    /// dump (`InksteadError.Sync(detail: ...)`).
    var userMessage: String {
        #if canImport(InksteadCore)
        if let error = self as? InksteadError {
            switch error {
            case .Io(let detail), .Format(let detail), .NewerVersion(let detail),
                 .NotFound(let detail), .InvalidArgument(let detail), .SecretsMissing(let detail),
                 .SecretsUnavailable(let detail), .InsecureTransport(let detail):
                return detail
            case .PdfPasswordRequired:
                return L10n.tr("Enter its password to open it. Ask the person who sent it if you don't have it.")
            case .PdfPasswordIncorrect:
                return L10n.tr("That password didn't work. Check caps lock and try again.")
            case .PdfOpenCancelled:
                return CocoaError(.userCancelled).localizedDescription
            case .ImportUndoUnavailable:
                return LumenImportStrings.tr("Undo is unavailable. Check that the library is open and unlocked.")
            case .Locked, .WrongPassword, .WeakPassword:
                return EncryptionFailure(error).message
            case .Sync(let detail):
                // The core prefixes sync failures with "sync: ".
                return detail.hasPrefix("sync: ") ? String(detail.dropFirst(6)) : detail
            }
        }
        #endif
        return localizedDescription
    }

    /// The core refused a plain http:// address outside the person's own
    /// network (#877). Decided on the error kind, never on its text.
    var needsHttps: Bool {
        #if canImport(InksteadCore)
        if let error = self as? InksteadError, case .InsecureTransport = error { return true }
        #endif
        if let error = self as? StubError, case .insecureTransport = error { return true }
        return false
    }

    /// Secret-free diagnostic details suitable for "Copy details" (Flow 13).
    var diagnosticDetails: String {
        ErrorDetails.format(message: userMessage, error: self)
    }
}

/// Formats and redacts diagnostic error details so "Copy details" never leaks secrets (ADR 0002).
enum ErrorDetails {
    private static let secretPatterns: [NSRegularExpression] = {
        let patterns = [
            // Authorization / Bearer / Basic headers
            #"(?i)(authorization\s*[:=]\s*)(bearer|basic)\s+[^\s,;]+"#,
            #"(?i)(bearer\s+)[A-Za-z0-9\-._~+/]+=*"#,
            // Key/value pairs in query strings or logs
            #"(?i)((?:password|passwd|secret|token|api[_-]?key|access[_-]?token|refresh[_-]?token|passphrase|key|k)\s*[:=]\s*)[^\s&;,\"]+"#,
            // age secret keys
            #"AGE-SECRET-KEY-[A-Z0-9]+"#,
        ]
        return patterns.compactMap { try? NSRegularExpression(pattern: $0) }
    }()

    /// Strips tokens, passwords, keys and Authorization headers from diagnostic text.
    static func redact(_ text: String) -> String {
        var result = text
        for regex in secretPatterns {
            let range = NSRange(result.startIndex..., in: result)
            if regex.numberOfCaptureGroups >= 1 {
                result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "$1[redacted]")
            } else {
                result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "[redacted]")
            }
        }
        return result
    }

    static func format(
        title: String? = nil,
        message: String,
        context: String? = nil,
        error: Error? = nil,
        timestamp: Date = Date()
    ) -> String {
        var lines: [String] = []
        if let title, !title.isEmpty {
            lines.append("Title: \(redact(title))")
        }
        lines.append("Message: \(redact(message))")
        if let context, !context.isEmpty {
            lines.append("Context: \(redact(context))")
        }
        if let error {
            let ns = error as NSError
            lines.append("Type: \(String(describing: type(of: error)))")
            lines.append("Domain: \(ns.domain) (\(ns.code))")
        }
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
        lines.append("App: Inkstead \(version) (\(build))")
        let iso = ISO8601DateFormatter()
        lines.append("Time: \(iso.string(from: timestamp))")
        return lines.joined(separator: "\n")
    }

    @MainActor
    @discardableResult
    static func copy(_ details: String, pasteboard: UIPasteboard = .general) -> String {
        let safe = redact(details)
        pasteboard.string = safe
        return safe
    }
}

/// One recorded failure that can be inspected in "View list" and retried with "Try these again" (Flow 13).
struct AppErrorEntry: Identifiable, Equatable {
    let id: UUID
    let title: String
    let message: String
    let details: String
    let occurredAt: Date
    let retry: (@MainActor () -> Void)?

    var canRetry: Bool { retry != nil }

    init(
        id: UUID = UUID(),
        title: String,
        message: String,
        details: String,
        occurredAt: Date = Date(),
        retry: (@MainActor () -> Void)? = nil
    ) {
        self.id = id
        self.title = title
        self.message = message
        self.details = ErrorDetails.redact(details)
        self.occurredAt = occurredAt
        self.retry = retry
    }

    static func == (lhs: AppErrorEntry, rhs: AppErrorEntry) -> Bool {
        lhs.id == rhs.id && lhs.title == rhs.title && lhs.message == rhs.message && lhs.details == rhs.details
    }
}

/// Collects concurrent or sequential failures so multiple errors merge into one banner
/// offering "View list" and "Try these again" (Flow 13).
@MainActor
@Observable
final class AppErrorQueue {
    static let shared = AppErrorQueue()

    private(set) var entries: [AppErrorEntry] = []
    var showsList = false

    var count: Int { entries.count }
    var hasMany: Bool { entries.count > 1 }
    var hasRetryable: Bool { entries.contains(where: \.canRetry) }

    @discardableResult
    func record(
        title: String = L10n.tr("Something went wrong"),
        message: String,
        context: String? = nil,
        error: Error? = nil,
        retry: (@MainActor () -> Void)? = nil
    ) -> AppErrorEntry {
        let details = ErrorDetails.format(title: title, message: message, context: context, error: error)
        let entry = AppErrorEntry(title: title, message: message, details: details, retry: retry)
        entries.append(entry)
        return entry
    }

    func dismiss(_ id: UUID) {
        entries.removeAll { $0.id == id }
        if entries.isEmpty { showsList = false }
    }

    func dismissAll() {
        entries.removeAll()
        showsList = false
    }

    /// Runs the stored retry action for a single error and removes it from the queue.
    @discardableResult
    func retry(_ id: UUID) -> Bool {
        guard let index = entries.firstIndex(where: { $0.id == id }),
              let action = entries[index].retry else { return false }
        entries.remove(at: index)
        if entries.isEmpty { showsList = false }
        action()
        return true
    }

    /// Runs every stored retry action ("Try these again") and clears retried entries.
    @discardableResult
    func retryAll() -> Int {
        let retryable = entries.filter(\.canRetry)
        guard !retryable.isEmpty else { return 0 }
        let retryIDs = Set(retryable.map(\.id))
        entries.removeAll { retryIDs.contains($0.id) }
        if entries.isEmpty { showsList = false }
        for entry in retryable {
            entry.retry?()
        }
        return retryable.count
    }

    @discardableResult
    func copyDetails(for entry: AppErrorEntry, pasteboard: UIPasteboard = .general) -> String {
        ErrorDetails.copy(entry.details, pasteboard: pasteboard)
    }

    @discardableResult
    func copyAllDetails(pasteboard: UIPasteboard = .general) -> String {
        let joined = entries.map(\.details).joined(separator: "\n---\n")
        return ErrorDetails.copy(joined, pasteboard: pasteboard)
    }
}
