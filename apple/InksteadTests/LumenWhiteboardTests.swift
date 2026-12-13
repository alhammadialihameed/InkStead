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

    private func hasMark(_ draw: (CGContext) -> Void) throws -> Bool {
        let context = try XCTUnwrap(CGContext(data: nil, width: 100, height: 100, bitsPerComponent: 8,
                                             bytesPerRow: 100, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
        draw(context)
        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return UnsafeBufferPointer(start: bytes, count: 10_000).contains { $0 != 0 }
    }

    func testBoardExtentNeverDrawsPagePatternsAndOrdinaryPaperStillDoes() throws {
        let white = CGColor(gray: 1, alpha: 1)
        for pattern in ["lined", "grid", "dotted"] {
            for size in [CGSize(width: 1_000_000, height: 1_000_000), CGSize(width: 1_000_000, height: 100),
                         CGSize(width: 100, height: 1_000_001)] {
                XCTAssertFalse(try hasMark { PaperTemplate.draw(pattern, in: $0, size: size, line: white) })
            }
            XCTAssertTrue(try hasMark { PaperTemplate.draw(pattern, in: $0, size: Units.a4, line: white) })
        }
        XCTAssertFalse(try hasMark { PaperTemplate.draw("blank", in: $0, size: Units.a4, line: white) })
    }

    @MainActor
    func testOnlyLumenAddsDotsToBlankBoardViewports() throws {
        for enabled in [false, true] {
            let name = InkPageView.boardBackground("blank", lumen: enabled)
            let marked = try hasMark { ctx in
                CanvasRenderer.drawWhiteboardBackground(name, in: ctx, rect: CGRect(x: 0, y: 0, width: 100, height: 100),
                                                        zoom: 1, color: CGColor(gray: 1, alpha: 1))
            }
            XCTAssertEqual(marked, enabled)
            for pattern in ["grid", "lined", "dotted"] {
                XCTAssertEqual(InkPageView.boardBackground(pattern, lumen: enabled), pattern)
            }
        }
    }

    @MainActor
    func testDottedBoardThumbnailCompletesAtThumbnailSize() {
        let board = InkPageInfo(id: "old-board", index: 0, template: "dotted", width: 1_000_000, height: 1_000_000,
                                bookmarked: false, modifiedMs: 0, kind: "whiteboard")
        let cache = ThumbnailCache()
        let size = CGSize(width: 72, height: 72)
        let done = expectation(description: "Dotted board thumbnail")
        cache.load(board, size: size, background: .white, line: .black, svg: { nil }) { image in
            XCTAssertEqual(image.size, size)
            XCTAssertNotNil(cache.cached(board))
            done.fulfill()
        }
        wait(for: [done], timeout: 3)
    }

    #if canImport(InksteadCore)
    @MainActor
    func testBoardPNGIncludesObjectsAndInkAtNegativeCoordinatesWithBoundedPixels() throws {
        let temp = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: temp) }
        try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
        let library = try CoreLibraryBackend(path: temp.appending(path: "notes").path(percentEncoded: false),
                                             appDataDir: temp.appending(path: "data").path(percentEncoded: false),
                                             deviceID: newDeviceId())
        let entry = try library.createWhiteboard(in: "", title: "Board")
        let model = try NotebookEditorModel(library: library, notebookID: XCTUnwrap(entry.notebookID))
        let page = try XCTUnwrap(model.currentPage)
        XCTAssertEqual(page.template, "blank")
        let options = NotebookExportOptions(format: .images)
        XCTAssertNil(model.exportNotebook(options: options, pageIDs: [page.id], layerIDs: []))
        XCTAssertTrue(model.emptyBoardExport)
        let edit = try model.notebook.openPage(id: page.id)
        let board = try XCTUnwrap(edit as? CanvasPageBackend)
        let rect = CGRect(x: -500, y: -300, width: 160, height: 100)
        _ = try board.addObject(json: InkObject.json(type: "sticky", rect: rect, extra: [
            "color": StickyNote.colors[0], "folded": false, "children": [Any]()
        ]))
        try edit.save()
        func export() throws -> UIImage {
            let url = try XCTUnwrap(model.exportNotebook(options: options, pageIDs: [page.id], layerIDs: [])?.first)
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
            return try XCTUnwrap(UIImage(data: Data(contentsOf: url)))
        }
        let note = try export()
        XCTAssertFalse(model.emptyBoardExport)
        XCTAssertEqual(note.size.width, (rect.width + 72) * 2, accuracy: 1)
        XCTAssertEqual(note.size.height, (rect.height + 72) * 2, accuracy: 1)
        let points = (0...20).map { i in
            InkSample(x: 4_000 + Float(i) * 8, y: 240, pressure: 1, altitude: 1, azimuth: 0, tMs: UInt32(i * 5))
        }
        _ = try edit.addStroke(style: InkStyle(tool: .ballpoint, color: "#111114FF", width: 12), points: points)
        try edit.save()
        let image = try export()
        XCTAssertEqual(image.size.width, 4096)
        XCTAssertLessThan(image.size.height, 1024)
        // The left note and the right pen stroke must both appear in the actual PNG.
        let cg = try XCTUnwrap(image.cgImage)
        for x in [0, cg.width - 230] {
            let strip = try XCTUnwrap(cg.cropping(to: CGRect(x: x, y: 0, width: 230, height: cg.height)))
            let marked = try hasMark { context in
                context.setBlendMode(.difference)
                context.setFillColor(gray: 1, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: 100, height: 100))
                context.draw(strip, in: CGRect(x: 0, y: 0, width: 100, height: 100))
            }
            XCTAssertTrue(marked)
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

    func testCornerLiftsAboveSelectionBarOnCompact() {
        XCTAssertEqual(LumenBoardCorner.bottomEdge(compact: true, bottom: true, beside: false, selectionHeight: 0), 118)
        XCTAssertEqual(LumenBoardCorner.bottomEdge(compact: true, bottom: false, beside: false, selectionHeight: 0), 26)
        XCTAssertEqual(LumenBoardCorner.bottomEdge(compact: true, bottom: true, beside: false, selectionHeight: 96),
                       118 + 96 + Tokens.Spacing.s3)
        XCTAssertEqual(LumenBoardCorner.bottomEdge(compact: false, bottom: true, beside: true, selectionHeight: 60), 24,
                       "wide boards with room beside the tray stay at the corner")
        XCTAssertEqual(LumenBoardCorner.bottomEdge(compact: false, bottom: true, beside: false, selectionHeight: 60),
                       120 + 60 + Tokens.Spacing.s3)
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
