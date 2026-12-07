// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Unit tests for Apple Wave 7A:
/// 1. Flow 4: Office documents ("A PDF to read and write on" or "A Markdown note")
/// 2. Flow 4: Web page ("Also save as a Markdown note")
/// 3. Flow 4: Duplicate PDF detection ("Open existing" / "Import a copy")
/// 4. Flow 5: Lasso Convert to text ("Insert into note" / "Replace with text box")
/// 5. Flow 5: Speech models ("Pause download" / "Resume" & low-storage "Free up space")
/// 6. Flow 13: Share extension ("Save to" folder & "Add to a note…" with App Lock respect)
@MainActor
final class Wave7DocsSpeechShareTests: XCTestCase {
    private let suiteName = "Wave7DocsSpeechShareTests"
    private var tempDirs: [URL] = []

    override func tearDown() {
        SpeechModelDownloadManager.shared.reset()
        for dir in tempDirs {
            try? FileManager.default.removeItem(at: dir)
        }
        tempDirs.removeAll()
        if let defaults = UserDefaults(suiteName: suiteName) {
            defaults.removePersistentDomain(forName: suiteName)
        }
        super.tearDown()
    }

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("wave7-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        tempDirs.append(dir)
        return dir
    }

    private func makeTempFile(name: String, data: Data) throws -> URL {
        let dir = try makeTempDir()
        let file = dir.appendingPathComponent(name)
        try data.write(to: file, options: .atomic)
        return file
    }

    // MARK: - 1. Flow 4: Office documents -> PDF or Markdown note

    func testOfficeMarkdownExtractorConvertsHTMLAndRTFToStructuredMarkdown() throws {
        let html = """
        <html><head><style>body{color:black;}</style></head>
        <body>
            <h1>Lecture Notes</h1>
            <p>Energy is <strong>conserved</strong> in a <em>closed</em> system.</p>
            <ul><li>Kinetic energy</li><li>Potential energy</li></ul>
        </body></html>
        """
        let md = OfficeMarkdownExtractor.markdown(fromHTML: html, title: "Physics")
        XCTAssertTrue(md.contains("# Lecture Notes"))
        XCTAssertTrue(md.contains("**conserved**"))
        XCTAssertTrue(md.contains("*closed*"))
        XCTAssertTrue(md.contains("- Kinetic energy"))
        XCTAssertTrue(md.contains("- Potential energy"))
        XCTAssertFalse(md.contains("color:black"))

        let rtf = #"{\rtf1\ansi{\fonttbl\f0 Helvetica;}\f0\pard Hello from RTF\par Second paragraph.\par}"#
        let rtfURL = try makeTempFile(name: "Handout.rtf", data: Data(rtf.utf8))
        let extracted = try XCTUnwrap(OfficeMarkdownExtractor.extractDirectly(from: rtfURL, title: "Handout"))
        XCTAssertTrue(extracted.hasPrefix("# Handout"))
        XCTAssertTrue(extracted.contains("Hello from RTF"))
        XCTAssertTrue(extracted.contains("Second paragraph."))
    }

    func testImportOfficeDocumentStagesPromptAndConvertsToMarkdownNote() async throws {
        let backend = StubLibraryBackend()
        let store = LibraryStore(backend: backend)

        let rtf = #"{\rtf1\ansi{\fonttbl\f0 Helvetica;}\f0\pard Syllabus overview\par Week 1: Optics.\par}"#
        let rtfURL = try makeTempFile(name: "Syllabus.rtf", data: Data(rtf.utf8))

        store.importDocuments([rtfURL], into: "")
        let prompt = try XCTUnwrap(store.officeImportPrompt, "Office import should ask PDF vs Markdown note")
        XCTAssertEqual(prompt.files.count, 1)
        XCTAssertEqual(prompt.files.first?.originalName, "Syllabus.rtf")

        let note = try await DocumentImporter.convertOfficeToMarkdown(
            prompt.files[0].stagedURL,
            originalName: prompt.files[0].originalName,
            into: prompt.folder,
            backend: backend
        )
        XCTAssertEqual(note.kind, .note)
        XCTAssertEqual(note.name, "Syllabus")

        let opened = try backend.openNote(note.path)
        XCTAssertTrue(opened.text().contains("Syllabus overview"))
        XCTAssertTrue(opened.text().contains("Week 1: Optics."))
        store.cancelOfficeImport()
        XCTAssertNil(store.officeImportPrompt)
    }

    // MARK: - 2. Flow 4: Web page -> Also save as a Markdown note

    func testWebSaveChoiceRemembersAlsoMarkdownPreference() {
        let defaults = UserDefaults(suiteName: suiteName)!
        XCTAssertFalse(WebSaveChoice.rememberedAlsoMarkdown(defaults))

        WebSaveChoice.remember(.pdf, defaults)
        WebSaveChoice.rememberAlsoMarkdown(true, defaults)
        XCTAssertEqual(WebSaveChoice.remembered(defaults), .pdf)
        XCTAssertTrue(WebSaveChoice.rememberedAlsoMarkdown(defaults))

        WebSaveChoice.rememberAlsoMarkdown(false, defaults)
        XCTAssertFalse(WebSaveChoice.rememberedAlsoMarkdown(defaults))
    }

    func testWebFallbackMarkdownIncludesSourceFrontmatter() {
        let md = OfficeMarkdownExtractor.markdown(
            fromHTML: "<article><h2>Pendulum</h2><p>Simple harmonic motion.</p></article>",
            title: "Pendulum",
            sourceURL: "https://example.org/pendulum"
        )
        XCTAssertTrue(md.hasPrefix("---\nsource: https://example.org/pendulum\n---"))
        XCTAssertTrue(md.contains("## Pendulum"))
        XCTAssertTrue(md.contains("Simple harmonic motion."))
    }

    // MARK: - 3. Flow 4: Duplicate PDF -> Open existing / Import a copy

    func testDuplicatePDFDetectorFindsDuplicateAndGeneratesUniqueCopyName() throws {
        let backend = StubLibraryBackend()
        let pdfBytes = Data("%PDF-1.4\n1 0 obj\n<<>>\nendobj\ntrailer\n<<>>\n%%EOF\n".utf8)
        let firstURL = try makeTempFile(name: "Report.pdf", data: pdfBytes)
        _ = try backend.importFile(at: firstURL.path(percentEncoded: false), into: "")

        let match = DuplicatePDFDetector.findMatch(for: firstURL, in: "", backend: backend)
        XCTAssertNotNil(match)
        XCTAssertEqual(match?.existing.name, "Report.pdf")

        let copyName = DuplicatePDFDetector.uniqueCopyName(for: "Report.pdf", in: "", backend: backend)
        XCTAssertEqual(copyName, "Report (copy).pdf")
    }

    func testImportDuplicatePDFPromptsAndImportCopyKeepsBothFiles() throws {
        let backend = StubLibraryBackend()
        let store = LibraryStore(backend: backend)

        let pdfBytes = Data("%PDF-1.4\n% duplicate test\n%%EOF\n".utf8)
        let pdfURL = try makeTempFile(name: "Lecture.pdf", data: pdfBytes)

        // First import succeeds directly with no prompt.
        store.importDocuments([pdfURL], into: "")
        XCTAssertNil(store.duplicatePDFPrompt)

        // Second import detects the existing PDF and prompts.
        store.importDocuments([pdfURL], into: "")
        let prompt = try XCTUnwrap(store.duplicatePDFPrompt, "Duplicate PDF should prompt Open existing vs Import a copy")
        XCTAssertEqual(prompt.existing.name, "Lecture.pdf")

        // Choosing "Import a copy" saves a second PDF with a unique name.
        let copyEntry = try XCTUnwrap(store.importDuplicatePDFCopy())
        XCTAssertNil(store.duplicatePDFPrompt)
        XCTAssertTrue(copyEntry.path.contains("Lecture (copy).pdf"))

        let entries = try backend.listFolder("", sort: SortSpec()).filter { $0.path.hasSuffix(".pdf") }
        XCTAssertEqual(entries.count, 2)
    }

    func testOpenExistingDuplicatePDFOpensExistingWithoutCreatingCopy() throws {
        let backend = StubLibraryBackend()
        let store = LibraryStore(backend: backend)

        let pdfBytes = Data("%PDF-1.4\n% existing test\n%%EOF\n".utf8)
        let pdfURL = try makeTempFile(name: "Paper.pdf", data: pdfBytes)

        store.importDocuments([pdfURL], into: "")
        store.importDocuments([pdfURL], into: "")
        XCTAssertNotNil(store.duplicatePDFPrompt)

        store.openExistingDuplicatePDF()
        XCTAssertNil(store.duplicatePDFPrompt)
        let entries = try backend.listFolder("", sort: SortSpec()).filter { $0.path.hasSuffix(".pdf") }
        XCTAssertEqual(entries.count, 1)
    }

    // MARK: - 4. Flow 5: Convert to text -> Insert into note / Replace with text box

    func testConvertToTextCandidateNotesPrioritizesMatchingTitleAndFolder() throws {
        let backend = StubLibraryBackend()
        let folder = try backend.createFolder(in: "", name: "Physics")
        _ = try backend.createNote(in: "", title: "Zebra")
        _ = try backend.createNote(in: folder.path, title: "Lab")
        _ = try backend.createNote(in: folder.path, title: "Mechanics")

        let candidates = ConvertToTextHelper.candidateNotes(in: backend, near: "Physics/Mechanics.ink")
        XCTAssertEqual(candidates.map(\.name), ["Mechanics", "Lab", "Zebra"])
    }

    func testConvertToTextInsertIntoNotePreservesHandwritingAndAppendsToNote() throws {
        let backend = StubLibraryBackend()
        let note = try backend.createNote(in: "", title: "Lecture")
        let openNote = try backend.openNote(note.path)
        try openNote.setText("# Lecture\n\nExisting line.\n")
        try openNote.save()

        let item = try backend.createNotebook(title: "Lecture")
        let model = try NotebookEditorModel(library: backend, notebookID: item.id)
        model.notebookPath = "Lecture.ink"

        let points = (0...10).map { i in
            InkSample(x: 10 + Float(i) * 7, y: 10, pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(i * 8))
        }
        model.selectTool(.pen(.ballpoint))
        let stroke = try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: points))
        model.canvasSelectionChanged(InkSelection(strokes: [stroke.id]), bounds: stroke.bbox)

        let conversion = PendingTextConversion(
            text: "F = m * a",
            bounds: CGRect(x: 10, y: 10, width: 140, height: 30),
            notes: [note],
            selectedNotePath: note.path
        )
        let targetPath = model.applyTextConversion(conversion, destination: .insertIntoNote(note.path))
        XCTAssertEqual(targetPath, note.path)

        // Handwriting stays on the page.
        XCTAssertEqual(try XCTUnwrap(model.page).strokes().count, 1)
        // Markdown note receives the converted text.
        let reloadedNote = try backend.openNote(note.path)
        XCTAssertTrue(reloadedNote.text().contains("Existing line."))
        XCTAssertTrue(reloadedNote.text().contains("F = m * a"))
    }

    func testConvertToTextReplaceWithTextBoxReplacesSelection() throws {
        let backend = StubLibraryBackend()
        let item = try backend.createNotebook(title: "Draft")
        let model = try NotebookEditorModel(library: backend, notebookID: item.id)
        model.notebookPath = "Draft.ink"

        let points = (0...10).map { i in
            InkSample(x: 20 + Float(i) * 8, y: 20, pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(i * 8))
        }
        model.selectTool(.pen(.ballpoint))
        let stroke = try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: points))
        model.canvasSelectionChanged(InkSelection(strokes: [stroke.id]), bounds: stroke.bbox)

        let conversion = PendingTextConversion(
            text: "Replaced text",
            bounds: CGRect(x: 20, y: 20, width: 160, height: 40),
            notes: [],
            selectedNotePath: nil
        )
        model.applyTextConversion(conversion, destination: .replaceWithTextBox)

        XCTAssertTrue(try XCTUnwrap(model.page).strokes().isEmpty, "Replace with text box should remove the selected strokes")
        XCTAssertTrue(try XCTUnwrap(model.board).objects().contains(where: { $0.kind == InkObjectKind.text }))
    }

    // MARK: - 5. Flow 5: Speech models -> Pause download & Free up space

    func testModelStorageErrorDetectsOutOfSpaceErrorsAndMessages() {
        let cocoaOutOfSpace = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError)
        XCTAssertTrue(ModelStorageError.isStorageFailure(cocoaOutOfSpace))

        let posixNoSpace = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOSPC))
        XCTAssertTrue(ModelStorageError.isStorageFailure(posixNoSpace))

        XCTAssertTrue(ModelStorageError.isStorageFailure(message: "Failed to write model: No space left on device"))
        XCTAssertTrue(ModelStorageError.isStorageFailure(message: "Insufficient storage available"))
        XCTAssertFalse(ModelStorageError.isStorageFailure(message: "HTTP 503 service unavailable"))
    }

    func testSpeechModelDownloadManagerPauseResumeAndStop() {
        let manager = SpeechModelDownloadManager()
        let resumeBytes = Data("resume-token".utf8)
        manager.setRecordForTesting(SpeechDownloadRecord(
            id: "small.en",
            kind: .speech,
            bytes: 120_000_000,
            total: 466_000_000,
            phase: .downloading,
            resumeData: resumeBytes
        ))
        XCTAssertTrue(manager.hasActiveDownloads)

        manager.pause(id: "small.en", library: nil)
        let paused = manager.record(for: "small.en")
        XCTAssertEqual(paused?.phase, .paused)
        XCTAssertEqual(paused?.bytes, 120_000_000)
        XCTAssertEqual(paused?.resumeData, resumeBytes)
        XCTAssertFalse(manager.hasActiveDownloads)

        manager.stop(id: "small.en", library: nil)
        XCTAssertNil(manager.record(for: "small.en"))
    }

    // MARK: - 6. Flow 13: Share extension -> Save to folder & Add to a note… (App Lock aware)

    func testSharedInboxEnqueueTakeAllAndExpiration() {
        let defaults = UserDefaults(suiteName: suiteName)!
        let now = Date()
        let stale = SharedInboxItem(
            createdAt: now.addingTimeInterval(-48 * 60 * 60),
            content: .text("Old"),
            destination: .saveToFolder("")
        )
        let fresh = SharedInboxItem(
            createdAt: now,
            content: .webURL("https://example.org/lab"),
            destination: .saveToFolder("Research")
        )
        XCTAssertTrue(SharedInbox.enqueue(stale, in: defaults))
        XCTAssertTrue(SharedInbox.enqueue(fresh, in: defaults))

        let taken = SharedInbox.takeAll(now: now, from: defaults)
        XCTAssertEqual(taken, [fresh])
        XCTAssertEqual(SharedInbox.takeAll(now: now, from: defaults), [], "Queue must be drained after takeAll")
    }

    func testShareInboxHandlerSaveToFolderAndAddToNote() throws {
        let backend = StubLibraryBackend()
        let research = try backend.createFolder(in: "", name: "Research")
        let targetNote = try backend.createNote(in: research.path, title: "Reading list")
        let opened = try backend.openNote(targetNote.path)
        try opened.setText("# Reading list\n")
        try opened.save()

        // 1. Save text to a specific folder.
        let saveText = SharedInboxItem(
            content: .text("Important quote from paper"),
            destination: .saveToFolder(research.path)
        )
        let saveOutcome = ShareInboxHandler.process(saveText, backend: backend)
        guard case .savedNote(let created) = saveOutcome else {
            return XCTFail("Expected .savedNote, got \(saveOutcome)")
        }
        XCTAssertEqual(LibraryPath.parent(created.path), research.path)
        let createdBody = try backend.openNote(created.path).text()
        XCTAssertTrue(createdBody.contains("Important quote from paper"))

        // 2. Add link to an existing note.
        let appendLink = SharedInboxItem(
            content: .webURL("https://example.org/optics"),
            destination: .addToNote(targetNote.path)
        )
        let appendOutcome = ShareInboxHandler.process(appendLink, backend: backend)
        guard case .appendedToNote(let appendedEntry) = appendOutcome else {
            return XCTFail("Expected .appendedToNote, got \(appendOutcome)")
        }
        XCTAssertEqual(appendedEntry.path, targetNote.path)
        let updatedBody = try backend.openNote(targetNote.path).text()
        XCTAssertTrue(updatedBody.contains("https://example.org/optics"))

        // 3. Add to a note with nil path requests the in-app note picker.
        let pickNote = SharedInboxItem(
            content: .text("Pick later"),
            destination: .addToNote(nil)
        )
        XCTAssertEqual(ShareInboxHandler.process(pickNote, backend: backend), .needsNotePicker(pickNote))
    }

    func testShareInboxCatalogRedactsNotesWhenAppLockIsActive() throws {
        let defaults = UserDefaults(suiteName: suiteName)!
        let backend = StubLibraryBackend()
        _ = try backend.createNote(in: "", title: "Private diary")

        let lockedCatalog = ShareInboxHandler.publishCatalog(from: backend, locked: true, to: defaults)
        XCTAssertTrue(lockedCatalog.isLocked)
        XCTAssertTrue(lockedCatalog.notes.isEmpty, "Locked catalog must not expose private note titles")

        let unlockedCatalog = ShareInboxHandler.publishCatalog(from: backend, locked: false, to: defaults)
        XCTAssertFalse(unlockedCatalog.isLocked)
        XCTAssertTrue(unlockedCatalog.notes.contains(where: { $0.title == "Private diary" }))

        let readBack = SharedLibraryCatalog.read(from: defaults)
        XCTAssertEqual(readBack.notes, unlockedCatalog.notes)
    }

    func testSharedInboxStagesAndCleansUpFiles() throws {
        let container = try makeTempDir()
        let source = try makeTempFile(name: "Diagram.pdf", data: Data("%PDF-1.4".utf8))
        let staged = try XCTUnwrap(SharedInbox.stageFile(from: source, containerURL: container))
        XCTAssertEqual(staged.fileName, "Diagram.pdf")

        let stagedURL = try XCTUnwrap(SharedInbox.stagedFileURL(for: staged.relativePath, containerURL: container))
        XCTAssertTrue(FileManager.default.fileExists(atPath: stagedURL.path))

        SharedInbox.removeStagedFile(relativePath: staged.relativePath, containerURL: container)
        XCTAssertNil(SharedInbox.stagedFileURL(for: staged.relativePath, containerURL: container))
    }
}
