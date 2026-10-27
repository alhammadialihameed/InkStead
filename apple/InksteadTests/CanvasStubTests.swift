// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// The M4 canvas parts that run without a device: the stub's layers, objects
/// and handwriting blocks, the text box diff, ruler digits and image import.
final class CanvasStubTests: XCTestCase {
    private var library: StubLibraryBackend!
    private var notebook: NotebookBackend!
    private var page: PageBackend!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Canvas")
        notebook = try library.openNotebook(id: item.id)
        let first = try XCTUnwrap(try notebook.pages().first)
        page = try notebook.openPage(id: first.id)
    }

    private var board: CanvasPageBackend { page as! CanvasPageBackend }
    private var book: CanvasNotebookBackend { notebook as! CanvasNotebookBackend }

    // MARK: Layers

    func testNotebookStartsWithOneLayerAndAddsAbove() throws {
        let pageID = try page.summary().id
        let before = try book.layers(pageID: pageID)
        XCTAssertEqual(before.count, 1)
        let added = try XCTUnwrap(try book.addLayer(name: "Notes", above: before[0].id, pageID: pageID))
        let after = try book.layers(pageID: pageID)
        XCTAssertEqual(after.map(\.id), [before[0].id, added.id])
        XCTAssertEqual(after.last?.name, "Notes")
    }

    // MARK: Objects

    func testTextBoxCanBeAddedAndDeleted() throws {
        let json = #"{"type":"text","x":40,"y":60,"w":200,"h":-1,"rot":0,"md":"Hello"}"#
        let object = try board.addObject(json: json)
        XCTAssertEqual(object.kind, .text)
        XCTAssertEqual(try board.objects().map(\.id), [object.id])
        XCTAssertEqual(try board.objectText(object.id, cell: nil), "Hello")

        let change = try page.delete(ids: [object.id])
        XCTAssertEqual(change.removedObjects, [object.id])
        XCTAssertTrue(try board.objects().isEmpty)

        _ = try page.undo()
        XCTAssertEqual(try board.objects().map(\.id), [object.id])
    }

    func testCheckboxKeepsItsContractFields() throws {
        let json = #"{"type":"checkbox","x":10,"y":10,"w":20,"h":20,"rot":0,"checked":false,"label":[],"task":{"due":null}}"#
        let object = try board.addObject(json: json)
        XCTAssertEqual(object.kind, .checkbox)
        let fields = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(object.json.utf8)) as? [String: Any])
        for key in ["type", "id", "layer", "z", "x", "y", "w", "h", "rot", "checked", "label", "task"] {
            XCTAssertNotNil(fields[key], key)
        }
    }

    // MARK: Handwriting blocks

    func testInkBlockOpensAsAPageAndKeepsItsSize() throws {
        let block = try library.createInkBlock(notePath: "Biology/Cells.md", width: 600, height: 200, background: "lined")
        XCTAssertTrue(block.inkjPath.hasPrefix("Biology/_ink/Cells-"))
        XCTAssertTrue(block.svgPath.hasSuffix(".svg"))
        XCTAssertTrue(block.embed.contains(".svg"))

        let blockPage = try library.openInkBlock(inkjPath: block.inkjPath)
        let stroke = try blockPage.addStroke(
            style: InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2),
            points: [
                InkSample(x: 10, y: 10, pressure: 0.5, altitude: 1, azimuth: 0, tMs: 0),
                InkSample(x: 80, y: 40, pressure: 0.5, altitude: 1, azimuth: 0, tMs: 16),
            ]
        )
        try blockPage.save()
        let again = try library.openInkBlock(inkjPath: block.inkjPath)
        XCTAssertEqual(try again.strokes().map(\.id), [stroke.id])

        try library.setInkBlockSize(inkjPath: block.inkjPath, width: 600, height: 360)
        XCTAssertEqual(StubInkBlocks.sizes[block.inkjPath], CGSize(width: 600, height: 360))
    }

    // MARK: Text box edits

    func testDiffFindsTheSmallestEdit() {
        let (range, text) = TextEditDiff.diff("Hello world", "Hello brave world")
        XCTAssertEqual(range, NSRange(location: 6, length: 0))
        XCTAssertEqual(text, "brave ")
    }

    func testDiffKeepsSurrogatePairsWhole() {
        let (range, text) = TextEditDiff.diff("a😀b", "a😁b")
        XCTAssertEqual(range, NSRange(location: 1, length: 2))
        XCTAssertEqual(text, "😁")
    }

    func testDiffOfArabicDeletion() {
        let (range, text) = TextEditDiff.diff("مرحبا بك", "مرحبا")
        XCTAssertEqual(range, NSRange(location: 5, length: 3))
        XCTAssertEqual(text, "")
    }

    // MARK: Ruler

    func testRulerUsesEasternArabicDigitsWhenAsked() {
        XCTAssertEqual(RulerLabels.number(120, eastern: true), "١٢٠")
        XCTAssertEqual(RulerLabels.decimal(2.5, eastern: true), "٢٫٥")
        XCTAssertEqual(RulerLabels.number(120, eastern: false), "120")
    }

    // MARK: Images

    func testImageImportGivesAPointSize() throws {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 400, height: 200), format: {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return format
        }())
        let png = renderer.pngData { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 200))
        }
        let prepared = try XCTUnwrap(ImageImport.prepare(png, ext: "png", original: true, stripLocation: true))
        XCTAssertEqual(prepared.ext, "png")
        XCTAssertEqual(prepared.size.width, 200, accuracy: 0.5)
        XCTAssertEqual(prepared.size.height, 100, accuracy: 0.5)
    }

    func testImageImportRejectsNonImages() {
        XCTAssertNil(ImageImport.prepare(Data("not an image".utf8), ext: "png", original: true, stripLocation: true))
    }
}
