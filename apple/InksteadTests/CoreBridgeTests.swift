// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

final class CoreBridgeTests: XCTestCase {
    func testCoreVersionIsNotEmpty() {
        let version = CoreBridge.version()
        XCTAssertFalse(version.isEmpty)
        if CoreBridge.isLinked {
            XCTAssertNotEqual(version, CoreBridge.stubVersion, "a linked core must report its own version")
        } else {
            XCTAssertEqual(version, CoreBridge.stubVersion)
        }
    }

    /// The same flow the editor uses, against the real core when it is linked
    /// (in a temporary library folder) and against the stub otherwise.
    func testNotebookRoundTrip() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        XCTAssertEqual(library.isStub, !CoreBridge.isLinked)
        XCTAssertFalse(library.builtinTemplates().isEmpty)
        for name in ["blank", "lined", "dotted", "grid"] {
            XCTAssertTrue(library.builtinTemplates().contains(name), name)
        }
        XCTAssertFalse(try library.penPresets().isEmpty)

        let item = try library.createNotebook(title: "Round trip \(UUID().uuidString.prefix(6))")
        let notebook = try library.openNotebook(id: item.id)
        let pages = try notebook.pages()
        XCTAssertFalse(pages.isEmpty)

        let page = try notebook.openPage(id: pages[0].id)
        let points = (0..<40).map { i in
            InkSample(x: 60 + Float(i) * 3, y: 80 + Float(i), pressure: 0.5, altitude: 1.0, azimuth: 0.5, tMs: UInt32(i * 4))
        }
        let style = InkStyle(tool: .fountain, color: "#1F5FBFFF", width: 2)
        let live = library.strokeOutline(style: style, points: points)
        XCTAssertGreaterThan(live.count, 6)

        let stroke = try page.addStroke(style: style, points: points)
        XCTAssertGreaterThan(stroke.outline.count, 6)
        XCTAssertFalse(stroke.bbox.isEmpty)
        XCTAssertEqual(try page.strokes().count, 1)
        XCTAssertTrue(page.canUndo())

        try page.save()
        let svg = try notebook.pageSVG(pageID: pages[0].id)
        let image = try XCTUnwrap(SVGImage(svg), "the page preview must be readable SVG")
        XCTAssertGreaterThan(image.viewBox.width, 0)
        XCTAssertFalse(image.shapes.isEmpty)
    }
}
