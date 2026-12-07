// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Masking tape on the iPad and iPhone (docs/spec/tools/tape.md): a closed strip hides the ink
/// under it (T1), 300 strips open and close at once (T3), reopening closes every strip (T4), a
/// straight strip keeps two points (T5), the eraser removes tape (T6), and VoiceOver reads a
/// strip as covered or revealed and can reveal it (Accessibility).
final class TapeToolTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryBackend!
    private var notebookID = ""
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-tape-\(UUID().uuidString)", isDirectory: true)
        library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        notebookID = try library.createNotebook(title: "Tape").id
        model = try NotebookEditorModel(library: library, notebookID: notebookID)
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        }
        canvas = attach(model)
        window.isHidden = false
    }

    override func tearDownWithError() throws {
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    private func attach(_ model: NotebookEditorModel) -> InkCanvasView {
        let view = InkCanvasView(frame: window.bounds)
        window.subviews.forEach { $0.removeFromSuperview() }
        window.addSubview(view)
        model.attach(view, appearance: appearance)
        view.layoutIfNeeded()
        return view
    }

    private func line(y: Float, from x0: Float = 100, to x1: Float = 300, wobble: Float = 0) -> [InkSample] {
        (0...20).map { i in
            InkSample(x: x0 + (x1 - x0) * Float(i) / 20, y: y + sin(Float(i)) * wobble, pressure: 0.5, altitude: 1, azimuth: 0,
                      tMs: UInt32(i * 8))
        }
    }

    /// Strips across the page, as the canvas commits them (straight).
    @discardableResult
    private func tape(rows: Int) -> [String] {
        let style = InkPenStyle(tool: .tape, color: "#FFE9A8FF", width: Float(Units.mm(8)))
        var ids: [String] = []
        for row in 0..<rows {
            let y = Float(60 + (row % 60) * 12)
            let x = Float(40 + (row / 60) * 110)
            let points = TapeStrip.points(line(y: y, from: x, to: x + 100), freehand: false)
            ids += model.commitStroke(style: style, points: points)?.added.map(\.id) ?? []
        }
        model.reloadCurrentPageContent()
        canvas.layoutIfNeeded()
        return ids
    }

    // MARK: T1 covers

    /// A pixel under a closed strip has the tape's color, not the ink's; an open strip shows the ink.
    func testAClosedTapeHidesTheInk() throws {
        func band(_ id: String, _ tool: InkTool, _ color: String, _ rect: CGRect) -> InkStroke {
            let outline = [rect.minX, rect.minY, rect.maxX, rect.minY, rect.maxX, rect.maxY, rect.minX, rect.maxY].map { Float($0) }
            return InkStroke(id: id, style: InkStyle(tool: tool, color: color, width: 4), bbox: rect, outline: outline, opacity: 1)
        }
        let ink = band("ink", .ballpoint, "#000000FF", CGRect(x: 20, y: 40, width: 160, height: 20))
        let tape = band("tape", .tape, "#FFE9A8FF", CGRect(x: 10, y: 30, width: 180, height: 40))
        func pixel(open: Bool) -> (r: UInt8, g: UInt8, b: UInt8) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            var context = CanvasRenderContext()
            if open { context.openTape = ["tape"] }
            let image = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 100), format: format).image { ctx in
                ctx.cgContext.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
                ctx.cgContext.fill(CGRect(x: 0, y: 0, width: 200, height: 100))
                CanvasRenderer.drawStroke(ink, in: ctx.cgContext, context: context)
                CanvasRenderer.drawStroke(tape, in: ctx.cgContext, context: context)
            }.cgImage!
            let data = CFDataGetBytePtr(image.dataProvider!.data!)!
            let i = 50 * image.bytesPerRow + 100 * 4
            let first = image.alphaInfo == .noneSkipFirst || image.alphaInfo == .premultipliedFirst || image.alphaInfo == .first
            let bgra = image.bitmapInfo.contains(.byteOrder32Little)
            switch (first, bgra) {
            case (_, true): return (data[i + 2], data[i + 1], data[i])
            case (true, false): return (data[i + 1], data[i + 2], data[i + 3])
            default: return (data[i], data[i + 1], data[i + 2])
            }
        }
        let closed = pixel(open: false)
        XCTAssertEqual(Int(closed.r), 0xFF, accuracy: 3, "\(closed)")
        XCTAssertEqual(Int(closed.g), 0xE9, accuracy: 3, "\(closed)")
        XCTAssertEqual(Int(closed.b), 0xA8, accuracy: 3, "\(closed)")
        let open = pixel(open: true)
        XCTAssertLessThan(Int(open.r) + Int(open.g) + Int(open.b), 120, "an open strip still hides the ink: \(open)")
    }

    // MARK: T3 show all

    func testThreeHundredTapesOpenAndCloseUnder100Ms() {
        let ids = tape(rows: 300)
        XCTAssertEqual(ids.count, 300)
        let page = canvas.pageView
        let start = CACurrentMediaTime()
        page.setAllTape(open: true)
        let opened = CACurrentMediaTime()
        XCTAssertEqual(page.openTapeCount, 300)
        page.setAllTape(open: false)
        let closed = CACurrentMediaTime()
        XCTAssertEqual(page.openTapeCount, 0)
        print("300 tapes: open \(Int((opened - start) * 1000)) ms, close \(Int((closed - opened) * 1000)) ms")
        XCTAssertLessThan(opened - start, 0.1, "opening 300 tapes took longer than 100 ms")
        XCTAssertLessThan(closed - opened, 0.1, "closing 300 tapes took longer than 100 ms")
    }

    func testCoverAllClosesPartlyPeeledTapeAndCanBeRepeated() {
        let ids = tape(rows: 2)
        canvas.pageView.toggleTape(ids[0])
        XCTAssertEqual(canvas.pageView.openTapeCount, 1)
        model.coverAllTape()
        XCTAssertEqual(canvas.pageView.openTapeCount, 0)
        model.coverAllTape()
        XCTAssertEqual(canvas.pageView.openTapeCount, 0)
    }

    func testTapeColorChangesOnlyTheTapeWhenAnotherToolIsSelected() {
        let oldColor = CanvasSettings.shared.tapeColor
        defer { CanvasSettings.shared.tapeColor = oldColor }
        model.selectTool(.pen(.ballpoint))
        let penColor = model.styles[.ballpoint]?.color
        model.setTapeColor("#BFE3FFFF")
        XCTAssertEqual(model.styles[.tape]?.color, "#BFE3FFFF")
        XCTAssertEqual(CanvasSettings.shared.tapeColor, "#BFE3FFFF")
        XCTAssertEqual(model.styles[.ballpoint]?.color, penColor)
        XCTAssertEqual(model.tool, .pen(.ballpoint))
    }

    // MARK: T4 not saved

    func testReopeningClosesEveryTape() throws {
        let ids = tape(rows: 2)
        canvas.pageView.toggleTape(ids[0])
        canvas.pageView.toggleTape(ids[1])
        XCTAssertEqual(canvas.pageView.openTapeCount, 2)
        model.saveNow()
        // The notebook opened again: a new model and canvas.
        let again = try NotebookEditorModel(library: library, notebookID: notebookID)
        let view = attach(again)
        XCTAssertEqual(view.strokeCount, 2, "the tape was not kept")
        XCTAssertEqual(view.pageView.openTapeCount, 0, "a tape stayed open after reopening")
        XCTAssertTrue(view.pageView.tapeElements().allSatisfy { ($0 as? UIAccessibilityElement)?.accessibilityValue == TapeStrip.state(open: false) })
    }

    // MARK: T5 straight / freehand

    func testAStraightStripHasTwoPoints() {
        let drawn = line(y: 200, wobble: 6)
        let straight = TapeStrip.points(drawn, freehand: false)
        XCTAssertEqual(straight.count, 2)
        XCTAssertEqual(straight.first, drawn.first)
        XCTAssertEqual(straight.last, drawn.last)
        XCTAssertEqual(TapeStrip.points(drawn, freehand: true), drawn, "freehand did not follow the pen")
    }

    // MARK: T6 remove

    func testTheEraserRemovesTape() throws {
        let ids = tape(rows: 1)
        let strip = try XCTUnwrap(ids.first)
        XCTAssertNotNil(canvas.pageView.stroke(strip))
        // Across the middle of the strip (y 60, x 40 to 140).
        let across = (0...10).map { i in
            InkSample(x: 90, y: 40 + Float(i) * 4, pressure: 0.5, altitude: 1, azimuth: 0, tMs: UInt32(i * 8))
        }
        let change = model.canvasErase(path: across, radius: 6, partial: false)
        XCTAssertEqual(change.removed, [strip], "the eraser left the tape")
        XCTAssertFalse(try XCTUnwrap(model.page).strokes().contains { $0.id == strip })
    }

    // MARK: Accessibility

    /// VoiceOver reads a strip's element after the page handed it over: the page keeps it (a new
    /// one on each read, kept by nothing, reads as empty).
    func testThePageKeepsEachStripsElement() throws {
        tape(rows: 2)
        weak var first: UIAccessibilityElement?
        autoreleasepool {
            let elements = canvas.pageView.tapeElements().compactMap { $0 as? UIAccessibilityElement }
            XCTAssertEqual(elements.count, 2)
            first = elements.first
        }
        XCTAssertNotNil(first, "nothing keeps the strip's element")
        XCTAssertTrue(canvas.pageView.tapeElements().first as AnyObject === first, "a new element on each read")
    }

    func testVoiceOverReadsATapeAsCoveredAndRevealsIt() throws {
        tape(rows: 1)
        let element = try XCTUnwrap(canvas.pageView.tapeElements().first as? UIAccessibilityElement)
        XCTAssertEqual(element.accessibilityLabel, CanvasL10n.tr("Tape"))
        XCTAssertEqual(element.accessibilityValue, CanvasL10n.tr("Covered"))
        XCTAssertTrue(element.accessibilityTraits.contains(.button))
        XCTAssertGreaterThanOrEqual(element.accessibilityFrameInContainerSpace.height, 44, "a thin strip is hard to reach")
        XCTAssertTrue(element.accessibilityActivate())
        XCTAssertEqual(canvas.pageView.openTapeCount, 1)
        XCTAssertEqual(element.accessibilityValue, CanvasL10n.tr("Revealed"))
        XCTAssertTrue(element.accessibilityActivate())
        XCTAssertEqual(canvas.pageView.openTapeCount, 0)
    }
}
