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

    func testEncryptedArchiveHelperDetectsSuffixAndValidatesPassword() {
        XCTAssertTrue(EncryptedArchiveHelper.isEncryptedArchive(URL(fileURLWithPath: "/tmp/Library.zip.age")))
        XCTAssertTrue(EncryptedArchiveHelper.isEncryptedArchive(URL(fileURLWithPath: "/tmp/BACKUP.ZIP.AGE")))
        XCTAssertFalse(EncryptedArchiveHelper.isEncryptedArchive(URL(fileURLWithPath: "/tmp/Library.zip")))
        XCTAssertFalse(EncryptedArchiveHelper.isEncryptedArchive(URL(fileURLWithPath: "/tmp/note.md.age")))

        XCTAssertEqual(EncryptedArchiveHelper.validate(password: "", confirmation: ""), .empty)
        XCTAssertEqual(EncryptedArchiveHelper.validate(password: "secret", confirmation: "other"), .mismatch)
        XCTAssertNil(EncryptedArchiveHelper.validate(password: "secret", confirmation: "secret"))
    }

    func testStubEncryptedLibraryExportAndImportPasswordErrors() throws {
        let backend = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        XCTAssertThrowsError(try backend.exportEncryptedLibrary(to: dir.path, withHistory: true, password: "")) { error in
            XCTAssertEqual(EncryptionFailure(error), .locked)
        }

        let archive = try backend.exportEncryptedLibrary(to: dir.path, withHistory: true, password: "correct horse")
        XCTAssertTrue(archive.hasSuffix(".zip.age"))

        XCTAssertThrowsError(try backend.importArchive(at: archive, into: "")) { error in
            XCTAssertEqual(EncryptionFailure(error), .locked)
        }
        XCTAssertThrowsError(try backend.importEncryptedArchive(at: archive, into: "", password: "")) { error in
            XCTAssertEqual(EncryptionFailure(error), .locked)
        }
        XCTAssertThrowsError(try backend.importEncryptedArchive(at: archive, into: "", password: "wrong")) { error in
            XCTAssertEqual(EncryptionFailure(error), .wrongPassword)
        }

        let report = try backend.importEncryptedArchive(at: archive, into: "", password: "correct horse")
        XCTAssertEqual(report.source, .inkstead)
        XCTAssertEqual(report.folder, "Library")
    }

    @MainActor
    func testExchangeControllerEncryptedImportFlowHandlesWrongPasswordAndSuccess() async throws {
        let backend = StubLibraryBackend()
        let store = LibraryStore(backend: backend)
        let controller = ExchangeController()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let archivePath = try backend.exportEncryptedLibrary(to: dir.path, withHistory: true, password: "alpha")
        let archiveURL = URL(fileURLWithPath: archivePath)

        controller.pick(.archive, into: "")
        controller.picked(archiveURL, store: store)
        let pending = try XCTUnwrap(controller.encryptedImport)
        XCTAssertEqual(pending.url, archiveURL)

        let wrongError = await controller.importEncrypted(pending, password: "beta", store: store)
        XCTAssertEqual(wrongError, EncryptionFailure.wrongPassword.message)
        XCTAssertNotNil(controller.encryptedImport)
        XCTAssertNil(controller.report)

        let okError = await controller.importEncrypted(pending, password: "alpha", store: store)
        XCTAssertNil(okError)
        XCTAssertNil(controller.encryptedImport)
        XCTAssertEqual(controller.report?.source, .inkstead)
    }

    #if canImport(InksteadCore)
    func testCoreEncryptedLibraryExportAndImportRoundtrip() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let sourceDir = root.appendingPathComponent("Source")
        let targetDir = root.appendingPathComponent("Target")
        let exportDir = root.appendingPathComponent("Exports")
        try FileManager.default.createDirectory(at: exportDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let source = try XCTUnwrap(try CoreBridge.openLibrary(path: sourceDir.path(percentEncoded: false)) as? ExchangeBackend)
        let sourceLib = try XCTUnwrap(source as? LibraryBackend)
        _ = try sourceLib.createNote(in: "", title: "Secret Plan")
        let target = try XCTUnwrap(try CoreBridge.openLibrary(path: targetDir.path(percentEncoded: false)) as? ExchangeBackend)

        XCTAssertThrowsError(try source.exportEncryptedLibrary(to: exportDir.path, withHistory: true, password: "")) { error in
            XCTAssertEqual(EncryptionFailure(error), .locked)
        }

        let archivePath = try source.exportEncryptedLibrary(to: exportDir.path, withHistory: true, password: "test-passphrase")
        XCTAssertTrue(archivePath.hasSuffix(".zip.age"))

        XCTAssertThrowsError(try target.importArchive(at: archivePath, into: "")) { error in
            XCTAssertEqual(EncryptionFailure(error), .locked)
        }
        XCTAssertThrowsError(try target.importEncryptedArchive(at: archivePath, into: "", password: "wrong-passphrase")) { error in
            XCTAssertEqual(EncryptionFailure(error), .wrongPassword)
        }

        let report = try target.importEncryptedArchive(at: archivePath, into: "", password: "test-passphrase")
        XCTAssertEqual(report.source, .inkstead)
        XCTAssertEqual(report.notes, 1)
    }
    #endif
}
