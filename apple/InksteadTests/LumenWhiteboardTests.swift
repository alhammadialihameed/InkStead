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
    @MainActor
    func testOnlyNewLumenBoardsGetDotsWithoutAnUndoStep() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let library: LibraryBackend = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                                            appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                                            deviceID: newDeviceId())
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

    @MainActor
    func testBoardAndNamedFrameArePaintedOnFirstLayoutAndAfterResizeAndDismissal() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let library: LibraryBackend = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                                            appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                                            deviceID: newDeviceId())
        let boards = try XCTUnwrap(library as? CanvasLibraryBackend)
        let item = try boards.createWhiteboard(in: "", title: "Methods")
        let book = try library.openNotebook(id: XCTUnwrap(item.notebookID))
        let page = try XCTUnwrap(book.pages().first)
        let edit = try book.openPage(id: page.id)
        let board = try XCTUnwrap(edit as? CanvasPageBackend)
        let frame = CGRect(x: -780, y: 460, width: 260, height: 160)
        _ = try board.addObject(json: InkObject.json(type: "frame", rect: frame, extra: ["name": "Chapter 3 · Methods"]))
        let points = (0...20).map { i in
            InkSample(x: -730 + Float(i) * 8, y: 540, pressure: 1, altitude: 1, azimuth: 0, tMs: UInt32(i * 5))
        }
        _ = try edit.addStroke(style: InkStyle(tool: .ballpoint, color: "#111114FF", width: 8), points: points)
        try edit.save()
        let model = try NotebookEditorModel(library: library, notebookID: XCTUnwrap(item.notebookID))
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let root = UIViewController()
        window.rootViewController = root
        window.isHidden = false
        defer { window.isHidden = true }
        let canvas = InkCanvasView(frame: .zero)
        canvas.lumenWhiteboard = true
        root.view.addSubview(canvas)
        model.attach(canvas, appearance: CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .white))

        func verify() throws {
            // No run loop delay or second layout. Inspect the bitmap committed for this frame.
            canvas.layoutIfNeeded()
            let visible = canvas.visiblePageRect
            XCTAssertTrue(visible.contains(frame))
            let dry = canvas.pageView.dryImage
            let image = try XCTUnwrap(dry.image)
            XCTAssertTrue(dry.rect.contains(visible))
            func darkFraction(_ area: CGRect) throws -> Double {
                let pixels = area.offsetBy(dx: -dry.rect.minX, dy: -dry.rect.minY)
                    .applying(CGAffineTransform(scaleX: CGFloat(image.width) / dry.rect.width,
                                                y: CGFloat(image.height) / dry.rect.height))
                let crop = try XCTUnwrap(image.cropping(to: pixels))
                let gray = try XCTUnwrap(CGContext(data: nil, width: 120, height: 24, bitsPerComponent: 8, bytesPerRow: 120,
                                                   space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue))
                gray.draw(crop, in: CGRect(x: 0, y: 0, width: 120, height: 24))
                let data = try XCTUnwrap(gray.data).assumingMemoryBound(to: UInt8.self)
                return Double((0..<2880).filter { data[$0] < 100 }.count) / 2880
            }
            let tab = try darkFraction(CGRect(x: frame.minX + 24, y: frame.minY - 13, width: 130, height: 24))
            XCTAssertGreaterThan(tab, 0.45, "missing frame label")
            XCTAssertLessThan(tab, 0.99, "the tab has no lettering")
            XCTAssertGreaterThan(try darkFraction(CGRect(x: -720, y: 532, width: 140, height: 16)), 0.12, "missing ink")
        }
        canvas.frame = CGRect(x: 0, y: 0, width: 402, height: 780)
        try verify()
        canvas.frame = CGRect(x: 0, y: 0, width: 780, height: 402)
        try verify()
        let previous = canvas.pageView.pageImage
        root.present(UIViewController(), animated: false)
        root.dismiss(animated: false)
        canvas.setNeedsLayout()
        try verify()
        XCTAssertTrue(previous === canvas.pageView.pageImage, "unchanged bounds redrew the board")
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

    func testBoardUsesSavedPensBeforeRecentColoursWithoutDuplicates() {
        func preset(_ tool: InkTool, _ color: String) -> InkPreset {
            InkPreset(id: color, name: "Study", style: InkStyle(tool: tool, color: color, width: 1))
        }
        let saved = [preset(.highlighter, "#A0202077"), preset(.fountain, "#123456AA"),
                     preset(.tape, "#BBCCDDFF"), preset(.ballpoint, "#123456FF"), preset(.pencil, "#FF4488FF")]
        let ink = LumenBoardTools.swatches(current: "#FF4488", pen: .ballpoint, presets: saved, recent: ["#234567"])
        XCTAssertEqual(Array(ink.prefix(2)), ["#123456FF", "#234567FF"])
        let marker = LumenBoardTools.swatches(current: "#FFE24D", pen: .highlighter, presets: saved, recent: [])
        XCTAssertEqual(marker.first, "#A02020FF")
        XCTAssertFalse(marker.contains("#123456FF"))
    }

    func testTheWhiteboardHasItsOwnFlagOffByDefault() {
        XCTAssertEqual(LumenArea.whiteboard.key, "lumen.whiteboard")
        let flags = LumenFlags(defaults: UserDefaults(suiteName: "LumenWhiteboardTests")!, savedValues: [:], allOn: false, launched: [])
        XCTAssertFalse(flags.whiteboard)
        XCTAssertTrue(LumenFlags(defaults: UserDefaults(suiteName: "LumenWhiteboardTests")!, savedValues: [:], allOn: true, launched: []).whiteboard,
                      "-lumen.all turns the whiteboard on too")
        XCTAssertEqual(LumenFlags.argument(for: .whiteboard), "-lumen.whiteboard")
    }

    func testMapAndZoomFitTogetherOnPhonesAndStackBesideANarrowDock() {
        for width: CGFloat in [375, 390, 402, 430, 820, 1180] {
            let corner = LumenBoardCorner(width: width, compact: width < 600, large: false)
            XCTAssertTrue(corner.horizontal)
            XCTAssertLessThanOrEqual(corner.mapWidth + 16 + 8 + 200 + 2 * corner.inset, width)
        }
        let narrow = LumenBoardCorner(width: 246, compact: true, large: true)
        XCTAssertFalse(narrow.horizontal)
        XCTAssertGreaterThanOrEqual(narrow.mapWidth * 117 / 180, 44)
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
