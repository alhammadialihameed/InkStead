// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Photos and scans wait until they're safely in a note. Every test uses a drafts folder of its own, made-up
/// pictures and the in-memory library: never the app's own drafts or a real library.
@MainActor
final class CaptureDraftsTests: XCTestCase {
    private var folder: URL!
    private var drafts: CaptureDrafts!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("capture-drafts-\(UUID().uuidString)", isDirectory: true)
        drafts = CaptureDrafts(folder: folder)
        StubEncryptionState.shared.reset()
    }

    override func tearDown() async throws {
        StubEncryptionState.shared.reset()
        try? FileManager.default.removeItem(at: folder)
    }

    private func picture(_ color: UIColor = .systemTeal, size: CGSize = CGSize(width: 40, height: 30)) -> UIImage {
        UIGraphicsImageRenderer(size: size).image { context in
            color.setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
    }

    // MARK: The camera

    /// The photo is kept before it's passed on, so nothing after it can lose it.
    func testTheCameraKeepsThePhotoBeforePassingItOn() throws {
        let library = StubLibraryBackend()
        let context = try XCTUnwrap(CaptureDraftContext.make(library: library, target: .today))
        var seen: CapturedPhoto?
        var keptWhenPassedOn: CaptureDraftRecord?
        let camera = CameraPicker(draft: context, drafts: drafts) { photo in
            seen = photo
            keptWhenPassedOn = photo.draftID.flatMap(self.drafts.record)
        }
        camera.take(picture())
        let photo = try XCTUnwrap(seen)
        let kept = try XCTUnwrap(keptWhenPassedOn, "the photo was only in memory")
        XCTAssertEqual(kept.target, .today)
        XCTAssertEqual(kept.libraryID, library.encryptionLibraryID)
        XCTAssertEqual(try drafts.data(XCTUnwrap(kept.file), in: kept.id), photo.data, "the kept bytes are the photo's")
    }

    /// No picture: nothing is passed on, and the person is told.
    func testACameraWithoutAPictureSaysSo() {
        var picked = false
        var problem: String?
        let camera = CameraPicker(draft: nil, drafts: drafts, onPick: { _ in picked = true }, onProblem: { problem = $0 })
        camera.take(nil)
        XCTAssertFalse(picked)
        XCTAssertNotNil(problem)
        XCTAssertTrue(drafts.all().isEmpty)
    }

    /// A library with encryption set up gets no plain draft: the photo stays in memory only, as before.
    func testAnEncryptedLibraryKeepsNoPlainDraft() throws {
        let library = StubLibraryBackend()
        _ = try library.setUpEncryption(password: "Made-up test password 7!", recoveryCode: false)
        XCTAssertNil(CaptureDraftContext.make(library: library, target: .today))
        let session = ScanSession(origin: .library(folder: ""), library: library, drafts: drafts)
        XCTAssertFalse(session.keepsDraft)
        XCTAssertTrue(drafts.all().isEmpty)
    }

    /// An encryption setting that can't be read is never taken for "off": nothing is kept on disk.
    func testAnUnreadableEncryptionSettingKeepsNoPlainDraft() async {
        let library = StubLibraryBackend()
        StubEncryptionState.shared.statusFails = true
        XCTAssertFalse(CaptureDrafts.mayKeep(library: library), "an unreadable setting was taken for off")
        XCTAssertNil(CaptureDraftContext.make(library: library, target: .today))
        let session = ScanSession(origin: .library(folder: ""), library: library, drafts: drafts)
        XCTAssertFalse(session.keepsDraft)
        await session.add([picture()], findEdges: false)
        XCTAssertNil(session.draftID)
        XCTAssertTrue(drafts.all().isEmpty)
        XCTAssertTrue(drafts.unreadable().isEmpty)
    }

    // MARK: Keeping and removing

    /// A draft whose record can't be read is listed, never hidden, and can be removed.
    func testADraftThatCantBeReadIsListed() throws {
        let id = try drafts.keepPhoto(Data([5]), ext: "jpg", libraryID: "lib", target: .today)
        try Data("not a record".utf8).write(to: drafts.draftFolder(id).appendingPathComponent("draft.json"))
        XCTAssertTrue(drafts.all().isEmpty)
        XCTAssertEqual(drafts.unreadable(), [id], "a draft that can't be read was hidden")
        try drafts.remove(id)
        XCTAssertTrue(drafts.unreadable().isEmpty)
    }

    /// Ali: nothing expires or goes on its own, however old or however many.
    func testWaitingItemsNeverGoOnTheirOwn() throws {
        let longAgo = Date(timeIntervalSinceNow: -10 * 365 * 24 * 3600)
        let ids = try (0..<30).map { index in
            try drafts.keepPhoto(Data([UInt8(index)]), ext: "jpg", libraryID: "lib", target: .today, now: longAgo)
        }
        let again = CaptureDrafts(folder: folder)
        XCTAssertEqual(Set(again.all().map(\.id)), Set(ids), "a waiting photo was removed on its own")
        XCTAssertEqual(again.all(libraryID: "lib").count, 30)
    }

    /// Remove is the person's, and never while the item is being added to a note.
    func testRemoveWaitsForARunningSave() throws {
        let id = try drafts.keepPhoto(Data([1, 2, 3]), ext: "jpg", libraryID: "lib", target: .today)
        drafts.beginSaving(id)
        XCTAssertThrowsError(try drafts.remove(id))
        XCTAssertNotNil(drafts.record(id), "removed during its save")
        drafts.endSaving(id)
        try drafts.remove(id)
        XCTAssertNil(drafts.record(id))
    }

    /// A proven save removes only that draft.
    func testFinishRemovesOnlyThatDraft() throws {
        let a = try drafts.keepPhoto(Data([1]), ext: "jpg", libraryID: "lib", target: .today)
        let b = try drafts.keepPhoto(Data([2]), ext: "jpg", libraryID: "lib", target: .notebook(id: "n", pageID: nil))
        drafts.finish(a)
        XCTAssertNil(drafts.record(a))
        XCTAssertNotNil(drafts.record(b))
    }

    /// Drafts are protected while the device is locked and stay out of backups.
    func testDraftsAreProtectedAndNotBackedUp() throws {
        let id = try drafts.keepPhoto(Data([9]), ext: "jpg", libraryID: "lib", target: .today)
        let excluded = try folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup
        XCTAssertEqual(excluded, true)
        let record = try XCTUnwrap(drafts.record(id))
        let file = drafts.draftFolder(id).appendingPathComponent(try XCTUnwrap(record.file))
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path(percentEncoded: false))
        if let protection = attributes[.protectionKey] as? FileProtectionType {
            XCTAssertEqual(protection, .complete)
        }
    }

    // MARK: Adding again

    /// Today's photo goes into the notebook already made for it, not into another new one.
    func testAWaitingTodayPhotoGoesIntoTheNotebookMadeForIt() throws {
        let library = StubLibraryBackend()
        let made = try XCTUnwrap(library.knowledge).quickCapture(kind: "notebook", via: "app")
        let data = try XCTUnwrap(picture().jpegData(compressionQuality: 0.9))
        let id = try drafts.keepPhoto(data, ext: "jpg", libraryID: library.encryptionLibraryID, target: .today)
        try drafts.setMadeNotebook(made.path, for: id)
        let before = try library.listFolder(LibraryPath.parent(made.path), sort: SortSpec()).count
        guard case .added = try CaptureRetry.add(XCTUnwrap(drafts.record(id)), library: library, drafts: drafts, open: OpenNotebooks()) else {
            return XCTFail("not added")
        }
        XCTAssertEqual(try library.listFolder(LibraryPath.parent(made.path), sort: SortSpec()).count, before, "another notebook was made")
        XCTAssertNil(drafts.record(id), "the draft stays after a proven save")
        let notebook = try library.openNotebook(id: XCTUnwrap(made.notebookID))
        let page = try XCTUnwrap(notebook.openPage(id: XCTUnwrap(notebook.pages().first).id) as? CanvasPageBackend)
        XCTAssertEqual(try page.objects().filter { $0.kind == .image }.count, 1)
    }

    /// Add never writes a notebook that's open in an editor: its next save would put its own page back over the photo.
    func testAddWaitsWhileTheNotebookIsOpen() throws {
        let library = StubLibraryBackend()
        let book = try library.createNotebook(title: "Lab")
        let data = try XCTUnwrap(picture().jpegData(compressionQuality: 0.9))
        let id = try drafts.keepPhoto(data, ext: "jpg", libraryID: library.encryptionLibraryID, target: .notebook(id: book.id, pageID: nil))
        let open = OpenNotebooks()
        open.opened(book.id)
        XCTAssertThrowsError(try CaptureRetry.add(XCTUnwrap(drafts.record(id)), library: library, drafts: drafts, open: open)) { error in
            guard case CaptureRetry.Failure.notebookOpen = error else { return XCTFail("added to an open notebook: \(error)") }
        }
        XCTAssertNotNil(drafts.record(id), "the draft went while the photo isn't in the notebook")
        let notebook = try library.openNotebook(id: book.id)
        let page = try XCTUnwrap(notebook.openPage(id: XCTUnwrap(notebook.pages().first).id) as? CanvasPageBackend)
        XCTAssertEqual(try page.objects().filter { $0.kind == .image }.count, 0)
        // Closed again: Add works.
        open.closed(book.id)
        XCTAssertNoThrow(try CaptureRetry.add(XCTUnwrap(drafts.record(id)), library: library, drafts: drafts, open: open))
        XCTAssertNil(drafts.record(id))
    }

    /// An editor counts its notebook as open while it lives.
    func testAnEditorMarksItsNotebookOpen() throws {
        let library = StubLibraryBackend()
        let book = try library.createNotebook(title: "Open one")
        var model: NotebookEditorModel? = try NotebookEditorModel(library: library, notebookID: book.id)
        XCTAssertTrue(OpenNotebooks.shared.isOpen(book.id))
        _ = model
        model = nil
        XCTAssertFalse(OpenNotebooks.shared.isOpen(book.id))
    }

    /// An editor whose setup fails, while another editor has the same notebook open, leaves it counted as open, so
    /// Add stays refused. Through the real editor, with a page list that can't be read.
    func testAFailedEditorLeavesTheNotebookOpen() throws {
        let library = StubLibraryBackend()
        let book = try library.createNotebook(title: "Two windows")
        let first = try NotebookEditorModel(library: library, notebookID: book.id)
        let stub = try XCTUnwrap(library.openNotebook(id: book.id) as? StubNotebookBackend)
        stub.failsPages = true
        XCTAssertThrowsError(try NotebookEditorModel(library: library, notebookID: book.id))
        stub.failsPages = false
        XCTAssertTrue(OpenNotebooks.shared.isOpen(book.id), "a failed editor closed another editor's notebook")
        let data = try XCTUnwrap(picture().jpegData(compressionQuality: 0.9))
        let id = try drafts.keepPhoto(data, ext: "jpg", libraryID: library.encryptionLibraryID, target: .notebook(id: book.id, pageID: nil))
        XCTAssertThrowsError(try CaptureRetry.add(XCTUnwrap(drafts.record(id)), library: library, drafts: drafts))
        XCTAssertNotNil(drafts.record(id))
        _ = first
    }

    /// The made note can't be opened, but isn't gone: Add refuses, and no second quick note is made.
    func testANoteThatCantBeOpenedIsNotMadeAgain() throws {
        let library = StubLibraryBackend()
        let made = try XCTUnwrap(library.knowledge).quickCapture(kind: "notebook", via: "app")
        let data = try XCTUnwrap(picture().jpegData(compressionQuality: 0.9))
        let id = try drafts.keepPhoto(data, ext: "jpg", libraryID: library.encryptionLibraryID, target: .today)
        try drafts.setMadeNotebook(made.path, notebookID: made.notebookID, for: id)
        let before = try library.listFolder(LibraryPath.parent(made.path), sort: SortSpec()).count
        library.openNotebookFailure = StubError.invalid("can't read the notebook")
        XCTAssertThrowsError(try CaptureRetry.add(XCTUnwrap(drafts.record(id)), library: library, drafts: drafts, open: OpenNotebooks()))
        library.openNotebookFailure = nil
        XCTAssertEqual(try library.listFolder(LibraryPath.parent(made.path), sort: SortSpec()).count, before, "a second quick note was made")
        XCTAssertNotNil(drafts.record(id))
        XCTAssertTrue(StubError.notFound("x").isNotFound)
        XCTAssertFalse(StubError.invalid("x").isNotFound)
    }

    /// An older waiting photo with only the quick note's path: a lookup that fails, but not with "not found", refuses
    /// too. No second quick note is made.
    func testAnOlderPhotoWhoseNoteCantBeLookedUpIsNotMadeAgain() throws {
        let library = StubLibraryBackend()
        let made = try XCTUnwrap(library.knowledge).quickCapture(kind: "notebook", via: "app")
        let data = try XCTUnwrap(picture().jpegData(compressionQuality: 0.9))
        let id = try drafts.keepPhoto(data, ext: "jpg", libraryID: library.encryptionLibraryID, target: .today)
        try drafts.setMadeNotebook(made.path, for: id)
        XCTAssertNil(try XCTUnwrap(drafts.record(id)).madeNotebookID, "not an older record")
        let parent = LibraryPath.parent(made.path)
        let before = try library.listFolder(parent, sort: SortSpec()).count
        library.itemFailure = StubError.invalid("can't look it up")
        XCTAssertThrowsError(try CaptureRetry.add(XCTUnwrap(drafts.record(id)), library: library, drafts: drafts, open: OpenNotebooks()))
        library.itemFailure = nil
        XCTAssertEqual(try library.listFolder(parent, sort: SortSpec()).count, before, "a second quick note was made for an older photo")
        XCTAssertNotNil(drafts.record(id))
    }

    /// The quick note made for a photo is found by its id after it was renamed; when it's gone, a new one is made.
    func testAddFindsTheMadeNoteByItsId() throws {
        let library = StubLibraryBackend()
        let made = try XCTUnwrap(library.knowledge).quickCapture(kind: "notebook", via: "app")
        let notebookID = try XCTUnwrap(made.notebookID)
        _ = try library.rename(made.path, to: "Renamed made-up note")
        let data = try XCTUnwrap(picture().jpegData(compressionQuality: 0.9))
        let id = try drafts.keepPhoto(data, ext: "jpg", libraryID: library.encryptionLibraryID, target: .today)
        try drafts.setMadeNotebook(made.path, notebookID: notebookID, for: id)
        _ = try CaptureRetry.add(XCTUnwrap(drafts.record(id)), library: library, drafts: drafts, open: OpenNotebooks())
        let notebook = try library.openNotebook(id: notebookID)
        let page = try XCTUnwrap(notebook.openPage(id: XCTUnwrap(notebook.pages().first).id) as? CanvasPageBackend)
        XCTAssertEqual(try page.objects().filter { $0.kind == .image }.count, 1, "the photo didn't go into the renamed note")
    }

    /// In the editor: "Image added" only once the page is saved, and the draft goes only then.
    @MainActor
    func testTheEditorSaysAddedOnlyAfterTheSave() throws {
        let library = StubLibraryBackend()
        let book = try library.createNotebook(title: "Camera")
        let model = try NotebookEditorModel(library: library, notebookID: book.id)
        let data = try XCTUnwrap(picture().jpegData(compressionQuality: 0.9))
        // The editor uses the app's store, so this test's made-up draft goes there, and is removed at the end.
        let shared = try CaptureDrafts.shared.keepPhoto(data, ext: "jpg", libraryID: library.encryptionLibraryID,
                                                         target: .notebook(id: book.id, pageID: nil))
        defer { try? CaptureDrafts.shared.remove(shared) }
        model.insertImage(data: data, ext: "jpg", draftID: shared, fromCamera: true)
        XCTAssertNotEqual(model.toast?.message, CanvasL10n.tr("Image added"), "added before the save")
        let saved = expectation(description: "saved")
        func poll() {
            if model.toast?.message == CanvasL10n.tr("Image added") { saved.fulfill() } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: poll)
            }
        }
        poll()
        wait(for: [saved], timeout: 5)
        XCTAssertNil(CaptureDrafts.shared.record(shared), "the draft stayed after a proven save")
    }

    /// Closing a scan whose last page was just deleted asks first: Undo still holds it, and so does the draft.
    func testDeletingTheLastPageAsksBeforeClosing() async throws {
        let session = ScanSession(origin: .library(folder: ""), library: StubLibraryBackend(), drafts: drafts)
        await session.add([picture()], findEdges: false)
        let id = try XCTUnwrap(session.draftID)
        session.delete()
        XCTAssertTrue(session.pages.isEmpty)
        XCTAssertTrue(session.closingAsks, "a deleted page was thrown away without asking")
        XCTAssertEqual(session.discardCount, 1)
        XCTAssertNotNil(drafts.record(id))
    }

    /// A photo of another library is never added here.
    func testAPhotoOfAnotherLibraryIsNeverAddedHere() throws {
        let library = StubLibraryBackend()
        let id = try drafts.keepPhoto(Data([1]), ext: "jpg", libraryID: "another library", target: .today)
        XCTAssertThrowsError(try CaptureRetry.add(XCTUnwrap(drafts.record(id)), library: library, drafts: drafts))
        XCTAssertNotNil(drafts.record(id))
    }

    /// A photo that can't be read makes no notebook.
    func testAnUnreadablePhotoMakesNoNotebook() throws {
        let library = StubLibraryBackend()
        let inbox = try XCTUnwrap(library.knowledge).quickCapture(kind: "note", via: "app")
        let before = try library.listFolder(LibraryPath.parent(inbox.path), sort: SortSpec()).count
        XCTAssertThrowsError(try PhotoCapture.notebook(with: Data([0, 1, 2]), ext: "jpg", library: library))
        XCTAssertEqual(try library.listFolder(LibraryPath.parent(inbox.path), sort: SortSpec()).count, before)
    }

    // MARK: Scans

    /// Each page is kept as it's taken, with its changes, and follows Delete and Undo.
    func testScannedPagesAreKeptAsTheyChange() async throws {
        let library = StubLibraryBackend()
        let session = ScanSession(origin: .library(folder: ""), library: library, drafts: drafts)
        await session.add([picture(.red), picture(.green), picture(.blue)], findEdges: false)
        session.select(1)
        session.rotate()
        let id = try XCTUnwrap(session.draftID, "scanned pages were only in memory")
        var record = try XCTUnwrap(drafts.record(id))
        XCTAssertEqual(record.pages.map(\.id), session.pages.map(\.id))
        XCTAssertEqual(record.pages[1].turns, session.pages[1].turns)
        XCTAssertEqual(record.libraryID, library.encryptionLibraryID)

        session.delete()
        XCTAssertEqual(try XCTUnwrap(drafts.record(id)).pages.count, 2)
        session.undo()
        record = try XCTUnwrap(drafts.record(id))
        XCTAssertEqual(record.pages.map(\.id), session.pages.map(\.id), "Undo brought back a page the draft lost")
    }

    /// A scan that wasn't saved is offered again in its own library, with the same pages and changes.
    func testAWaitingScanComesBackWithItsPages() async throws {
        let library = StubLibraryBackend()
        let first = ScanSession(origin: .library(folder: ""), library: library, drafts: drafts)
        await first.add([picture(.red), picture(.green)], findEdges: false)
        first.rotate()
        let pages = first.pages

        let next = ScanSession(origin: .library(folder: ""), library: library, drafts: drafts)
        await next.begin()
        XCTAssertNotNil(next.resumable)
        XCTAssertEqual(next.screen, .starting, "the camera opened before the question")
        await next.resumeWaiting()
        XCTAssertEqual(next.screen, .review)
        XCTAssertEqual(next.pages.map(\.id), pages.map(\.id))
        XCTAssertEqual(next.pages.map(\.turns), pages.map(\.turns))
        XCTAssertEqual(next.draftID, first.draftID, "a second draft was made")
    }

    /// a waiting scan of another library is mentioned, never added.
    func testAScanOfAnotherLibraryIsNeverOffered() async throws {
        _ = try drafts.startScan(libraryID: "another library", target: .scan(folder: "", notebookID: nil))
        let session = ScanSession(origin: .library(folder: ""), library: StubLibraryBackend(), drafts: drafts)
        await session.begin()
        XCTAssertNil(session.resumable)
        XCTAssertEqual(session.otherLibraryScans, 1)
        await session.resumeWaiting()
        XCTAssertTrue(session.pages.isEmpty)
    }

    /// Discard is the person's: the draft goes with it.
    func testDiscardRemovesTheDraft() async throws {
        let session = ScanSession(origin: .library(folder: ""), library: StubLibraryBackend(), drafts: drafts)
        await session.add([picture()], findEdges: false)
        let id = try XCTUnwrap(session.draftID)
        session.discardDraft()
        XCTAssertNil(drafts.record(id))
    }

    /// A failed save keeps the draft.
    func testAFailedScanSaveKeepsTheDraft() async throws {
        let session = ScanSession(origin: .library(folder: ""), library: StubLibraryBackend(), drafts: drafts)
        await session.add([picture()], findEdges: false)
        let id = try XCTUnwrap(session.draftID)
        session.name = ""
        let saved = await session.save()
        XCTAssertNil(saved)
        XCTAssertNotNil(drafts.record(id))
    }

    /// A page that can't be read stops the PDF: no blank page.
    func testAnUnreadablePageMakesNoBlankPage() throws {
        let good = try XCTUnwrap(picture().jpegData(compressionQuality: 0.9))
        XCTAssertThrowsError(try ScanSaver.pdfData([(good, CGSize(width: 40, height: 30)), (Data([0, 1]), CGSize(width: 40, height: 30))])) { error in
            guard case ScanSaver.Failure.unreadablePage(let index) = error else { return XCTFail("a blank page was saved: \(error)") }
            XCTAssertEqual(index, 1)
        }
        XCTAssertNoThrow(try ScanSaver.pdfData([(good, CGSize(width: 40, height: 30))]))
    }
}
