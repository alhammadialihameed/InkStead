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

    /// The M2 flow of the library and the Markdown editor: create, edit,
    /// save, list, search, link, trash and restore.
    func testNoteRoundTrip() throws {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-test-\(UUID().uuidString)", isDirectory: true)
        let cache = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-index-\(UUID().uuidString)", isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: cache)
        }
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)

        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        _ = try library.attachIndex(cacheDir: cache.path(percentEncoded: false))

        // Unique names: without the core this is the app's shared stub library.
        let courses = try library.createFolder(in: "", name: "Courses \(UUID().uuidString.prefix(6))")
        XCTAssertEqual(courses.kind, .folder)
        let cells = try library.createNote(in: courses.path, title: "Cells")
        XCTAssertEqual(cells.path, courses.path + "/Cells.md")
        XCTAssertEqual(cells.name, "Cells")

        let note = try library.openNote(cells.path)
        try note.setText("# Cells\n\nThe membrane is thin. #biology\n")
        try note.save()

        let other = try library.createNote(in: courses.path, title: "Index")
        let index = try library.openNote(other.path)
        try index.setText("See [[Cells]].\n")
        try index.save()
        _ = try library.reindex()

        XCTAssertEqual(try library.listFolder(courses.path, sort: SortSpec()).map(\.name), ["Cells", "Index"])
        XCTAssertEqual(try library.resolveLink("Cells", from: other.path), cells.path)
        XCTAssertEqual(try library.backlinks(cells.path).map(\.sourcePath), [other.path])
        XCTAssertTrue(try library.search("membrane", limit: 10).contains { $0.path == cells.path })
        XCTAssertTrue(try library.tags().contains { $0.tag == "biology" })
        XCTAssertFalse(library.markdownSpans(note.text()).filter { $0.kind == .heading }.isEmpty)
        XCTAssertTrue(library.markdownHTML(note.text(), notePath: cells.path).contains("membrane"))

        let trashed = try library.trash(cells.path)
        XCTAssertThrowsError(try library.item(cells.path))
        XCTAssertTrue(try library.listTrash().contains { $0.id == trashed.id })
        let restored = try library.restoreTrash(id: trashed.id)
        XCTAssertEqual(restored.path, cells.path)
    }
}
