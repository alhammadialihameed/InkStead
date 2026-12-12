// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
#if canImport(InksteadCore)
import InksteadCore
#endif
@testable import Inkstead

/// The whiteboard's Lumen chrome (A16): its flag, off by default and its own, and the zoom the pill shows.
final class LumenWhiteboardTests: XCTestCase {
    func testBoardExportKeepsNegativeCoordinatesAndNeverWidensAnEmptySelection() throws {
        var options = BoardExportOptions()
        XCTAssertNil(try options.area(in: .zero))
        XCTAssertEqual(options.format, .png)
        XCTAssertTrue(options.paper)
        options.visibleOnly = true
        let view = CGRect(x: -120, y: -320, width: 400, height: 900)
        XCTAssertEqual(try options.area(in: view), view)
        XCTAssertThrowsError(try options.area(in: .zero))
    }

    #if canImport(InksteadCore)
    func testOnlyNewLumenBoardsGetDotsWithoutAnUndoStep() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        let library = try CoreBridge.openLibrary(path: temp.path(percentEncoded: false))
        let boards = try XCTUnwrap(library as? CanvasLibraryBackend)
        for enabled in [false, true] {
            let item = try boards.createWhiteboard(in: "", title: enabled ? "Dots" : "Blank")
            let id = try XCTUnwrap(item.notebookID)
            LumenBoardPaper.initialize(try library.openNotebook(id: id), enabled: enabled)
            let book = try library.openNotebook(id: id)
            let first = try XCTUnwrap(book.pages().first)
            let pages = try XCTUnwrap(book as? CanvasNotebookBackend)
            let added = try pages.addWhiteboardPage(at: 1)
            LumenBoardPaper.initialize(book, added: added, enabled: enabled)
            let created = try book.pages()
            XCTAssertEqual(created.map(\.template), Array(repeating: enabled ? "dotted" : "blank", count: 2))
            for page in created {
                XCTAssertFalse(try book.openPage(id: page.id).canUndo())
            }

            try book.setTemplate(pageID: first.id, template: "blank")
            let reopened = try NotebookEditorModel(library: library, notebookID: id)
            XCTAssertEqual(reopened.pages.first?.template, "blank")
            XCTAssertFalse(reopened.canUndo)
        }
    }

    func testCoreExportsBoardAndNegativeCrop() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let library = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let entry = try library.createWhiteboard(in: "", title: "Board")
        let book = try XCTUnwrap(library.openNotebook(id: XCTUnwrap(entry.notebookID)) as? CoreNotebookBackend)
        let page = try XCTUnwrap(book.pages().first?.id)
        let pdf = try book.boardData(page: page, area: nil, options: BoardExportOptions(format: .pdf))
        XCTAssertTrue(pdf.starts(with: Data("%PDF".utf8)))
        let crop = CGRect(x: -100, y: -50, width: 120, height: 80)
        let png = try book.boardData(page: page, area: crop, options: BoardExportOptions(visibleOnly: true, paper: false))
        XCTAssertEqual(UIImage(data: png)?.size, crop.size)
    }
    #endif

    func testTheWhiteboardHasItsOwnFlagOffByDefault() {
        XCTAssertEqual(LumenArea.whiteboard.key, "lumen.whiteboard")
        let flags = LumenFlags(defaults: UserDefaults(suiteName: "LumenWhiteboardTests")!, savedValues: [:], allOn: false, launched: [])
        XCTAssertFalse(flags.whiteboard)
        XCTAssertTrue(LumenFlags(defaults: UserDefaults(suiteName: "LumenWhiteboardTests")!, savedValues: [:], allOn: true, launched: []).whiteboard,
                      "-lumen.all turns the whiteboard on too")
        XCTAssertEqual(LumenFlags.argument(for: .whiteboard), "-lumen.whiteboard")
    }

    func testTheZoomIsTheAreaOverThePageInView() {
        XCTAssertEqual(LumenWhiteboardZoom.percent(areaWidth: 800, viewport: CGRect(x: 0, y: 0, width: 800, height: 600)), 100)
        XCTAssertEqual(LumenWhiteboardZoom.percent(areaWidth: 800, viewport: CGRect(x: -200, y: 0, width: 1600, height: 1200)), 50)
        XCTAssertEqual(LumenWhiteboardZoom.percent(areaWidth: 820, viewport: CGRect(x: 0, y: 0, width: 410, height: 300)), 200)
        XCTAssertNil(LumenWhiteboardZoom.percent(areaWidth: 800, viewport: .zero), "no zoom before the board is laid out")
        XCTAssertNil(LumenWhiteboardZoom.percent(areaWidth: 0, viewport: CGRect(x: 0, y: 0, width: 10, height: 10)))
    }

    /// The empty board's title and line are drawn on the page: at least 4.5:1 against it in every theme, with the
    /// dark theme's light page and with Dark pages.
    func testTheEmptyBoardsTextReadsOnThePage() {
        for (name, theme) in [("light", Tokens.light), ("dark", Tokens.dark), ("paper", Tokens.paper),
                              ("hcLight", Tokens.hcLight), ("hcDark", Tokens.hcDark), ("eink", Tokens.eink)] {
            for darkPages in [false, true] {
                let page = LumenBoardInk.page(theme, darkPages: darkPages)
                let ink = LumenBoardInk.colors(page: page, theme: theme)
                XCTAssertGreaterThanOrEqual(LumenBoardInk.contrast(ink.onSurface, page), 4.5, "\(name) title, dark pages \(darkPages)")
                XCTAssertGreaterThanOrEqual(LumenBoardInk.contrast(ink.onSurfaceMuted, page), 4.5, "\(name) line, dark pages \(darkPages)")
            }
        }
        // The dark theme keeps the page white: the title is the light theme's dark text, not the dark theme's white.
        let ink = LumenBoardInk.colors(page: LumenBoardInk.page(Tokens.dark, darkPages: false), theme: Tokens.dark)
        XCTAssertLessThan(LumenBoardInk.luminance(ink.onSurface), 0.1)
    }
}
