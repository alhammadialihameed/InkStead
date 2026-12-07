// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Version history without the core: versions kept in memory per note path,
// saved when the app asks (closing a note) and when a list is asked for a
// note with none. The diff is per word, like the core's.

private var stubVersions: [String: [(info: NoteVersionInfo, text: String)]] = [:]

extension StubLibraryBackend: HistoryBackend {
    private func key(_ path: String) -> String {
        "\(ObjectIdentifier(self).hashValue):\(path)"
    }

    private func save(_ path: String, text: String, reason: NoteVersionReason, from: Int64? = nil) {
        locked {
            let list = stubVersions[key(path)] ?? []
            let info = NoteVersionInfo(
                id: "v-\(UUID().uuidString)", timeMs: max(nowMs(), (list.last?.info.timeMs ?? 0) + 1),
                deviceName: "", thisDevice: true, reason: list.isEmpty ? .first : reason, name: nil,
                restoredFromMs: from, length: (text as NSString).length
            )
            stubVersions[key(path), default: []].append((info, text))
        }
    }

    private func stored(_ path: String) -> [(info: NoteVersionInfo, text: String)] {
        locked { stubVersions[key(path)] ?? [] }
    }

    func noteVersions(_ path: String) throws -> [NoteVersionInfo] {
        if stored(path).isEmpty {
            save(path, text: try openNote(path).text(), reason: .first)
        }
        return stored(path).map(\.info).reversed()
    }

    func versionText(_ path: String, version: String) throws -> String {
        guard let found = stored(path).first(where: { $0.info.id == version }) else {
            throw StubError.notFound(version)
        }
        return found.text
    }

    func versionChanges(_ path: String, version: String) throws -> [VersionDiffSpan] {
        let list = stored(path)
        guard let at = list.firstIndex(where: { $0.info.id == version }) else { throw StubError.notFound(version) }
        let before = at > 0 ? list[at - 1].text : list[at].text
        return StubHistoryDiff.words(from: before, to: list[at].text)
    }

    func restoreVersion(_ path: String, version: String) throws {
        let old = try versionText(path, version: version)
        let note = try openNote(path)
        let now = note.text()
        guard now != old else { return }
        if stored(path).last?.text != now { save(path, text: now, reason: .beforeChange) }
        try note.setText(old)
        let from = stored(path).first(where: { $0.info.id == version })?.info.timeMs
        save(path, text: old, reason: .restored, from: from)
    }

    func copyVersion(_ path: String, version: String) throws -> LibraryEntry {
        let old = try versionText(path, version: version)
        let entry = try item(path)
        let created = try createNote(in: entry.parent, title: entry.name)
        let note = try openNote(created.path)
        try note.setText(old)
        try note.save()
        return created
    }

    func copyNotebookVersion(_ path: String, pageID: String, version: String) throws -> LibraryEntry {
        let entry = try item(path)
        guard entry.kind == .notebook else { throw StubError.invalid("not a notebook") }
        return try createNotebook(in: entry.parent, title: entry.name)
    }

    func nameVersion(_ path: String, version: String, name: String) throws {
        try locked {
            guard let at = stubVersions[key(path)]?.firstIndex(where: { $0.info.id == version }) else {
                throw StubError.notFound(version)
            }
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            stubVersions[key(path)]?[at].info.name = trimmed.isEmpty ? nil : trimmed
        }
    }

    func checkpointNote(_ path: String) throws -> Bool {
        let text = try openNote(path).text()
        guard stored(path).last?.text != text else { return false }
        save(path, text: text, reason: .edited)
        return true
    }
}

/// A word diff for the stub: a longest common subsequence over words and
/// the spaces between them.
enum StubHistoryDiff {
    static func tokens(_ text: String) -> [String] {
        var out: [String] = []
        var current = ""
        var inSpace = false
        for ch in text {
            let space = ch.isWhitespace
            if !current.isEmpty && space != inSpace {
                out.append(current)
                current = ""
            }
            inSpace = space
            current.append(ch)
        }
        if !current.isEmpty { out.append(current) }
        return out
    }

    static func words(from old: String, to new: String) -> [VersionDiffSpan] {
        let a = tokens(old), b = tokens(new)
        var lcs = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in stride(from: a.count - 1, through: 0, by: -1) {
            for j in stride(from: b.count - 1, through: 0, by: -1) {
                lcs[i][j] = a[i] == b[j] ? lcs[i + 1][j + 1] + 1 : max(lcs[i + 1][j], lcs[i][j + 1])
            }
        }
        var out: [VersionDiffSpan] = []
        func push(_ kind: VersionDiffSpan.Kind, _ text: String) {
            if out.last?.kind == kind { out[out.count - 1].text += text } else { out.append(VersionDiffSpan(kind: kind, text: text)) }
        }
        var i = 0, j = 0
        while i < a.count || j < b.count {
            if i < a.count, j < b.count, a[i] == b[j] {
                push(.same, a[i]); i += 1; j += 1
            } else if i < a.count, j == b.count || lcs[i + 1][j] >= lcs[i][j + 1] {
                // Removed text before added text, as the core orders them.
                push(.removed, a[i]); i += 1
            } else {
                push(.added, b[j]); j += 1
            }
        }
        return out
    }
}
