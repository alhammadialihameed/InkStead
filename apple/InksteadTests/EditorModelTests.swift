// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import UIKit
import XCTest
@testable import Inkstead

/// The editor model against the in-memory stub, without a canvas.
final class EditorModelTests: XCTestCase {
    private var library: StubLibraryBackend!
    private var model: NotebookEditorModel!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Physics lab")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
    }

    private func scribble(y: Float = 100) -> [InkSample] {
        (0..<30).map { i in
            InkSample(x: 50 + Float(i) * 4, y: y, pressure: 0.6, altitude: 1.2, azimuth: 0.3, tMs: UInt32(i * 4))
        }
    }

    /// Back (#183): with nothing unsaved it doesn't wait on the save queue; after writing it waits for that save.
    func testBackWaitsOnlyForWhatIsUnsaved() {
        XCTAssertFalse(model.flushSavesForClosing(), "Back waited with nothing to save")
        _ = model.canvasCommitStroke(style: model.activeStyle, points: scribble())
        XCTAssertTrue(model.flushSavesForClosing(), "Back didn't wait for the stroke's save")
        // The save is done and back on the main thread: nothing left to wait for.
        let settled = expectation(description: "the save reported back")
        DispatchQueue.main.async { settled.fulfill() }
        wait(for: [settled], timeout: 2)
        XCTAssertFalse(model.flushSavesForClosing(), "Back waited again after the save")
    }

    /// `-perf.backOwnSave` (#183): a page written just before Back is on disk when Back's wait returns, and that wait
    /// doesn't sit behind another notebook's work on the shared save queue (a checkpoint held up there).
    func testBackSavesItsPageWithoutWaitingForOtherNotebooks() throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the linked core, to read the page back from disk")
        let was = NotebookEditorModel.backOwnSave
        NotebookEditorModel.backOwnSave = true
        defer { NotebookEditorModel.backOwnSave = was }
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let item = try core.createNotebook(title: "Back")
        let editor = try NotebookEditorModel(library: core, notebookID: item.id)
        let pageID = try XCTUnwrap(editor.pages.first?.id)

        // Another notebook's checkpoint holds the shared queue; let go of it after 5 s at the latest, so a wait
        // behind it shows as a slow Back rather than a test that never ends.
        let held = DispatchSemaphore(value: 0)
        NotebookEditorModel.saveQueue.async { _ = held.wait(timeout: .now() + 5) }
        defer { held.signal() }

        _ = editor.canvasCommitStroke(style: editor.activeStyle, points: scribble())
        let start = Date()
        XCTAssertTrue(editor.flushSavesForClosing(), "Back didn't save the page just written")
        XCTAssertLessThan(Date().timeIntervalSince(start), 2, "Back waited behind the other notebook's work")

        // On disk: a second library on the same folder reads the stroke.
        let again = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let strokes = try again.openNotebook(id: item.id).openPage(id: pageID).strokes()
        XCTAssertEqual(strokes.count, 1, "the stroke written before Back is not on disk")
    }

    /// Draw with finger applies to the open notebook at once, from the bar
    /// and from Settings, and stays on this device (#195).
    func testDrawWithFingerAppliesAtOnce() {
        let saved = UserDefaults.standard.string(forKey: PenInputSettings.fingerDrawingKey)
        defer { UserDefaults.standard.set(saved, forKey: PenInputSettings.fingerDrawingKey) }
        PenInputSettings.fingerDrawing = "never"
        model.refreshFingerDrawing()
        XCTAssertFalse(model.fingerDraws)
        model.toggleFingerDrawing()
        XCTAssertTrue(model.fingerDraws)
        XCTAssertEqual(PenInputSettings.fingerDrawing, "always")
        // Settings changes it while the notebook is open.
        PenInputSettings.fingerDrawing = "never"
        let followed = expectation(description: "the open notebook follows Settings")
        DispatchQueue.main.async {
            XCTAssertFalse(self.model.fingerDraws)
            followed.fulfill()
        }
        wait(for: [followed], timeout: 2)
    }

    /// A page the page flow read ahead is what opens, once; one read ahead
    /// for another page is not used (#180).
    func testOpensThePageReadAhead() throws {
        model.addPage(template: "blank")
        let second = model.pages[1].id
        model.go(to: 0)
        let ahead = try model.notebook.openPage(id: second)
        model.readAhead = ReadAheadPage(id: second, page: ahead, strokes: [])
        model.go(to: 1)
        XCTAssertTrue(model.page === ahead, "the page read ahead was not used")
        XCTAssertNil(model.readAhead)
        // Read ahead for page 2, but page 1 opens: it is opened anew.
        let again = try model.notebook.openPage(id: second)
        model.readAhead = ReadAheadPage(id: second, page: again, strokes: [])
        model.go(to: 0)
        XCTAssertFalse(model.page === again)
        XCTAssertEqual(model.currentPage?.id, model.pages[0].id)
        XCTAssertNil(model.readAhead)
        // Read too long ago: opened anew.
        let old = try model.notebook.openPage(id: second)
        model.readAhead = ReadAheadPage(id: second, page: old, strokes: [], read: .now - .seconds(10))
        model.go(to: 1)
        XCTAssertFalse(model.page === old)
    }

    /// lasso T2: a tap with the lasso selects the highlighter stroke under it, as it does any stroke (no exception for
    /// the kind; the closed Duo's run 5c raised it).
    func testALassoTapSelectsAHighlighterStroke() throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the linked core")
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let item = try core.createNotebook(title: "Highlights")
        let editor = try NotebookEditorModel(library: core, notebookID: item.id)
        let points = (0..<30).map { i in
            InkSample(x: 50 + Float(i) * 4, y: 300, pressure: 0.6, altitude: 1.2, azimuth: 0.3, tMs: UInt32(i * 4))
        }
        let style = InkStyle(tool: .highlighter, color: "#FFE14DFF", width: 14)
        let stroke = try XCTUnwrap(editor.canvasCommitStroke(style: style, points: points), "no highlighter stroke")
        XCTAssertEqual(editor.canvasHit(at: CGPoint(x: 100, y: 300), radius: 6).strokes, [stroke.id])
        // The stub the previews use agrees.
        let stub = StubLibraryBackend()
        let stubItem = try stub.createNotebook(title: "Highlights")
        let stubEditor = try NotebookEditorModel(library: stub, notebookID: stubItem.id)
        let stubStroke = try XCTUnwrap(stubEditor.canvasCommitStroke(style: style, points: points))
        XCTAssertEqual(stubEditor.canvasHit(at: CGPoint(x: 100, y: 300), radius: 6).strokes, [stubStroke.id])
    }

    /// With the core, a scroll heading for a page reads it on another thread,
    /// and opening it then shows its strokes (#180).
    func testReadsAFlowPageAheadWithTheCore() throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the linked core")
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-test-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let core = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let item = try core.createNotebook(title: "Read ahead")
        let editor = try NotebookEditorModel(library: core, notebookID: item.id)
        editor.addPage(template: "blank")
        _ = editor.canvasCommitStroke(style: editor.activeStyle, points: scribble())
        editor.flushSaves()
        let second = editor.pages[1].id
        editor.go(to: 0)
        editor.canvasPrefetchFlowPage(second)
        let read = expectation(description: "page 2 read ahead")
        func check() {
            if editor.readAhead?.id == second { read.fulfill() } else { DispatchQueue.main.async(execute: check) }
        }
        check()
        wait(for: [read], timeout: 5)
        XCTAssertEqual(editor.readAhead?.strokes.count, 1)
        editor.go(to: 1)
        XCTAssertEqual(editor.strokeCount, 1)
        XCTAssertNil(editor.readAhead)
    }

    func testOpensOnTheFirstPage() {
        XCTAssertEqual(model.title, "Physics lab")
        XCTAssertEqual(model.pages.count, 1)
        XCTAssertEqual(model.currentIndex, 0)
        XCTAssertFalse(model.canUndo)
    }

    func testStartsWithTheFirstPreset() {
        XCTAssertEqual(model.tool, .pen(.ballpoint))
        XCTAssertEqual(model.activePresetID, StubLibraryBackend.defaultPresets[0].id)
        XCTAssertEqual(model.activeStyle.color, "#1A1A1AFF")
    }

    func testStrokeThenUndoAndRedo() {
        let stroke = model.canvasCommitStroke(style: model.activeStyle, points: scribble())
        XCTAssertNotNil(stroke)
        XCTAssertEqual(model.strokeCount, 1)
        XCTAssertTrue(model.canUndo)

        model.undo()
        XCTAssertEqual(model.strokeCount, 0)
        XCTAssertFalse(model.canUndo)
        XCTAssertTrue(model.canRedo)

        model.redo()
        XCTAssertEqual(model.strokeCount, 1)
    }

    func testEraserAndLasso() {
        _ = model.canvasCommitStroke(style: model.activeStyle, points: scribble(y: 100))
        _ = model.canvasCommitStroke(style: model.activeStyle, points: scribble(y: 300))
        XCTAssertEqual(model.strokeCount, 2)

        let selected = model.canvasLasso(polygon: [0, 50, 300, 50, 300, 150, 0, 150])
        XCTAssertEqual(selected.count, 1)
        model.canvasSelectionChanged(selected, bounds: nil)
        model.deleteSelection()
        XCTAssertEqual(model.strokeCount, 1)
        XCTAssertTrue(model.selection.isEmpty)

        let eraserPath = (0..<10).map { i in
            InkSample(x: 100, y: 250 + Float(i) * 10, pressure: 0.5, altitude: 1, azimuth: 0, tMs: UInt32(i))
        }
        let change = model.canvasErase(path: eraserPath, radius: 4, partial: false)
        XCTAssertEqual(change.removed.count, 1)
        XCTAssertEqual(model.strokeCount, 0)
    }

    func testToolsColorsAndWidth() {
        model.selectTool(.pen(.highlighter))
        XCTAssertEqual(model.activeStyle.tool, .highlighter)
        model.setColor("#9be67aff")
        XCTAssertEqual(model.activeStyle.color, "#9BE67AFF")
        model.setWidth(1000)
        XCTAssertEqual(Double(model.activeStyle.width), InkTool.highlighter.widthRange.upperBound, accuracy: 0.001)

        model.selectTool(.eraser)
        XCTAssertEqual(model.eraserMode, .precise)
        model.selectTool(.eraser)  // tapping the active eraser toggles the mode
        XCTAssertEqual(model.eraserMode, .wholeStroke)
        XCTAssertEqual(model.activeStyle.tool, .highlighter, "the last pen stays the reference")
    }

    /// The owner's choice (2026-11-24): a color tapped with the eraser or the lasso in hand takes the ballpoint in that
    /// color, whatever pen was last used; the other pens keep their colors.
    func testAColorWithTheEraserOrLassoTakesTheBallpoint() {
        let blue = InkPalette.pens[2].hex
        for away in [EditorTool.eraser, .lasso] {
            model.selectTool(.pen(.fountain))
            let fountain = model.activeStyleValue.color
            model.selectTool(away)
            model.setColor(blue)
            XCTAssertEqual(model.tool, .pen(.ballpoint), "\(away)")
            XCTAssertEqual(InkColor.opaque(model.activeStyleValue.color), blue, "\(away)")
            model.selectTool(.pen(.fountain))
            XCTAssertEqual(model.activeStyleValue.color, fountain, "the fountain pen kept its color, \(away)")
        }
    }

    func testSavingAPreset() throws {
        model.selectTool(.pen(.fountain))
        model.setColor(InkPalette.pens[2].hex)
        let before = model.presets.count
        model.saveCurrentPreset()
        XCTAssertEqual(model.presets.count, before + 1)
        XCTAssertEqual(try library.penPresets().last?.style.tool, .fountain)
        XCTAssertEqual(model.activePresetID, model.presets.last?.id)

        model.applyPreset(model.presets[0])
        XCTAssertEqual(model.tool, .pen(.ballpoint))
    }

    func testPagesAddMoveDuplicateBookmarkDelete() {
        let first = model.pages[0].id
        model.addPage(template: "grid")
        XCTAssertEqual(model.pages.count, 2)
        XCTAssertEqual(model.currentIndex, 1)
        XCTAssertEqual(model.currentPage?.template, "grid")

        model.addPage(template: "dotted", position: .beforeCurrent)
        XCTAssertEqual(model.pages.map(\.template), ["lined", "dotted", "grid"])
        XCTAssertEqual(model.currentIndex, 1)

        model.duplicatePage(first)
        XCTAssertEqual(model.pages.count, 4)
        XCTAssertEqual(model.currentIndex, 1)

        model.toggleBookmark(first)
        XCTAssertEqual(model.bookmarkedPages.map(\.id), [first])

        model.movePage(from: 0, to: 3)
        XCTAssertEqual(model.pages.last?.id, first)

        model.setTemplate("blank", for: first)
        XCTAssertEqual(model.pages.last?.template, "blank")

        model.go(toPage: first)
        model.deletePage(first)
        XCTAssertEqual(model.pages.count, 3)
        XCTAssertFalse(model.pages.contains { $0.id == first })
        XCTAssertNotNil(model.currentPage)
    }

    func testInkStaysOnItsPage() {
        _ = model.canvasCommitStroke(style: model.activeStyle, points: scribble())
        model.addPage(template: "lined")
        XCTAssertEqual(model.strokeCount, 0)
        model.go(to: 0)
        XCTAssertEqual(model.strokeCount, 1)
    }

    func testThumbnailFromTheSavedPreview() throws {
        _ = model.canvasCommitStroke(style: model.activeStyle, points: scribble())
        model.flushSaves()
        let page = try XCTUnwrap(model.currentPage)
        let svg = try XCTUnwrap(model.pageSVG(page.id))
        XCTAssertNotNil(SVGImage(svg))

        let done = expectation(description: "thumbnail")
        model.thumbnails.load(
            page, size: CGSize(width: 54, height: 76), background: .white, line: .lightGray,
            svg: { svg }, done: { image in
                XCTAssertEqual(image.size.width, 54, accuracy: 0.5)
                done.fulfill()
            }
        )
        wait(for: [done], timeout: 5)
    }
}
