// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Export menus and the import report (M8).
final class ExchangeTests: XCTestCase {
    func testFormatsPerKind() {
        XCTAssertEqual(ExportFormat.formats(for: .notebook), [.pdf, .png, .markdown])
        XCTAssertEqual(ExportFormat.formats(for: .note), [.pdf, .markdown])
        XCTAssertEqual(ExportFormat.formats(for: .folder), [.zip])
        XCTAssertEqual(ExportFormat.formats(for: .file), [])
    }

    private func report(issues: [ImportIssue] = [], unresolved: Int = 0, plugins: [String] = []) -> ImportReport {
        ImportReport(
            source: .obsidian, folder: "Imports/Vault", notes: 3, notebooks: 0, files: 2, folders: 1,
            relinked: 1, issues: issues, issueCount: issues.count, unresolvedLinks: unresolved, plugins: plugins
        )
    }

    func testCleanReportHasNoFindings() {
        XCTAssertTrue(ImportFinding.list(report()).isEmpty)
    }

    func testFindingsAreGroupedInOrder() {
        let issues = [
            ImportIssue(kind: .appSettings, path: ".obsidian", detail: ""),
            ImportIssue(kind: .unresolvedLink, path: "Vault/Ideas.md", detail: "Missing"),
            ImportIssue(kind: .unsafePath, path: "../evil.md", detail: ""),
            ImportIssue(kind: .unsafePath, path: "link.md", detail: ""),
            ImportIssue(kind: .trash, path: ".trash", detail: ""),
        ]
        // More unresolved links than are listed: the count wins.
        let list = ImportFinding.list(report(issues: issues, unresolved: 7, plugins: ["dataview"]))
        XCTAssertEqual(list.map(\.id), ["links", "unsafe", "settings", "trash", "plugins"])
        XCTAssertEqual(list[0].entries, ["Vault/Ideas.md: Missing"])
        XCTAssertEqual(list[1].entries, ["../evil.md", "link.md"])
        XCTAssertEqual(list[4].entries, ["dataview"])
    }

    func testStubExportsAndImportsAFolder() throws {
        let backend = StubLibraryBackend()
        let note = try backend.createNote(in: "", title: "Plan")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let files = try backend.export(note.path, as: .markdown, to: dir.path, dpi: 300, withHistory: false)
        XCTAssertEqual(files.count, 1)
        XCTAssertThrowsError(try backend.export(note.path, as: .zip, to: dir.path, dpi: 300, withHistory: false))

        let vault = dir.appendingPathComponent("Vault")
        try FileManager.default.createDirectory(at: vault.appendingPathComponent(".obsidian"), withIntermediateDirectories: true)
        try Data("# Idea\n".utf8).write(to: vault.appendingPathComponent("Idea.md"))
        try Data("png".utf8).write(to: vault.appendingPathComponent("photo.png"))
        let report = try backend.importFolder(at: vault.path, into: "")
        XCTAssertEqual(report.source, .obsidian)
        XCTAssertEqual(report.folder, "Vault")
        XCTAssertEqual(report.notes, 1)
        XCTAssertEqual(report.files, 1)
        XCTAssertEqual(try backend.listFolder("Vault", sort: SortSpec()).count, 2)
    }
}
