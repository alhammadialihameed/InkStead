// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for version history per note (M8, ORG-12). Like
// MathTypes.swift they mirror the UniFFI records under their own names, so
// the app builds the same way with the real core and with the stub.
// CoreAdapter+History.swift converts; StubHistory.swift fakes.

/// Why a version was saved.
enum NoteVersionReason: Hashable {
    /// The note as it was when version history first saw it.
    case first
    /// After a stretch of editing, or when the note was closed.
    case edited
    /// Just before a restore, a large paste or delete, or a change made
    /// outside Inkstead.
    case beforeChange
    /// Right after an older version was restored.
    case restored
    /// The file was changed outside Inkstead.
    case external
}

/// One saved version of a note.
struct NoteVersionInfo: Identifiable, Hashable {
    let id: String
    var timeMs: Int64
    /// The device's sync name; empty when it had none.
    var deviceName: String
    var thisDevice: Bool
    var reason: NoteVersionReason
    var name: String?
    var restoredFromMs: Int64?
    /// Length in UTF-16 code units.
    var length: Int

    var time: Date { Date(timeIntervalSince1970: Double(timeMs) / 1000) }
    var restoredFrom: Date? { restoredFromMs.map { Date(timeIntervalSince1970: Double($0) / 1000) } }
}

/// A run of text in a word diff.
struct VersionDiffSpan: Hashable {
    enum Kind: Hashable { case same, added, removed }
    var kind: Kind
    var text: String
}

/// Version history of the library. Implemented by the core adapter and by
/// the stub; reach it through `LibraryBackend.history`. Every method may be
/// called from a background thread.
protocol HistoryBackend: AnyObject {
    /// Newest first.
    func noteVersions(_ path: String) throws -> [NoteVersionInfo]
    func versionText(_ path: String, version: String) throws -> String
    /// What changed against the version before it, word by word.
    func versionChanges(_ path: String, version: String) throws -> [VersionDiffSpan]
    /// A normal edit that syncs and can be undone; an open editor takes the
    /// note's text again afterwards.
    func restoreVersion(_ path: String, version: String) throws
    /// An empty name clears it. Named versions are never pruned.
    func nameVersion(_ path: String, version: String, name: String) throws
    /// Call when a note is closed. True when a version was saved.
    @discardableResult func checkpointNote(_ path: String) throws -> Bool
}

extension LibraryBackend {
    /// Version history of this library. Both the core adapter and the stub have it.
    var history: HistoryBackend? { self as? HistoryBackend }
}

/// The versions grouped by day for the timeline, newest day first.
struct VersionDay: Identifiable, Hashable {
    var day: Date
    var versions: [NoteVersionInfo]
    var id: Date { day }

    static func group(_ versions: [NoteVersionInfo], calendar: Calendar = .current) -> [VersionDay] {
        var days: [VersionDay] = []
        for version in versions.sorted(by: { $0.timeMs > $1.timeMs }) {
            let day = calendar.startOfDay(for: version.time)
            if days.last?.day == day {
                days[days.count - 1].versions.append(version)
            } else {
                days.append(VersionDay(day: day, versions: [version]))
            }
        }
        return days
    }
}
