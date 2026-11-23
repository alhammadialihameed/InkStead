// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M5 audio API of the UniFFI module `InksteadCore` to the audio
// protocols in AudioTypes.swift. Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

// MARK: - Conversions

extension InkRecording {
    init(_ r: RecordingInfo) {
        self.init(
            id: r.id, title: r.title, file: r.file, sha256: r.sha256, started: r.started, durationMs: r.durationMs,
            sampleRate: r.sampleRate, channels: r.channels, bitrate: r.bitrate, source: r.source,
            originalName: r.originalName, transcript: r.transcript,
            segments: r.segments.map { InkRecordingSegment(wallStart: $0.wallStart, fromMs: $0.fromMs, toMs: $0.toMs) },
            events: r.events.map { InkRecordingEvent(atMs: $0.atMs, kind: $0.kind, detail: $0.detail) }
        )
    }
}

extension InkRecordingStatus {
    init(_ s: RecordingStatus) {
        self.init(
            id: s.id, notebookID: s.notebookId, title: s.title, elapsedMs: s.elapsedMs, paused: s.paused,
            chunk: s.chunk, chunkPath: s.chunkPath
        )
    }
}

extension InkReplayMode {
    init(_ mode: ReplayMode) {
        switch mode {
        case .follow: self = .follow
        case .dimFuture: self = .dimFuture
        case .buildUp: self = .buildUp
        case .off: self = .off
        }
    }

    var core: ReplayMode {
        switch self {
        case .follow: .follow
        case .dimFuture: .dimFuture
        case .buildUp: .buildUp
        case .off: .off
        }
    }
}

extension InkReplaySettings {
    init(_ s: ReplaySettings) {
        self.init(
            mode: InkReplayMode(s.mode), followPage: s.followPage, futureOpacity: s.futureOpacity,
            highlightMs: s.highlightMs, showUntimestamped: s.showUntimestamped
        )
    }

    var core: ReplaySettings {
        ReplaySettings(
            mode: mode.core, followPage: followPage, futureOpacity: futureOpacity, highlightMs: highlightMs,
            showUntimestamped: showUntimestamped
        )
    }
}

// MARK: - Library

extension CoreLibraryBackend: AudioLibraryBackend {
    func startRecording(notebookID: String, title: String, bitrate: UInt32, pageID: String?) throws -> InkRecordingStart {
        let s = try library.startRecording(notebookId: notebookID, title: title, bitrate: bitrate, pageId: pageID)
        return InkRecordingStart(id: s.id, chunkPath: s.chunkPath, chunkMs: s.chunkMs)
    }

    func pauseRecording() throws -> InkRecordingStatus {
        try InkRecordingStatus(library.pauseRecording())
    }

    func resumeRecording() throws -> InkRecordingStatus {
        try InkRecordingStatus(library.resumeRecording())
    }

    func recordingStatus() -> InkRecordingStatus? {
        library.recordingStatus().map(InkRecordingStatus.init)
    }

    func markRecording(label: String) throws -> UInt64 {
        try library.markRecording(label: label)
    }

    func labelRecordingMark(atMs: UInt64, label: String) throws {
        try library.labelRecordingMark(atMs: atMs, label: label)
    }

    func recordingPage(_ pageID: String) throws -> UInt64 {
        try library.recordingPage(pageId: pageID)
    }

    func interruptRecording(reason: String) throws -> InkRecordingStatus {
        try InkRecordingStatus(library.interruptRecording(reason: reason))
    }

    func recordingRouteChange(to route: String) throws -> UInt64 {
        try library.recordingRouteChange(to: route)
    }

    func nextRecordingChunk() throws -> String {
        try library.nextRecordingChunk()
    }

    func stopRecording() throws -> InkRecording {
        try InkRecording(library.stopRecording())
    }

    func cancelRecording() throws {
        try library.cancelRecording()
    }

    func repairRecordings() throws -> [InkRepairedRecording] {
        try library.repairRecordings().map {
            InkRepairedRecording(
                notebookID: $0.notebookId, notebookPath: $0.notebookPath, recording: InkRecording($0.recording),
                droppedBytes: $0.droppedBytes
            )
        }
    }

    func startWriteAlong(notebookID: String, rec: String, positionMs: UInt64) throws {
        try library.startWriteAlong(notebookId: notebookID, rec: rec, positionMs: positionMs)
    }

    func updateWriteAlong(positionMs: UInt64, playing: Bool, rate: Float) throws {
        try library.updateWriteAlong(positionMs: positionMs, playing: playing, rate: rate)
    }

    func stopWriteAlong() {
        library.stopWriteAlong()
    }

    func deleteRecording(notebookID: String, rec: String, removeTimestamps: Bool) throws -> TrashItem {
        try TrashItem(library.deleteRecording(notebookId: notebookID, rec: rec, removeTimestamps: removeTimestamps))
    }

    func importRecording(notebookID: String, path: String, title: String) throws -> InkRecording {
        try InkRecording(library.importRecording(notebookId: notebookID, path: path, title: title))
    }

    func importSpokenRecording(notebookID: String, path: String, title: String) throws -> InkRecording {
        try InkRecording(library.importSpokenRecording(notebookId: notebookID, path: path, title: title))
    }

    func saveSpokenForNote(_ notePath: String, path: String) throws -> String {
        try library.saveSpokenForNote(notePath: notePath, path: path)
    }

    func audioUsage() -> [InkAudioUsage] {
        library.audioUsage().map {
            InkAudioUsage(notebookID: $0.notebookId, path: $0.path, recordings: $0.recordings, bytes: $0.bytes)
        }
    }

    func playbackPosition(rec: String) throws -> UInt64? {
        try library.playbackPosition(rec: rec)
    }

    func setPlaybackPosition(rec: String, atMs: UInt64) throws {
        try library.setPlaybackPosition(rec: rec, atMs: atMs)
    }

    func audioTimeLink(notebookPath: String, rec: String, ext: String, atMs: UInt64) throws -> String {
        try InksteadCore.audioTimeLink(notebookPath: notebookPath, rec: rec, ext: ext, atMs: atMs)
    }

    func parseAudioTimeLink(_ link: String) -> InkTimeLink? {
        InksteadCore.parseAudioTimeLink(link: link).map {
            InkTimeLink(notebook: $0.notebook, rec: $0.rec, ext: $0.ext, atMs: $0.atMs, filePath: $0.filePath)
        }
    }

    func followPage(_ moments: [InkPageMoment], atMs: UInt64) -> String? {
        InksteadCore.followPage(moments: moments.map { PageMoment(atMs: $0.atMs, pageId: $0.pageID) }, tMs: atMs)
    }
}

// MARK: - Notebook

extension CoreNotebookBackend: AudioNotebookBackend {
    func recordings() -> [InkRecording] {
        notebook.recordings().map(InkRecording.init)
    }

    func recordingSizes() -> [InkRecordingSize] {
        notebook.recordingSizes().map { InkRecordingSize(recording: InkRecording($0.recording), bytes: $0.bytes, local: $0.local) }
    }

    func audioPath(rec: String) throws -> String {
        try notebook.audioPath(rec: rec)
    }

    func renameRecording(_ rec: String, title: String) throws -> InkRecording {
        try InkRecording(notebook.renameRecording(rec: rec, title: title))
    }

    func labelMark(rec: String, atMs: UInt64, label: String) throws -> InkRecording {
        try InkRecording(notebook.labelMark(rec: rec, atMs: atMs, label: label))
    }

    func audioReplay() -> InkReplaySettings {
        InkReplaySettings(notebook.audioReplay())
    }

    func setAudioReplay(_ settings: InkReplaySettings) throws {
        try notebook.setAudioReplay(settings: settings.core)
    }

    func clearAudioTimestamps(rec: String) throws -> UInt32 {
        try notebook.clearAudioTimestamps(rec: rec)
    }

    func recordingMoments(rec: String) throws -> [InkPageMoment] {
        try notebook.recordingMoments(rec: rec).map { InkPageMoment(atMs: $0.atMs, pageID: $0.pageId) }
    }
}

// MARK: - Page

extension CorePageBackend: AudioPageBackend {
    func stampedItems() -> [InkStampedItem] {
        page.stampedItems().map { InkStampedItem(id: $0.id, rec: $0.rec, atMs: $0.atMs) }
    }

    func audioHit(x: Float, y: Float, leadMs: UInt64) -> InkAudioHit? {
        page.audioHit(x: x, y: y, leadMs: leadMs).map {
            InkAudioHit(id: $0.id, rec: $0.rec, atMs: $0.atMs, playFromMs: $0.playFromMs)
        }
    }

    func audioReplay(rec: String, atMs: UInt64, settings: InkReplaySettings) -> [InkItemReplay] {
        page.audioReplay(rec: rec, tMs: atMs, settings: settings.core).map {
            InkItemReplay(
                id: $0.id, visible: $0.visible, opacity: $0.opacity, highlight: $0.highlight, outline: $0.outline,
                points: $0.points
            )
        }
    }
}
#endif
