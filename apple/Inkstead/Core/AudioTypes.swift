// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// App-side types for the M5 audio API of the core (AUD-01 to AUD-06): the
// recording clock, recordings of a notebook, taps on stamped ink, replay,
// imports and playback positions. Like CanvasTypes.swift they mirror the
// UniFFI records under their own names, so the app builds the same way with
// the real core and with the stub. CoreAdapter+Audio.swift converts;
// StubAudio.swift fakes.
//
// Times are milliseconds within a recording, pauses left out.

struct InkRecordingSegment: Equatable, Hashable {
    /// RFC 3339 UTC with milliseconds.
    var wallStart: String
    var fromMs: UInt64
    var toMs: UInt64
}

/// `kind` is `page`, `marker`, `interrupted`, `route-change` or one this
/// version does not know; `detail` is the page id, label, reason or route.
struct InkRecordingEvent: Equatable, Hashable {
    var atMs: UInt64
    var kind: String
    var detail: String

    var isMarker: Bool { kind == "marker" }
    var isPage: Bool { kind == "page" }
}

/// A recording's metadata (`r_<ULID>.json`).
struct InkRecording: Identifiable, Equatable, Hashable {
    let id: String
    var title: String
    /// File name in the notebook's `audio/` folder.
    var file: String
    var sha256: String = ""
    /// RFC 3339 UTC with milliseconds.
    var started: String
    var durationMs: UInt64
    var sampleRate: UInt32 = 48_000
    var channels: UInt32 = 1
    var bitrate: UInt32 = 64_000
    /// `import` for an imported file.
    var source: String?
    var originalName: String?
    var transcript: String?
    var segments: [InkRecordingSegment] = []
    /// Sorted by time.
    var events: [InkRecordingEvent] = []

    var isImport: Bool { source == "import" }
    var markers: [InkRecordingEvent] { events.filter(\.isMarker) }
    var fileExtension: String { (file as NSString).pathExtension.lowercased() }

    var startDate: Date? { AudioTime.parseRFC3339(started) }
}

/// A recording and its file on this device.
struct InkRecordingSize: Equatable {
    var recording: InkRecording
    /// 0 when the file is not on this device (yet).
    var bytes: UInt64
    var local: Bool
}

struct InkRecordingStart: Equatable {
    var id: String
    /// Absolute path of the first chunk file.
    var chunkPath: String
    /// Audio per chunk; call `nextRecordingChunk` after this much.
    var chunkMs: UInt64
}

struct InkRecordingStatus: Equatable {
    var id: String
    var notebookID: String
    var title: String
    var elapsedMs: UInt64
    var paused: Bool
    var chunk: UInt32
    var chunkPath: String
}

/// A recording a crash interrupted, finished at launch.
struct InkRepairedRecording: Equatable {
    var notebookID: String
    var notebookPath: String
    var recording: InkRecording
    var droppedBytes: UInt64
}

/// A stamped stroke or object, to mark tappable ink (AUD-02).
struct InkStampedItem: Equatable, Hashable {
    var id: String
    var rec: String
    var atMs: UInt64
}

struct InkAudioHit: Equatable {
    /// The stroke or object id.
    var id: String
    var rec: String
    /// The item's time (for a group, its earliest item's).
    var atMs: UInt64
    /// Where playback starts: `atMs` minus the lead-in.
    var playFromMs: UInt64
}

enum InkReplayMode: String, CaseIterable, Identifiable, Hashable {
    case follow, dimFuture, buildUp, off

    var id: String { rawValue }
}

/// A notebook's replay settings (AUD-03), `audioReplay` in `book.json`.
struct InkReplaySettings: Equatable, Hashable {
    var mode: InkReplayMode = .follow
    var followPage = true
    /// 0.1 to 0.5.
    var futureOpacity: Float = 0.2
    /// 1000 to 10000.
    var highlightMs: UInt64 = 3_000
    var showUntimestamped = true
}

/// How one item looks during playback.
struct InkItemReplay: Equatable {
    var id: String
    var visible: Bool
    /// Multiplies the item's own opacity.
    var opacity: Float
    /// 0 to 1: how strongly to draw it in the accent color.
    var highlight: Float
    /// Draw the highlight as an outline (highlighter ink).
    var outline: Bool
    /// Draw only the first this many points; nil for all.
    var points: UInt32?
}

/// When playback moves to another page ("Follow page").
struct InkPageMoment: Equatable {
    var atMs: UInt64
    var pageID: String
}

struct InkAudioUsage: Equatable, Identifiable {
    var notebookID: String
    var path: String
    var recordings: UInt32
    var bytes: UInt64

    var id: String { notebookID }
}

/// A moment in a recording, from a time link.
struct InkTimeLink: Equatable {
    /// Library path of the notebook.
    var notebook: String
    var rec: String
    /// `m4a` or `aac`.
    var ext: String
    var atMs: UInt64
    /// Library path of the audio file.
    var filePath: String
}

// MARK: - Backends

/// The M5 audio calls on a library. CoreLibraryBackend and StubLibraryBackend conform.
protocol AudioLibraryBackend: AnyObject {
    /// `bitrate` is 48000, 64000 or 128000; `pageID` is the page shown now.
    func startRecording(notebookID: String, title: String, bitrate: UInt32, pageID: String?) throws -> InkRecordingStart
    func pauseRecording() throws -> InkRecordingStatus
    func resumeRecording() throws -> InkRecordingStatus
    func recordingStatus() -> InkRecordingStatus?
    /// "Mark moment". Returns its time.
    func markRecording(label: String) throws -> UInt64
    func labelRecordingMark(atMs: UInt64, label: String) throws
    /// Logs a page turn. Returns its time.
    @discardableResult func recordingPage(_ pageID: String) throws -> UInt64
    /// A call or another app took the microphone: logs it and pauses.
    func interruptRecording(reason: String) throws -> InkRecordingStatus
    @discardableResult func recordingRouteChange(to route: String) throws -> UInt64
    func nextRecordingChunk() throws -> String
    /// Close the chunk file first; runs for a moment on long recordings.
    func stopRecording() throws -> InkRecording
    func cancelRecording() throws
    func repairRecordings() throws -> [InkRepairedRecording]

    func startWriteAlong(notebookID: String, rec: String, positionMs: UInt64) throws
    func updateWriteAlong(positionMs: UInt64, playing: Bool, rate: Float) throws
    func stopWriteAlong()

    func deleteRecording(notebookID: String, rec: String, removeTimestamps: Bool) throws -> TrashItem
    func importRecording(notebookID: String, path: String, title: String) throws -> InkRecording
    /// AUD-26 "Save as recording": the spoken version, as a recording with `spoken: true`.
    func importSpokenRecording(notebookID: String, path: String, title: String) throws -> InkRecording
    /// AUD-26 for a Markdown note: `<Note> (spoken).m4a`, embedded at its end. Returns its path.
    func saveSpokenForNote(_ notePath: String, path: String) throws -> String
    func audioUsage() -> [InkAudioUsage]
    func playbackPosition(rec: String) throws -> UInt64?
    func setPlaybackPosition(rec: String, atMs: UInt64) throws

    func audioTimeLink(notebookPath: String, rec: String, ext: String, atMs: UInt64) throws -> String
    func parseAudioTimeLink(_ link: String) -> InkTimeLink?
    func followPage(_ moments: [InkPageMoment], atMs: UInt64) -> String?
}

/// The M5 audio calls on a notebook.
protocol AudioNotebookBackend: AnyObject {
    /// Oldest first.
    func recordings() -> [InkRecording]
    func recordingSizes() -> [InkRecordingSize]
    /// The absolute path of a recording's file; it may not be here yet.
    func audioPath(rec: String) throws -> String
    func renameRecording(_ rec: String, title: String) throws -> InkRecording
    func labelMark(rec: String, atMs: UInt64, label: String) throws -> InkRecording
    func audioReplay() -> InkReplaySettings
    func setAudioReplay(_ settings: InkReplaySettings) throws
    @discardableResult func clearAudioTimestamps(rec: String) throws -> UInt32
    func recordingMoments(rec: String) throws -> [InkPageMoment]
}

/// The M5 audio calls on a page.
protocol AudioPageBackend: AnyObject {
    /// Earliest first.
    func stampedItems() -> [InkStampedItem]
    /// The stamped item at a finger tap (pt), within 12 pt.
    func audioHit(x: Float, y: Float, leadMs: UInt64) -> InkAudioHit?
    func audioReplay(rec: String, atMs: UInt64, settings: InkReplaySettings) -> [InkItemReplay]
}

// MARK: - Time

enum AudioTime {
    /// `m:ss`, or `h:mm:ss` from an hour on, in Western digits unless the
    /// locale asks for others (AUD-01, right-to-left).
    static func clock(_ ms: UInt64, locale: Locale = AppSettings.shared.locale) -> String {
        let total = Int(ms / 1000)
        let h = total / 3600, m = (total % 3600) / 60, s = total % 60
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.usesGroupingSeparator = false
        func n(_ value: Int, pad: Int = 1) -> String {
            let text = formatter.string(from: NSNumber(value: value)) ?? String(value)
            guard pad > 1, value < 10 else { return text }
            return (formatter.string(from: 0) ?? "0") + text
        }
        return h > 0 ? "\(n(h)):\(n(m, pad: 2)):\(n(s, pad: 2))" : "\(n(m)):\(n(s, pad: 2))"
    }

    static func ms(_ seconds: Double) -> UInt64 {
        UInt64(max(0, (seconds * 1000).rounded()))
    }

    static func seconds(_ ms: UInt64) -> Double {
        Double(ms) / 1000
    }

    static func parseRFC3339(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.date(from: text)
    }
}

extension AudioLibraryBackend {
    func importSpokenRecording(notebookID: String, path: String, title: String) throws -> InkRecording {
        try importRecording(notebookID: notebookID, path: path, title: title)
    }

    func saveSpokenForNote(_ notePath: String, path: String) throws -> String {
        throw StubError.invalid("This build of the core keeps no spoken versions.")
    }
}
