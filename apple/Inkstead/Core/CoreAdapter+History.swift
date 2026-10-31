// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the version history API of the UniFFI module `InksteadCore` to
// HistoryTypes.swift (ORG-12). Compiled only when the core is linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension NoteVersionInfo {
    init(_ v: NoteVersion) {
        let reason: NoteVersionReason = switch v.reason {
        case .first: .first
        case .edited: .edited
        case .beforeChange: .beforeChange
        case .restored: .restored
        case .external: .external
        }
        self.init(
            id: v.id, timeMs: v.timeMs, deviceName: v.deviceName, thisDevice: v.thisDevice, reason: reason,
            name: v.name, restoredFromMs: v.restoredFromMs, length: Int(v.length)
        )
    }
}

extension CoreLibraryBackend: HistoryBackend {
    func noteVersions(_ path: String) throws -> [NoteVersionInfo] {
        try library.noteVersions(path: path).map(NoteVersionInfo.init)
    }

    func versionText(_ path: String, version: String) throws -> String {
        try library.versionText(path: path, version: version)
    }

    func versionChanges(_ path: String, version: String) throws -> [VersionDiffSpan] {
        try library.versionChanges(path: path, version: version).map { span in
            let kind: VersionDiffSpan.Kind = switch span.kind {
            case .same: .same
            case .added: .added
            case .removed: .removed
            }
            return VersionDiffSpan(kind: kind, text: span.text)
        }
    }

    func restoreVersion(_ path: String, version: String) throws {
        try library.restoreVersion(path: path, version: version)
    }

    func nameVersion(_ path: String, version: String, name: String) throws {
        try library.nameVersion(path: path, version: version, name: name)
    }

    func checkpointNote(_ path: String) throws -> Bool {
        try library.checkpointNote(path: path)
    }
}
#endif
