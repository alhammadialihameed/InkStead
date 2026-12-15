// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Paper options (flow 2, Templates A1), notebook settings and headings
/// found in the handwriting (flow 2, Pages A4), with the stub and with the
/// real core when it is linked.
final class EditorPaperTests: XCTestCase {
    private var library: StubLibraryBackend!
    private var model: NotebookEditorModel!

    override func setUpWithError() throws {
        library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Physics lab")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
    }

    private var stub: StubNotebookBackend { model.notebook as! StubNotebookBackend }

    // MARK: Colors and the summary line

    func testPaperColorsFollowTheCoresTable() {
        XCTAssertEqual(PaperColors.normalized("white"), "")
        XCTAssertEqual(PaperColors.normalized("Cream"), "#FBF6EAFF")
        XCTAssertEqual(PaperColors.normalized("#eef1f1"), "#EEF1F1FF")
        XCTAssertEqual(PaperColors.name("#1E2526FF"), "dark")
        XCTAssertEqual(PaperColors.name(""), "white")
        XCTAssertTrue(PaperColors.isDark("dark"))
        XCTAssertFalse(PaperColors.isDark("cream"))
        XCTAssertFalse(PaperColors.isDark(""))
    }

    func testTheSummaryNamesPaperColorAndSize() {
        let paper = PagePaperInfo(template: "lined", size: "A4", orientation: "portrait", color: "")
        let a4 = "A4"
        XCTAssertEqual(paper.summary, [PaperTemplate.title("lined"), L10n.tr("white"), L10n.tr("\(a4) portrait")].joined(separator: ", "))
        let endless = PagePaperInfo(template: "grid", size: PagePaperInfo.endless, orientation: "portrait", color: "#FBF6EAFF")
        XCTAssertEqual(endless.summary, [PaperTemplate.title("grid"), L10n.tr("cream"), L10n.tr("Endless")].joined(separator: ", "))
        XCTAssertEqual(PagePaperInfo(size: "Letter", orientation: "landscape").pointSize, CGSize(width: 792, height: 612))
        XCTAssertEqual(PagePaperInfo(size: PagePaperInfo.endless, orientation: "landscape").pointSize.width, 595.28)
    }

    // MARK: Add page

    func testAddPageTakesColorSizeAndOrientation() {
        model.addPage(paper: PagePaperInfo(template: "dotted", size: "Letter", orientation: "landscape", color: "cream"), position: .atEnd)
        XCTAssertEqual(model.pages.count, 2)
        let page = model.pages[1]
        XCTAssertEqual(model.currentPage?.id, page.id, "the new page opens")
        XCTAssertEqual(page.size, CGSize(width: 792, height: 612))
        XCTAssertEqual(model.paper(of: page.id).color, "#FBF6EAFF")
        XCTAssertEqual(model.paper(of: page.id).template, "dotted")
        XCTAssertNil(model.pageDefaults, "without Use for new pages nothing is kept")
    }

    func testANewPageTakesThePageBeforeUnlessTheNotebookHasAPaper() {
        let first = model.pages[0].id
        model.setPaper(template: "grid", color: "gray", for: first)
        XCTAssertEqual(model.newPagePaper(at: .afterCurrent).template, "grid")
        XCTAssertEqual(model.newPagePaper(at: .afterCurrent).color, "#EEF1F1FF")

        let chosen = PagePaperInfo(template: "blank", size: "A5", orientation: "portrait", color: "#1E2526FF")
        model.addPage(paper: chosen, position: .atEnd, useForNewPages: true)
        XCTAssertEqual(model.pageDefaults, chosen)
        model.go(to: 0)
        XCTAssertEqual(model.newPagePaper(at: .afterCurrent), chosen, "Use for new pages wins over the page before")
        model.setPageDefaults(nil)
        XCTAssertEqual(model.newPagePaper(at: .afterCurrent).template, "grid")
    }

    // MARK: Change paper and drawing it

    func testChangePaperOnBoardsOffersOnlyColorAndStoresBlank() throws {
        let regular = try XCTUnwrap(model.currentPage)
        model.addWhiteboardPage()
        let board = try XCTUnwrap(model.currentPage)
        XCTAssertTrue(board.isWhiteboard)
        XCTAssertEqual(board.template, "blank")
        XCTAssertFalse(model.allowsPaperPatterns(for: [board.id]))
        XCTAssertFalse(model.allowsPaperPatterns(for: [regular.id, board.id]))
        XCTAssertTrue(model.allowsPaperPatterns(for: [regular.id]))
        for pattern in ["lined", "dotted", "grid"] {
            model.setPaper(template: pattern, color: "cream", for: board.id)
            XCTAssertEqual(model.paper(of: board.id).color, PaperColors.normalized("cream"))
            XCTAssertEqual(model.paper(of: board.id).template, "blank")
            model.setTemplate(pattern, for: board.id)
            XCTAssertEqual(try stub.pages().first { $0.id == board.id }?.template, "blank")
            model.setPaper(template: pattern, color: "cream", for: regular.id)
            XCTAssertEqual(model.paper(of: regular.id).template, pattern)
        }
    }

    func testChangePaperKeepsTheSizeAndColorsTheCanvas() {
        let id = model.pages[0].id
        let base = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)
        XCTAssertEqual(model.paperAppearance(base, for: model.currentPage), base, "white paper keeps the theme")
        model.setPaper(template: "lined", color: "cream", for: id)
        XCTAssertEqual(model.currentPage?.size, Units.a4)
        XCTAssertEqual(model.paperAppearance(base, for: model.currentPage).page.inkHex, PaperColors.uiColor("#FBF6EAFF").inkHex)
        XCTAssertEqual(model.paperAppearance(base, for: model.currentPage).templateLine.inkHex, base.templateLine.inkHex)
        model.setPaper(template: "lined", color: "dark", for: id)
        let dark = model.paperAppearance(base, for: model.currentPage)
        XCTAssertEqual(dark.page.inkHex, PaperColors.uiColor("#1E2526FF").inkHex)
        XCTAssertEqual(dark.templateLine.inkHex, PaperColors.uiColor(PaperColors.darkLine).inkHex)
        model.setPaper(template: "lined", color: "white", for: id)
        XCTAssertEqual(model.paper(of: id).color, "")
    }

    // MARK: Notebook settings

    func testReadingDirectionMovesTheMargin() {
        XCTAssertFalse(model.isRightToLeft)
        XCTAssertFalse(model.canvasContent(for: model.currentPage!).rtl)
        model.setRightToLeft(true)
        XCTAssertTrue(model.isRightToLeft)
        XCTAssertEqual(stub.direction, "rtl")
        XCTAssertTrue(model.canvasContent(for: model.currentPage!).rtl)
        model.setRightToLeft(false)
        XCTAssertEqual(model.notebookDirection, "ltr")
    }

    // MARK: Endless pages

    func testAnEndlessPageGrowsUnderTheInkAndTrimsWhenLeft() throws {
        model.addPage(paper: PagePaperInfo(template: "lined", size: PagePaperInfo.endless), position: .atEnd)
        let endless = try XCTUnwrap(model.currentPage)
        XCTAssertEqual(endless.size, Units.a4)
        let style = InkStyle(tool: .ballpoint, color: "#000000FF", width: 1.4)
        let line = [800, 802].map { y in InkSample(x: 100, y: Float(y), pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: 0) }
        _ = try model.page?.addStroke(style: style, points: line)
        model.markEdited()
        XCTAssertEqual(try XCTUnwrap(model.currentPage).height, 841.89 + 841.89 / 2, accuracy: 0.01)
        let ids = try XCTUnwrap(model.page?.strokes().map(\.id))
        _ = try model.page?.delete(ids: ids)
        model.go(to: 0)
        XCTAssertEqual(model.pages[1].height, 841.89, accuracy: 0.01, "leaving the page trims it")
    }

    // MARK: Headings in the handwriting

    func testHandwrittenHeadingsGroupThePagesWithoutAnOutline() {
        model.addPage(template: "lined", position: .atEnd)
        model.addPage(template: "lined", position: .atEnd)
        let ids = model.pages.map(\.id)
        stub.paperState.headings = [
            HandwritingHeadingInfo(pageID: ids[0], pageIndex: 0, y: 60, title: "Lab 3: springs", level: 0),
            HandwritingHeadingInfo(pageID: ids[0], pageIndex: 0, y: 200, title: "Results", level: 1),
            HandwritingHeadingInfo(pageID: ids[2], pageIndex: 2, y: 60, title: "Lab 4: the pendulum", level: 0),
        ]
        model.refreshHandwritingHeadings()
        XCTAssertEqual(model.handwritingHeadings.map(\.title), ["Lab 3: springs", "Results", "Lab 4: the pendulum"])
        let groups = PageGrouping.groups(pages: model.pages, outline: model.pageGroupHeadings)
        XCTAssertEqual(groups.map(\.heading), ["Lab 3: springs", "Lab 4: the pendulum"], "level 1 headings don't start a group")
        XCTAssertEqual(groups.map(\.pages.count), [2, 1])
        model.open(model.handwritingHeadings[2])
        XCTAssertEqual(model.currentPage?.id, ids[2])
    }

    // MARK: Page flow (PAG-09, #199)

    func testThePageFlowIsANotebookSettingThatFollowsSync() throws {
        XCTAssertEqual(model.flowDirection, .vertical)
        model.setFlowDirection(.horizontal)
        XCTAssertEqual(model.flowDirection, .horizontal)
        XCTAssertEqual(model.notebookCanvas?.pageFlow(), .horizontal, "kept in the notebook")
        // Another device turned it back: the next reload follows.
        try model.notebookCanvas?.setPageFlow(.vertical)
        try model.reloadPages()
        XCTAssertEqual(model.flowDirection, .vertical)
    }

    func testSideBySideASwipeTurnsOnePageInTheReadingDirection() {
        let a4 = CGSize(width: 595, height: 842)
        let ltr = PageFlow.layout([a4, a4, a4], direction: .horizontal)
        XCTAssertTrue(ltr.isRow)
        XCTAssertEqual(ltr.slots.map(\.minX), [0, 603, 1206])
        // A flick past the page's edge turns to the next page, centred.
        let next = ltr.settle(from: 1, start: 610.5, projected: 900, length: 700, speed: 0.8)
        XCTAssertEqual(next.page, 2)
        XCTAssertEqual(next.start, 1153.5, accuracy: 0.01)
        // A slow short drag springs back.
        XCTAssertEqual(ltr.settle(from: 1, start: 650.5, projected: 655, length: 700, speed: 0.05).page, 1)
        // Right to left: the first page on the right, the next to its left.
        let rtl = PageFlow.layout([a4, a4, a4], direction: .horizontal, rightToLeft: true)
        XCTAssertEqual(rtl.slots.map(\.minX), [1206, 603, 0])
        XCTAssertEqual(rtl.settle(from: 1, start: 530, projected: 300, length: 700, speed: -0.8).page, 2)
        XCTAssertEqual(rtl.page(atStart: 1206, length: 595), 0)
        XCTAssertEqual(rtl.rest(page: 0, start: 0, length: 700), 1153.5, accuracy: 0.01)
        // Vertical: below each other, as before.
        XCTAssertFalse(PageFlow.layout([a4, a4]).isRow)
    }

    #if canImport(InksteadCore)
    // MARK: The real core

    func testCoreKeepsThePageFlow() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-flow-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let item = try library.createNotebook(title: "Book")
        let notebook = try XCTUnwrap(try library.openNotebook(id: item.id) as? CanvasNotebookBackend)
        XCTAssertEqual(notebook.pageFlow(), .vertical)
        try notebook.setPageFlow(.horizontal)
        let again = try XCTUnwrap(try library.openNotebook(id: item.id) as? CanvasNotebookBackend)
        XCTAssertEqual(again.pageFlow(), .horizontal)
    }

    func testCoreKeepsPaperDefaultsAndDirection() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-paper-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let item = try library.createNotebook(title: "Paper")
        let notebook = try XCTUnwrap(try library.openNotebook(id: item.id) as? NotebookPaperBackend)
        let added = try notebook.addPage(at: 1, paper: PagePaperInfo(template: "grid", size: "A5", orientation: "landscape", color: "cream"))
        XCTAssertEqual(added.width, 595.28, accuracy: 0.01)
        XCTAssertEqual(added.height, 419.53, accuracy: 0.01)
        XCTAssertEqual(notebook.pagePapers()[added.id], PagePaperInfo(template: "grid", size: "A5", orientation: "landscape", color: "#FBF6EAFF"))
        XCTAssertNil(notebook.pageDefaults())
        try notebook.setPageDefaults(PagePaperInfo(template: "dotted", size: "Letter", orientation: "portrait", color: ""))
        XCTAssertEqual(notebook.newPagePaper(at: 0).template, "dotted")
        try notebook.setPagePaper(pageID: added.id, template: "lined", color: "dark")
        XCTAssertEqual(notebook.pagePapers()[added.id]?.color, "#1E2526FF")
        XCTAssertEqual(notebook.direction, "ltr")
        try notebook.setDirection("rtl")
        XCTAssertEqual(notebook.direction, "rtl")
        XCTAssertTrue(notebook.handwritingHeadings().isEmpty, "nothing was recognized yet")
        let endless = try notebook.addPage(at: 2, paper: PagePaperInfo(template: "lined", size: PagePaperInfo.endless))
        XCTAssertNil(try notebook.fitEndlessPage(id: endless.id, trim: false))
    }
    #endif
}
