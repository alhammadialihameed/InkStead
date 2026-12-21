// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// #1223: "Image added" shows only once the page with the image is saved, and a page that fails to save is
/// written again on the next save instead of being forgotten.
@MainActor
final class ImageAddedTests: XCTestCase {
    private var model: NotebookEditorModel!
    private var store: StubPageStore!

    override func setUpWithError() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Photos")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
        store = try XCTUnwrap(model.page as? StubPageBackend).store
    }

    private var png: Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: 40, height: 20), format: format).pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 20))
        }
    }

    /// Lets the saves' replies on the main queue run.
    private func settle() {
        model.flushSaves()
        let replied = expectation(description: "main queue")
        DispatchQueue.main.async { replied.fulfill() }
        wait(for: [replied], timeout: 2)
    }

    func testImageAddedShowsOnlyOnceThePageIsSaved() {
        XCTAssertNil(model.toast)

        model.insertImage(data: png, ext: "png")
        XCTAssertNotEqual(model.toast?.message, CanvasL10n.tr("Image added"), "said Image added before the page was saved")
        settle()

        XCTAssertEqual(store.saves, 1)
        XCTAssertEqual(model.toast?.message, CanvasL10n.tr("Image added"))
    }

    func testAnImageOnAPageThatFailsToSaveSaysSoAndIsSavedNextTime() {
        store.failingSaves = 1

        model.insertImage(data: png, ext: "png")
        settle()

        XCTAssertEqual(store.saves, 0)
        XCTAssertNotEqual(model.toast?.message, CanvasL10n.tr("Image added"), "said Image added while nothing was saved")
        XCTAssertNotNil(model.errorMessage)

        settle()
        XCTAssertEqual(store.saves, 1, "the page with the image was never written again")
    }
}
