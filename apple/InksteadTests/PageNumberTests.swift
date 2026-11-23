// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// The page number bottom right (PAG-09) says the page a jump opened, as the title bar does: after
/// opening page 2 from the overview it said "1 / 4". The label fades 2 s after it shows, so this
/// reads its text here rather than from a UI test.
final class PageNumberTests: XCTestCase {
    private var folder: URL!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-pagenumber-\(UUID().uuidString)", isDirectory: true)
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let id = try library.createNotebook(title: "Four pages").id
        model = try NotebookEditorModel(library: library, notebookID: id)
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        canvas = InkCanvasView(frame: window.bounds)
        window.addSubview(canvas)
        model.attach(canvas, appearance: CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground))
        canvas.layoutIfNeeded()
        window.isHidden = false
        while model.pages.count < 4 { model.addPage(template: "blank", position: .atEnd) }
        model.go(to: 0)
        canvas.layoutIfNeeded()
    }

    override func tearDownWithError() throws {
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    func testAPageOpenedFromElsewhereShowsItsNumber() throws {
        XCTAssertEqual(model.pages.count, 4)
        model.go(toPage: model.pages[1].id)
        canvas.layoutIfNeeded()
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(canvas.flowPageNumber.text, "2 / 4")
        XCTAssertEqual(canvas.flowPageNumber.alpha, 1, "it shows when the page opens")
        model.go(toPage: model.pages[3].id)
        canvas.layoutIfNeeded()
        XCTAssertEqual(canvas.flowPageNumber.text, "4 / 4")
    }
}
