// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Rotating pages on the iPad and iPhone (docs/spec/tools/rotate-pages.md): Rotate right turns
/// every selected page (T1), a turned portrait page shows as landscape (T2), a touch on a turned
/// page reaches the core in page coordinates (T3), and the toast's Undo turns the pages back (T4).
final class PageRotateTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryBackend!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-rotate-\(UUID().uuidString)", isDirectory: true)
        library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let id = try library.createNotebook(title: "Rotate").id
        model = try NotebookEditorModel(library: library, notebookID: id)
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        }
        canvas = InkCanvasView(frame: window.bounds)
        window.addSubview(canvas)
        model.attach(canvas, appearance: appearance)
        canvas.layoutIfNeeded()
        window.isHidden = false
    }

    override func tearDownWithError() throws {
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    private func rotation(of id: String) -> Int? {
        model.pages.first { $0.id == id }?.rotation
    }

    func testRotateRightTurnsEverySelectedPage() throws {
        model.addPage(template: "lined")
        XCTAssertGreaterThanOrEqual(model.pages.count, 2)
        let ids = model.pages.prefix(2).map(\.id)
        model.rotatePages([ids[1]], quarters: 1)
        model.rotatePages(ids, quarters: 1)
        XCTAssertEqual(rotation(of: ids[0]), 90)
        XCTAssertEqual(rotation(of: ids[1]), 180, "each page turns from its own rotation")
        XCTAssertEqual(model.toast?.message, L10n.tr("\(2) pages turned"))
        model.rotatePages([ids[0]], quarters: -1)
        XCTAssertEqual(rotation(of: ids[0]), 0)
        XCTAssertEqual(model.toast?.message, L10n.tr("Page \(1) turned"))
    }

    func testATurnedPortraitPageShowsAsLandscape() throws {
        let a4 = Units.a4
        let page = InkPageInfo(id: "p-1", index: 0, template: "lined", width: a4.width, height: a4.height,
                               bookmarked: false, modifiedMs: 0, rotation: 90)
        XCTAssertEqual(page.shownSize, CGSize(width: a4.height, height: a4.width))
        XCTAssertEqual(InkPageTurn(rotation: 180, size: a4).shownSize, a4)
        XCTAssertEqual(InkPageTurn(rotation: -90, size: a4).rotation, 270)
        XCTAssertEqual(InkPageTurn.turned(270, by: 1), 0)

        // The live page on the canvas: its slot is landscape, the page view keeps its own size.
        let id = try XCTUnwrap(model.currentPage?.id)
        model.rotatePages([id], quarters: 1)
        canvas.layoutIfNeeded()
        XCTAssertEqual(canvas.pageView.bounds.size, canvas.pageSize)
        XCTAssertEqual(canvas.pageView.frame.width, canvas.pageSize.height, accuracy: 0.5)
        XCTAssertEqual(canvas.pageView.frame.height, canvas.pageSize.width, accuracy: 0.5)
    }

    func testATouchOnATurnedPageLandsInPageCoordinates() throws {
        let id = try XCTUnwrap(model.currentPage?.id)
        model.rotatePages([id], quarters: 1)
        canvas.layoutIfNeeded()
        let slot = canvas.pageView.frame
        let turn = InkPageTurn(rotation: 90, size: canvas.pageSize)
        for p in [CGPoint(x: 0, y: 0), CGPoint(x: 100, y: 200), CGPoint(x: 400, y: 700)] {
            // Where the page point shows in the flow: the slot's corner plus the core's turn.
            let shown = p.applying(turn.toView)
            let inFlow = CGPoint(x: slot.minX + shown.x, y: slot.minY + shown.y)
            let back = canvas.flowView.convert(inFlow, to: canvas.pageView)
            XCTAssertEqual(back.x, p.x, accuracy: 0.5)
            XCTAssertEqual(back.y, p.y, accuracy: 0.5)
            let roundTrip = shown.applying(turn.toPage)
            XCTAssertEqual(roundTrip.x, p.x, accuracy: 0.001)
            XCTAssertEqual(roundTrip.y, p.y, accuracy: 0.001)
        }
    }

    func testFullWidthStrokeCoordinatesSurviveResizeAndRotation() throws {
        let id = try XCTUnwrap(model.currentPage?.id)
        canvas.fillsPaperWidth = true
        for size in [CGSize(width: 402, height: 874), CGSize(width: 1180, height: 820), CGSize(width: 820, height: 1180)] {
            canvas.frame = CGRect(origin: .zero, size: size)
            canvas.refit()
            canvas.layoutIfNeeded()
            let slot = canvas.pageView.convert(canvas.pageView.bounds, to: canvas)
            XCTAssertEqual(slot.minX, 0, accuracy: 1)
            XCTAssertEqual(slot.width, size.width, accuracy: 1)
            let turn = canvas.pageTurn
            for fraction: CGFloat in [0.02, 0.5, 0.98] {
                let touch = CGPoint(x: size.width * fraction, y: slot.minY + slot.height * 0.3)
                let expected = CGPoint(x: turn.shownSize.width * fraction, y: turn.shownSize.height * 0.3)
                    .applying(turn.toPage)
                let page = canvas.pageView.convert(touch, from: canvas)
                XCTAssertEqual(page.x, expected.x, accuracy: 1)
                XCTAssertEqual(page.y, expected.y, accuracy: 1)
            }
            model.rotatePages([id], quarters: 1)
        }
    }

    func testUndoTurnsThePagesBack() throws {
        let id = try XCTUnwrap(model.currentPage?.id)
        model.rotatePages([id], quarters: -1)
        XCTAssertEqual(rotation(of: id), 270)
        let undo = try XCTUnwrap(model.toast?.perform)
        undo()
        XCTAssertEqual(rotation(of: id), 0)
        canvas.layoutIfNeeded()
        XCTAssertEqual(canvas.pageView.transform, .identity)
    }

    /// A turn does not change a page's modification time, so the thumbnail cache must tell the
    /// turned page from the unturned one, or the overview keeps the old thumbnail (#393).
    func testATurnedPageGetsAThumbnailOfItsOwn() {
        let cache = ThumbnailCache()
        let a4 = Units.a4
        let page = InkPageInfo(id: "p-1", index: 0, template: "lined", width: a4.width, height: a4.height,
                               bookmarked: false, modifiedMs: 5, rotation: 0)
        let drawn = expectation(description: "thumbnail")
        cache.load(page, size: CGSize(width: 40, height: 56), background: .white, line: .lightGray, svg: { nil }) { _ in drawn.fulfill() }
        wait(for: [drawn], timeout: 5)
        XCTAssertNotNil(cache.cached(page))
        var turned = page
        turned.rotation = 90
        XCTAssertNil(cache.cached(turned))
    }
}
