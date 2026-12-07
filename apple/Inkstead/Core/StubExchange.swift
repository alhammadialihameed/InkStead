// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Export and import for the in-memory stub library, so the menus and the
// report work without the core. Exports are placeholder files; a folder
// import copies its Markdown notes and files one level deep. Archives need
// the core.

extension StubLibraryBackend: ExchangeBackend {
    func export(_ path: String, as format: ExportFormat, to destDir: String, dpi: Int, withHistory: Bool) throws -> [String] {
        let entry = path.isEmpty ? nil : try item(path)
        let kind = entry?.kind ?? .folder
        guard ExportFormat.formats(for: kind).contains(format) else {
            throw StubError.invalid("cannot export a \(kind.rawValue) as \(format.rawValue)")
        }
        let name = entry?.name ?? "Library"
        let ext = switch format {
        case .pdf: "pdf"
        case .png: "png"
        case .markdown: "md"
        case .zip: "zip"
        }
        let url = URL(fileURLWithPath: destDir).appendingPathComponent("\(name).\(ext)")
        var text = "# \(name)\n"
        if kind == .note, let note = try? openNote(path) { text = note.text() }
        try Data(text.utf8).write(to: url)
        return [url.path(percentEncoded: false)]
    }

    func exportEncryptedLibrary(to destDir: String, withHistory: Bool, password: String) throws -> String {
        guard !password.isEmpty else { throw StubEncryptionError.locked }
        let url = URL(fileURLWithPath: destDir).appendingPathComponent("Library.zip.age")
        let payload = "INKSTEAD-STUB-AGE\n\(password)\n"
        try Data(payload.utf8).write(to: url)
        return url.path(percentEncoded: false)
    }

    func importArchive(at zipPath: String, into parent: String) throws -> ImportReport {
        if zipPath.lowercased().hasSuffix(".zip.age") {
            throw StubEncryptionError.locked
        }
        throw StubError.invalid("importing a .zip needs the core")
    }

    func importEncryptedArchive(at zipPath: String, into parent: String, password: String) throws -> ImportReport {
        guard !password.isEmpty else { throw StubEncryptionError.locked }
        let url = URL(fileURLWithPath: zipPath)
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8), text.hasPrefix("INKSTEAD-STUB-AGE\n") else {
            throw StubError.invalid("not an encrypted Inkstead archive")
        }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.count >= 2, String(lines[1]) == password else {
            throw StubEncryptionError.wrongPassword
        }
        let rawName = url.lastPathComponent
        let stem = rawName.lowercased().hasSuffix(".zip.age")
            ? String(rawName.dropLast(".zip.age".count))
            : url.deletingPathExtension().lastPathComponent
        let folder = try createFolder(in: parent, name: stem.isEmpty ? "Library" : stem)
        return ImportReport(
            source: .inkstead, folder: folder.path, notes: 0, notebooks: 0,
            files: 0, folders: 0, relinked: 0, issues: [], issueCount: 0, unresolvedLinks: 0, plugins: []
        )
    }

    func importAppExport(at path: String, into parent: String) throws -> ImportReport {
        throw StubError.invalid("importing from another app needs the core")
    }

    func importFolder(at sourcePath: String, into parent: String) throws -> ImportReport {
        let source = URL(fileURLWithPath: sourcePath)
        let fm = FileManager.default
        let isVault = fm.fileExists(atPath: source.appendingPathComponent(".obsidian").path(percentEncoded: false))
        let folder = try createFolder(in: parent, name: source.lastPathComponent)
        var report = ImportReport(
            source: isVault ? .obsidian : .folder, folder: folder.path, notes: 0, notebooks: 0,
            files: 0, folders: 0, relinked: 0, issues: [], issueCount: 0, unresolvedLinks: 0, plugins: []
        )
        if isVault {
            report.issues.append(ImportIssue(kind: .appSettings, path: ".obsidian", detail: ""))
            report.issueCount += 1
        }
        let names = (try? fm.contentsOfDirectory(atPath: source.path(percentEncoded: false))) ?? []
        for name in names.sorted() where !name.hasPrefix(".") {
            let url = source.appendingPathComponent(name)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: url.path(percentEncoded: false), isDirectory: &isDir), !isDir.boolValue else { continue }
            let entry = try importFile(at: url.path(percentEncoded: false), into: folder.path)
            if entry.kind == .note { report.notes += 1 } else { report.files += 1 }
        }
        return report
    }
}
