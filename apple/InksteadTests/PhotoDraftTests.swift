// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// #1223: a photo from the camera waits on the device until the page with it is saved, and goes into its note the
/// next time when saving failed or the app closed first.
@MainActor
final class PhotoDraftTests: XCTestCase {
    private var library: StubLibraryBackend!
    private var root: URL!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
        root = FileManager.default.temporaryDirectory.appendingPathComponent("photo-drafts-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private var photo: Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 40, height: 20), format: format).pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
        }
    }

    private func editor() throws -> NotebookEditorModel {
        let item = try library.createNotebook(title: "Photos")
        return try NotebookEditorModel(library: library, notebookID: item.id)
    }

    private func waiting(_ model: NotebookEditorModel) -> [PhotoDraft] {
        PhotoDraft.waiting(for: .notebook(model.notebookID), library: library, root: root)
    }

    private func images(_ model: NotebookEditorModel) throws -> Int {
        try XCTUnwrap(model.page as? CanvasPageBackend).objects().filter { $0.string("src") != nil }.count
    }

    private func settle(_ model: NotebookEditorModel) {
        model.flushSaves()
        let replied = expectation(description: "main queue")
        DispatchQueue.main.async { replied.fulfill() }
        wait(for: [replied], timeout: 2)
    }

    // MARK: The camera in a notebook

    func testAPhotoWaitsUntilItsPageIsSaved() throws {
        let model = try editor()

        model.insertCameraPhoto(data: photo, ext: "png", root: root)
        XCTAssertEqual(waiting(model).count, 1, "the photo was kept nowhere before the page was saved")
        settle(model)

        XCTAssertEqual(waiting(model), [])
        XCTAssertEqual(try images(model), 1)
    }

    func testAPhotoWhosePageFailsToSaveIsStillThere() throws {
        let model = try editor()
        try XCTUnwrap(model.page as? StubPageBackend).store.failingSaves = 1

        model.insertCameraPhoto(data: photo, ext: "png", root: root)
        settle(model)

        XCTAssertEqual(waiting(model).count, 1)
    }

    func testAPhotoThatNeverGotOntoAPageIsAddedWhenTheNotebookOpens() throws {
        let model = try editor()
        // The app closed right after the photo was taken.
        XCTAssertNotNil(PhotoDraft.keep(photo, ext: "png", for: .notebook(model.notebookID), library: library, root: root))

        model.addWaitingPhotos(root: root)
        settle(model)

        XCTAssertEqual(try images(model), 1)
        XCTAssertEqual(waiting(model), [])
    }

    func testALockedPageUsesUpNoTries() throws {
        let model = try editor()
        PhotoDraft.keep(photo, ext: "png", for: .notebook(model.notebookID), library: library, root: root)
        model.togglePageLock()
        XCTAssertTrue(model.isReadOnly)
        for _ in 0...PhotoDraft.maxTries { model.addWaitingPhotos(root: root) }
        XCTAssertEqual(try images(model), 0)

        model.togglePageLock()
        model.addWaitingPhotos(root: root)
        settle(model)

        XCTAssertEqual(try images(model), 1)
        XCTAssertEqual(waiting(model), [])
    }

    func testAPhotoThatIsOnAPageAlreadyIsNotAddedAgain() throws {
        let model = try editor()
        model.insertImage(data: photo, ext: "png")
        settle(model)
        // The app closed after the save, before the draft was removed.
        PhotoDraft.keep(photo, ext: "png", for: .notebook(model.notebookID), library: library, root: root)

        model.addWaitingPhotos(root: root)
        settle(model)

        XCTAssertEqual(try images(model), 1)
        XCTAssertEqual(waiting(model), [])
    }

    func testAPhotoOfOneNotebookIsNotAddedToAnother() throws {
        let model = try editor(), other = try editor()
        PhotoDraft.keep(photo, ext: "png", for: .notebook(model.notebookID), library: library, root: root)

        other.addWaitingPhotos(root: root)

        XCTAssertEqual(try images(other), 0)
        XCTAssertEqual(waiting(model).count, 1)
    }

    func testAPhotoThatCannotBeReadDoesNotWait() throws {
        let model = try editor()
        model.insertCameraPhoto(data: Data("no picture".utf8), ext: "jpg", root: root)
        XCTAssertEqual(waiting(model), [])
    }

    func testAPhotoIsNotTriedForever() throws {
        let draft = try XCTUnwrap(PhotoDraft.keep(photo, ext: "png", for: .today, library: library, root: root))
        for _ in 0..<PhotoDraft.maxTries { XCTAssertEqual(draft.takeUp()?.data, photo) }
        XCTAssertNil(draft.takeUp())
        XCTAssertEqual(PhotoDraft.waiting(for: .today, library: library, root: root), [draft], "the photo was thrown away")
    }

    // MARK: Today

    func testAPhotoOfTodayDoesNotWaitOnceItsNotebookIsSaved() throws {
        let entry = try PhotoCapture.notebook(with: photo, ext: "png", library: library, root: root)
        XCTAssertNotNil(entry.notebookID)
        XCTAssertEqual(PhotoDraft.waiting(for: .today, library: library, root: root), [])
        XCTAssertEqual(PhotoCapture.addWaiting(library: library, root: root), [])
    }

    func testAPhotoOfTodayGoesIntoTheNotebookAlreadyMadeForIt() throws {
        let made = try XCTUnwrap(library.knowledge).quickCapture(kind: "notebook", via: "app")
        let draft = try XCTUnwrap(PhotoDraft.keep(photo, ext: "png", for: .today, library: library, root: root))
        draft.setNotebook(made)

        let added = PhotoCapture.addWaiting(library: library, root: root)

        XCTAssertEqual(added.map(\.notebookID), [made.notebookID])
        XCTAssertEqual(PhotoDraft.waiting(for: .today, library: library, root: root), [])
    }
}
