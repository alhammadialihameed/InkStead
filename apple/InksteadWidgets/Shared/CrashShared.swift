// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation

// Crash capture (PLT-14), compiled into both the app and the widget
// extension. Each process writes what kills it as a small file; the app's
// next launch hands the files to the core, which cleans and keeps them. The
// widget extension has no core and no folder of the app's own, so it writes
// into the app group's caches (`SharedCrashes.folder`), which the app reads
// as well. Caches: not backed up.

enum SharedCrashes {
    /// `<app group>/Library/Caches/crash-reports/`; nil when the build has
    /// no app group.
    static var folder: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: CaptureShared.appGroup)?
            .appending(path: "Library/Caches/crash-reports", directoryHint: .isDirectory)
    }
}

/// A crash the app caught or found, before the core cleaned it.
struct CaughtCrash: Equatable {
    /// `swift-exception`, `signal`, `metrickit`; from the widget extension
    /// `widgets:swift-exception` or `widgets:signal`.
    var kind: String
    var type: String
    var message: String
    var frames: [String]
    var createdMs: Int64
    var early: Bool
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
            // start=0: the widget extension, never early.
            early = start > 0 && created >= start && created - start < 10_000
        } else {
            early = lines[4] == "1"
        }
        // backtrace_symbols_fd can leave stray bytes after a very long
        // symbol (SwiftUI's): control characters and broken UTF-8 go.
        func clean(_ s: String) -> String {
            String(s.unicodeScalars.filter { $0.value >= 0x20 && $0 != "\u{FFFD}" && $0 != "\u{7F}" }.map(Character.init))
        }
        return CaughtCrash(
            kind: lines[0], type: lines[1], message: lines[2],
            frames: lines.dropFirst(5).map(clean).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty },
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
            // Read leniently: a file a signal wrote need not be valid UTF-8.
            let crash = (try? Data(contentsOf: file)).flatMap {
                decode(String(decoding: $0, as: UTF8.self), fileMs: Int64(date.timeIntervalSince1970 * 1000))
            }
            if crash == nil || take(crash!) { try? fm.removeItem(at: file) }
        }
    }
}

/// The handlers that write a file while the process dies. The signal
/// handler only calls `open`, `write` and `backtrace_symbols_fd` on buffers
/// made beforehand: nothing in it allocates.
enum CrashCapture {
    nonisolated(unsafe) private static var installed = false
    nonisolated(unsafe) private static var dir = URL(fileURLWithPath: "/")
    nonisolated(unsafe) private static var launchMs: Int64 = 0
    nonisolated(unsafe) private static var kindPrefix = ""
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

    /// `process`: empty for the app; `widgets` for the widget extension,
    /// whose crashes are never early (they say nothing about the app's
    /// launch, so they don't count towards safe mode).
    static func install(dir: URL, launchMs: Int64, process: String = "") {
        guard !installed else { return }
        installed = true
        Self.dir = dir
        Self.launchMs = process.isEmpty ? launchMs : 0
        kindPrefix = process.isEmpty ? "" : "\(process):"
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        frameBuffer = .allocate(capacity: 64)
        signalPath = strdup(dir.appending(path: "\(PendingCrashes.prefix)0-signal.txt").path(percentEncoded: false))
        for (number, name) in signals where number < 32 {
            // Created ms 0: the next launch takes the file's date.
            headers[Int(number)] = strdup("\(kindPrefix)signal\n\(name)\n\n0\nstart=\(Self.launchMs)\n")
            signal(number, crashSignalHandler)
        }
        previousException = NSGetUncaughtExceptionHandler()
        NSSetUncaughtExceptionHandler { exception in
            let now = Int64(Date().timeIntervalSince1970 * 1000)
            PendingCrashes.write(CaughtCrash(
                kind: "\(CrashCapture.kindPrefix)swift-exception", type: exception.name.rawValue, message: exception.reason ?? "",
                frames: exception.callStackSymbols, createdMs: now,
                early: CrashCapture.launchMs > 0 && now - CrashCapture.launchMs < 10_000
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
