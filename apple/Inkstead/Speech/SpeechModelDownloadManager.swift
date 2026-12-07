// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

/// Detects out-of-space / low-storage failures from Foundation, POSIX, or Rust core errors.
enum ModelStorageError {
    static func isStorageFailure(_ error: Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain, nsError.code == NSFileWriteOutOfSpaceError {
            return true
        }
        if nsError.domain == NSPOSIXErrorDomain, nsError.code == Int(ENOSPC) {
            return true
        }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? Error, isStorageFailure(underlying) {
            return true
        }
        return isStorageFailure(message: "\(error) \(error.localizedDescription)")
    }

    static func isStorageFailure(message: String) -> Bool {
        let lower = message.lowercased()
        let markers = [
            "no space left",
            "not enough space",
            "out of space",
            "insufficient storage",
            "storage is full",
            "storage full",
            "disk full",
            "enospc",
            "free up space",
            "device is full",
        ]
        return markers.contains { lower.contains($0) }
    }
}

/// Lifecycle phase of a pausable model download.
enum SpeechDownloadPhase: String, Equatable {
    case downloading
    case paused
    case verifying
    case failed
    case completed
}

/// Kind of model managed by `SpeechModelDownloadManager`.
enum SpeechDownloadKind: String, Equatable {
    case speech
    case speaker
    case math
}

/// State of one model download, including progress and optional `URLSessionDownloadTask` resume data.
struct SpeechDownloadRecord: Equatable, Identifiable {
    let id: String
    var kind: SpeechDownloadKind
    var bytes: UInt64
    var total: UInt64
    var phase: SpeechDownloadPhase
    var resumeData: Data?
    var errorMessage: String?
    var isStorageError: Bool = false

    var isPaused: Bool { phase == .paused }
    var isActive: Bool { phase == .downloading || phase == .verifying }
    var progress: Double {
        guard total > 0 else { return 0 }
        return min(1, max(0, Double(bytes) / Double(total)))
    }
}

/// Manages pausable/resumable downloads for speech, speaker, and math models.
/// Supports both `URLSessionDownloadTask` resume-data pauses and core-backed partial-file resume.
@MainActor
@Observable
final class SpeechModelDownloadManager {
    static let shared = SpeechModelDownloadManager()

    private(set) var records: [String: SpeechDownloadRecord] = [:]

    /// IDs explicitly paused by the user so cancellation errors from stopping the in-flight task
    /// transition cleanly to `.paused` instead of surfacing as errors.
    @ObservationIgnored private var userPausedIDs: Set<String> = []
    @ObservationIgnored private var userStoppedIDs: Set<String> = []
    @ObservationIgnored private var activeURLTasks: [String: URLSessionDownloadTask] = [:]
    @ObservationIgnored private var activeCoreTasks: [String: Task<Void, Never>] = [:]

    init() {}

    var hasActiveDownloads: Bool {
        records.values.contains { $0.isActive }
    }

    func record(for id: String) -> SpeechDownloadRecord? {
        records[id]
    }

    // MARK: - Core-backed model downloads (Whisper / speaker / math)

    func startCoreDownload(
        id: String,
        kind: SpeechDownloadKind,
        totalBytes: UInt64,
        library: SpeechLibraryBackend,
        ramMb: UInt64,
        onComplete: @escaping @MainActor (Result<Void, Error>) -> Void
    ) {
        if let existing = records[id], existing.isActive { return }
        userPausedIDs.remove(id)
        userStoppedIDs.remove(id)

        let priorBytes = records[id]?.bytes ?? 0
        records[id] = SpeechDownloadRecord(
            id: id,
            kind: kind,
            bytes: priorBytes,
            total: max(totalBytes, records[id]?.total ?? 0),
            phase: .downloading,
            resumeData: records[id]?.resumeData
        )

        activeCoreTasks[id]?.cancel()
        activeCoreTasks[id] = Task { [weak self] in
            let result = await Task.detached(priority: .utility) {
                Result(catching: {
                    switch kind {
                    case .speech:
                        try library.downloadSpeechModel(id: id, ramMb: ramMb, baseURL: nil)
                    case .speaker:
                        try library.downloadSpeakerModel(id: id, baseURL: nil)
                    case .math:
                        try library.downloadMathModel(id: id, baseURL: nil)
                    }
                })
            }.value
            guard let self else { return }
            self.activeCoreTasks[id] = nil

            if self.userPausedIDs.contains(id) {
                if var rec = self.records[id] {
                    rec.phase = .paused
                    self.records[id] = rec
                }
                return
            }
            if self.userStoppedIDs.contains(id) {
                self.userStoppedIDs.remove(id)
                self.records[id] = nil
                return
            }

            switch result {
            case .success:
                self.records[id] = nil
                onComplete(.success(()))
            case .failure(let error):
                let storage = ModelStorageError.isStorageFailure(error)
                self.records[id] = SpeechDownloadRecord(
                    id: id,
                    kind: kind,
                    bytes: self.records[id]?.bytes ?? 0,
                    total: max(totalBytes, self.records[id]?.total ?? 0),
                    phase: .failed,
                    errorMessage: error.userMessage,
                    isStorageError: storage
                )
                onComplete(.failure(error))
            }
        }
    }

    /// Pauses an active download, keeping progress and resume state so it can be resumed later.
    func pause(id: String, library: SpeechLibraryBackend?) {
        guard var current = records[id], current.isActive else { return }
        userPausedIDs.insert(id)
        current.phase = .paused
        records[id] = current

        if let task = activeURLTasks.removeValue(forKey: id) {
            task.cancel { [weak self] resumeData in
                Task { @MainActor [weak self] in
                    guard let self, var rec = self.records[id] else { return }
                    rec.resumeData = resumeData
                    rec.phase = .paused
                    self.records[id] = rec
                }
            }
        }
        library?.stopSpeechModelDownload(id: id)
    }

    /// Resumes a paused core-backed download from its partial file on disk.
    func resume(
        id: String,
        library: SpeechLibraryBackend,
        ramMb: UInt64,
        onComplete: @escaping @MainActor (Result<Void, Error>) -> Void
    ) {
        guard let current = records[id], current.isPaused || current.phase == .failed else { return }
        startCoreDownload(
            id: id,
            kind: current.kind,
            totalBytes: current.total,
            library: library,
            ramMb: ramMb,
            onComplete: onComplete
        )
    }

    /// Stops and removes a download (active, paused, or failed).
    func stop(id: String, library: SpeechLibraryBackend?) {
        userPausedIDs.remove(id)
        userStoppedIDs.insert(id)
        activeURLTasks.removeValue(forKey: id)?.cancel()
        activeCoreTasks.removeValue(forKey: id)?.cancel()
        library?.stopSpeechModelDownload(id: id)
        records[id] = nil
    }

    /// Updates byte counts for active core-backed downloads without clobbering paused records.
    func poll(library: SpeechLibraryBackend) {
        for (id, current) in records where current.isActive {
            guard let state = library.speechModelDownload(id: id) else { continue }
            var updated = current
            updated.bytes = max(current.bytes, state.bytes)
            if state.total > 0 { updated.total = state.total }
            if state.state == .verifying { updated.phase = .verifying }
            records[id] = updated
        }
    }

    // MARK: - Resumable URLSessionDownloadTask support

    /// Starts or resumes a direct `URLSessionDownloadTask` with real `resumeData` support.
    func startURLDownload(
        id: String,
        kind: SpeechDownloadKind = .speech,
        url: URL,
        totalBytes: UInt64 = 0,
        session: URLSession = .shared,
        onFinish: @escaping @MainActor (Result<URL, Error>) -> Void
    ) {
        userPausedIDs.remove(id)
        userStoppedIDs.remove(id)
        let prior = records[id]
        records[id] = SpeechDownloadRecord(
            id: id,
            kind: kind,
            bytes: prior?.bytes ?? 0,
            total: max(totalBytes, prior?.total ?? 0),
            phase: .downloading,
            resumeData: prior?.resumeData
        )

        let handler: @Sendable (URL?, URLResponse?, Error?) -> Void = { [weak self] location, response, error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.activeURLTasks[id] = nil
                if self.userPausedIDs.contains(id) {
                    if var rec = self.records[id] {
                        rec.phase = .paused
                        if let nsError = error as NSError?,
                           let data = nsError.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                            rec.resumeData = data
                        }
                        self.records[id] = rec
                    }
                    return
                }
                if self.userStoppedIDs.contains(id) {
                    self.userStoppedIDs.remove(id)
                    self.records[id] = nil
                    return
                }
                if let error {
                    let storage = ModelStorageError.isStorageFailure(error)
                    self.records[id] = SpeechDownloadRecord(
                        id: id,
                        kind: kind,
                        bytes: self.records[id]?.bytes ?? 0,
                        total: max(totalBytes, UInt64(max(0, response?.expectedContentLength ?? 0))),
                        phase: .failed,
                        resumeData: (error as NSError).userInfo[NSURLSessionDownloadTaskResumeData] as? Data,
                        errorMessage: error.userMessage,
                        isStorageError: storage
                    )
                    onFinish(.failure(error))
                } else if let location {
                    self.records[id] = nil
                    onFinish(.success(location))
                }
            }
        }

        let task: URLSessionDownloadTask
        if let resumeData = prior?.resumeData, !resumeData.isEmpty {
            task = session.downloadTask(withResumeData: resumeData, completionHandler: handler)
        } else {
            task = session.downloadTask(with: url, completionHandler: handler)
        }
        activeURLTasks[id] = task
        task.resume()
    }

    /// Updates simulated/test progress or pauses with explicit resume data (useful for deterministic testing).
    func setRecordForTesting(_ record: SpeechDownloadRecord?) {
        if let record {
            records[record.id] = record
        }
    }

    func reset() {
        for task in activeURLTasks.values { task.cancel() }
        for task in activeCoreTasks.values { task.cancel() }
        activeURLTasks.removeAll()
        activeCoreTasks.removeAll()
        userPausedIDs.removeAll()
        userStoppedIDs.removeAll()
        records.removeAll()
    }
}
