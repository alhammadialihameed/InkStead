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
        // Train 5, notebook in dark mode: the edited page was tinted and its ink faint, the next page white. Every
        // notebook page is the same light paper in the dark theme, with Dark pages too.
        for darkPages in [false, true] {
            XCTAssertEqual(UIColor(NotebookPageLook.page(Tokens.dark, darkPages: darkPages)).inkHex, UIColor(Tokens.dark.page).inkHex)
            XCTAssertEqual(UIColor(NotebookPageLook.templateLine(Tokens.dark, darkPages: darkPages)).inkHex,
                           UIColor(Tokens.dark.templateLine).inkHex)
            XCTAssertGreaterThan(LumenBoardInk.luminance(NotebookPageLook.page(Tokens.dark, darkPages: darkPages)), 0.9)
        }
        // The dark theme keeps the page white: the title is the light theme's dark text, not the dark theme's white.
        let ink = LumenBoardInk.colors(page: LumenBoardInk.page(Tokens.dark, darkPages: false), theme: Tokens.dark)
        XCTAssertLessThan(LumenBoardInk.luminance(ink.onSurface), 0.1)
    }
}
