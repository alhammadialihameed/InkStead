// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The audio part of the stub core (M5): one recording at a time on a wall
// clock, recordings per notebook in memory, the ADTS chunk kept as the audio
// file in the temporary folder. The stub does not stamp ink, so taps and
// replay find nothing; the real core does all of that.

final class StubAudioState {
    struct Running {
        var id: String
        var notebookID: String
        var title: String
        var chunkPath: String
        var started: Date
        var events: [InkRecordingEvent]
        var elapsedBefore: UInt64 = 0
        var resumedAt: Date?

        var elapsedMs: UInt64 {
            elapsedBefore + (resumedAt.map { UInt64(max(0, Date().timeIntervalSince($0)) * 1000) } ?? 0)
        }
    }

    var running: Running?
    var recordings: [String: [InkRecording]] = [:]
    var files: [String: String] = [:]
    var replay: [String: InkReplaySettings] = [:]
    var positions: [String: UInt64] = [:]

    static let shared = StubAudioState()

    static var folder: URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("StubAudio", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}

private func rfc3339(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: date)
}

extension StubLibraryBackend: AudioLibraryBackend {
    private var audio: StubAudioState { .shared }

    private func status(_ r: StubAudioState.Running) -> InkRecordingStatus {
        InkRecordingStatus(
            id: r.id, notebookID: r.notebookID, title: r.title, elapsedMs: r.elapsedMs, paused: r.resumedAt == nil,
            chunk: 0, chunkPath: r.chunkPath
        )
    }

    private func requireRunning() throws -> StubAudioState.Running {
        guard let running = audio.running else { throw StubError.invalid("not recording") }
        return running
    }

    func startRecording(notebookID: String, title: String, bitrate: UInt32, pageID: String?) throws -> InkRecordingStart {
        try locked {
            guard audio.running == nil else { throw StubError.invalid("already recording") }
            let id = "r_" + newID("x").dropFirst(2)
            let path = StubAudioState.folder.appendingPathComponent("\(id).000.aac.part").path
            FileManager.default.createFile(atPath: path, contents: nil)
            var events: [InkRecordingEvent] = []
            if let pageID { events.append(InkRecordingEvent(atMs: 0, kind: "page", detail: pageID)) }
            audio.running = .init(
                id: id, notebookID: notebookID, title: title, chunkPath: path, started: Date(), events: events,
                resumedAt: Date()
            )
            return InkRecordingStart(id: id, chunkPath: path, chunkMs: 30 * 60 * 1000)
        }
    }

    func pauseRecording() throws -> InkRecordingStatus {
        try locked {
            var r = try requireRunning()
            r.elapsedBefore = r.elapsedMs
            r.resumedAt = nil
            audio.running = r
            return status(r)
        }
    }

    func resumeRecording() throws -> InkRecordingStatus {
        try locked {
            var r = try requireRunning()
            if r.resumedAt == nil { r.resumedAt = Date() }
            audio.running = r
            return status(r)
        }
    }

    func recordingStatus() -> InkRecordingStatus? {
        locked { audio.running.map(status) }
    }

    private func addEvent(kind: String, detail: String) throws -> UInt64 {
        try locked {
            var r = try requireRunning()
            let at = r.elapsedMs
            r.events.append(InkRecordingEvent(atMs: at, kind: kind, detail: detail))
            audio.running = r
            return at
        }
    }

    func markRecording(label: String) throws -> UInt64 {
        try addEvent(kind: "marker", detail: label)
    }

    func labelRecordingMark(atMs: UInt64, label: String) throws {
        try locked {
            var r = try requireRunning()
            guard let index = r.events.lastIndex(where: { $0.isMarker && $0.atMs == atMs }) else {
                throw StubError.notFound("mark \(atMs)")
            }
            r.events[index].detail = label
            audio.running = r
        }
    }

    func recordingPage(_ pageID: String) throws -> UInt64 {
        try addEvent(kind: "page", detail: pageID)
    }

    func interruptRecording(reason: String) throws -> InkRecordingStatus {
        _ = try addEvent(kind: "interrupted", detail: reason)
        return try pauseRecording()
    }

    func recordingRouteChange(to route: String) throws -> UInt64 {
        try addEvent(kind: "route-change", detail: route)
    }

    func nextRecordingChunk() throws -> String {
        try locked { try requireRunning().chunkPath }
    }

    func stopRecording() throws -> InkRecording {
        try locked {
            let r = try requireRunning()
            audio.running = nil
            let file = StubAudioState.folder.appendingPathComponent("\(r.id).aac")
            try? FileManager.default.removeItem(at: file)
            try? FileManager.default.moveItem(atPath: r.chunkPath, toPath: file.path)
            let recording = InkRecording(
                id: r.id, title: r.title, file: file.lastPathComponent, started: rfc3339(r.started),
                durationMs: r.elapsedMs,
                segments: [InkRecordingSegment(wallStart: rfc3339(r.started), fromMs: 0, toMs: r.elapsedMs)],
                events: r.events.sorted { $0.atMs < $1.atMs }
            )
            audio.recordings[r.notebookID, default: []].append(recording)
            audio.files[r.id] = file.path
            return recording
        }
    }

    func cancelRecording() throws {
        locked {
            if let path = audio.running?.chunkPath { try? FileManager.default.removeItem(atPath: path) }
            audio.running = nil
        }
    }

    func repairRecordings() throws -> [InkRepairedRecording] { [] }

    func startWriteAlong(notebookID: String, rec: String, positionMs: UInt64) throws {}
    func updateWriteAlong(positionMs: UInt64, playing: Bool, rate: Float) throws {}
    func stopWriteAlong() {}

    func deleteRecording(notebookID: String, rec: String, removeTimestamps: Bool) throws -> TrashItem {
        try locked {
            guard let recording = audio.recordings[notebookID]?.first(where: { $0.id == rec }) else {
                throw StubError.notFound(rec)
            }
            audio.recordings[notebookID]?.removeAll { $0.id == rec }
            return TrashItem(
                id: "a-" + rec.dropFirst(2), name: recording.title, kind: .file, originalParent: "", trashedMs: nowMs(),
                daysLeft: 30
            )
        }
    }

    func importRecording(notebookID: String, path: String, title: String) throws -> InkRecording {
        try locked {
            let id = "r_" + newID("x").dropFirst(2)
            let ext = (path as NSString).pathExtension.lowercased() == "aac" ? "aac" : "m4a"
            let file = StubAudioState.folder.appendingPathComponent("\(id).\(ext)")
            try FileManager.default.copyItem(atPath: path, toPath: file.path)
            let now = rfc3339(Date())
            let recording = InkRecording(
                id: id, title: title, file: file.lastPathComponent, started: now, durationMs: 0, source: "import",
                originalName: (path as NSString).lastPathComponent,
                segments: [InkRecordingSegment(wallStart: now, fromMs: 0, toMs: 0)]
            )
            audio.recordings[notebookID, default: []].append(recording)
            audio.files[id] = file.path
            return recording
        }
    }

    func audioUsage() -> [InkAudioUsage] {
        locked {
            audio.recordings.compactMap { id, list in
                guard !list.isEmpty else { return nil }
                let bytes = list.reduce(UInt64(0)) { sum, r in
                    let size = (try? FileManager.default.attributesOfItem(atPath: audio.files[r.id] ?? ""))?[.size] as? UInt64
                    return sum + (size ?? 0)
                }
                return InkAudioUsage(notebookID: id, path: id, recordings: UInt32(list.count), bytes: bytes)
            }
        }
    }

    func playbackPosition(rec: String) throws -> UInt64? {
        locked { audio.positions[rec] }
    }

    func setPlaybackPosition(rec: String, atMs: UInt64) throws {
        locked { audio.positions[rec] = atMs }
    }

    func audioTimeLink(notebookPath: String, rec: String, ext: String, atMs: UInt64) throws -> String {
        let seconds = atMs / 1000
        let label = AudioTime.clock(seconds * 1000, locale: Locale(identifier: "en"))
        return "[[\(notebookPath)/audio/\(rec).\(ext)#t=\(seconds)|\(label)]]"
    }

    func parseAudioTimeLink(_ link: String) -> InkTimeLink? {
        var text = link.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("[[") { text.removeFirst(2) }
        if text.hasSuffix("]]") { text.removeLast(2) }
        text = text.components(separatedBy: "|")[0]
        let parts = text.components(separatedBy: "#t=")
        guard parts.count == 2, let seconds = Double(parts[1].components(separatedBy: ",")[0]) else { return nil }
        let file = parts[0]
        guard let range = file.range(of: "/audio/") else { return nil }
        let notebook = String(file[..<range.lowerBound])
        let name = String(file[range.upperBound...])
        let ext = (name as NSString).pathExtension
        let rec = (name as NSString).deletingPathExtension
        guard rec.hasPrefix("r_"), ["m4a", "aac"].contains(ext) else { return nil }
        return InkTimeLink(notebook: notebook, rec: rec, ext: ext, atMs: AudioTime.ms(seconds), filePath: file)
    }

    func followPage(_ moments: [InkPageMoment], atMs: UInt64) -> String? {
        moments.last { $0.atMs <= atMs }?.pageID
    }
}

extension StubNotebookBackend: AudioNotebookBackend {
    private var audio: StubAudioState { .shared }

    func recordings() -> [InkRecording] {
        locked { audio.recordings[id] ?? [] }
    }

    func recordingSizes() -> [InkRecordingSize] {
        recordings().map { r in
            let path = (try? audioPath(rec: r.id)) ?? ""
            let size = (try? FileManager.default.attributesOfItem(atPath: path))?[.size] as? UInt64
            return InkRecordingSize(recording: r, bytes: size ?? 0, local: size != nil)
        }
    }

    func audioPath(rec: String) throws -> String {
        try locked {
            guard let path = audio.files[rec] else { throw StubError.notFound(rec) }
            return path
        }
    }

    func renameRecording(_ rec: String, title: String) throws -> InkRecording {
        try locked {
            guard let index = audio.recordings[id]?.firstIndex(where: { $0.id == rec }) else { throw StubError.notFound(rec) }
            audio.recordings[id]?[index].title = title
            return audio.recordings[id]![index]
        }
    }

    func labelMark(rec: String, atMs: UInt64, label: String) throws -> InkRecording {
        try locked {
            guard let index = audio.recordings[id]?.firstIndex(where: { $0.id == rec }) else { throw StubError.notFound(rec) }
            var recording = audio.recordings[id]![index]
            if let mark = recording.events.firstIndex(where: { $0.isMarker && $0.atMs == atMs }) {
                recording.events[mark].detail = label
            } else {
                recording.events.append(InkRecordingEvent(atMs: atMs, kind: "marker", detail: label))
                recording.events.sort { $0.atMs < $1.atMs }
            }
            audio.recordings[id]![index] = recording
            return recording
        }
    }

    func audioReplay() -> InkReplaySettings {
        locked { audio.replay[id] ?? InkReplaySettings() }
    }

    func setAudioReplay(_ settings: InkReplaySettings) throws {
        locked { audio.replay[id] = settings }
    }

    func clearAudioTimestamps(rec: String) throws -> UInt32 { 0 }

    func recordingMoments(rec: String) throws -> [InkPageMoment] {
        locked {
            let recording = audio.recordings[id]?.first { $0.id == rec }
            return (recording?.events ?? []).filter(\.isPage).map { InkPageMoment(atMs: $0.atMs, pageID: $0.detail) }
        }
    }
}

extension StubPageBackend: AudioPageBackend {
    func stampedItems() -> [InkStampedItem] { [] }
    func audioHit(x: Float, y: Float, leadMs: UInt64) -> InkAudioHit? { nil }
    func audioReplay(rec: String, atMs: UInt64, settings: InkReplaySettings) -> [InkItemReplay] { [] }
}
