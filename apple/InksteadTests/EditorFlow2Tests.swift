// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead

/// The editor against the flow 2 boards: the context line and notebook info,
/// the first-use line, the pen box's order, names and opacity, the lasso's
/// text line, the page groups and the Add page sheet's paper line.
final class EditorFlow2Tests: XCTestCase {
    private var library: StubLibraryBackend!
    private var model: NotebookEditorModel!

    override func setUpWithError() throws {
        TestLanguage.pinEnglish(for: self)
        library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Physics lab")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
    }

    private func freshDefaults() -> UserDefaults {
        let name = "flow2.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    // MARK: Title bar

    func testTheContextLineNamesTheFolderThenThePage() {
        model.addPage(template: "lined", position: .atEnd)
        model.notebookPath = "School/Physics lab.inkstead"
        XCTAssertEqual(model.contextLine, "School · Page 2 of 2")
        model.notebookPath = "Physics lab.inkstead"
        XCTAssertEqual(model.contextLine, "Page 2 of 2", "a notebook at the top has the page alone")
    }

    /// While the flow scrolls, the title bar names the page in view, as the corner chip does; when the scroll rests
    /// there, that page is live and the line stays the same (Duo cover: "Page 2 of 5" beside "4 / 5").
    func testTheContextLineFollowsThePageInViewWhileTheFlowScrolls() {
        model.addPage(template: "lined", position: .atEnd)
        model.addPage(template: "lined", position: .atEnd)
        model.go(to: 0)
        XCTAssertEqual(model.contextLine, "Page 1 of 3")
        model.canvasFlowVisiblePage(model.pages[2].id)
        XCTAssertEqual(model.contextLine, "Page 3 of 3", "the title lags the page in view")
        model.canvasFlowVisiblePage(model.pages[1].id)
        XCTAssertEqual(model.contextLine, "Page 2 of 3")
        // The scroll rests on page 2: it becomes live, and the line doesn't change.
        model.go(to: 1)
        XCTAssertNil(model.visiblePageIndex)
        XCTAssertEqual(model.contextLine, "Page 2 of 3")
        // Back in view of the live page: nothing left to override.
        model.canvasFlowVisiblePage(model.pages[2].id)
        model.canvasFlowVisiblePage(model.pages[1].id)
        XCTAssertNil(model.visiblePageIndex)
    }

    func testNotebookInfoSaysWhatTheAppKnows() {
        model.addPage(template: "grid", position: .atEnd)
        model.notebookPath = "School/Physics lab.inkstead"
        let info = model.notebookInfo()
        XCTAssertEqual(info.pages, 2)
        XCTAssertEqual(info.folder, "School")
        XCTAssertEqual(info.path, "School/Physics lab.inkstead")
        XCTAssertEqual(info.recordings, 0)
        XCTAssertTrue(info.paper.hasPrefix(PaperTemplate.title(model.currentPage?.template ?? "")))
        XCTAssertEqual(NotebookInfo.folderName(of: "Lab.inkstead"), L10n.tr("Library"))
    }

    // MARK: First-use line

    func testThePenLineShowsOnceAndNotWithTipsOff() {
        let defaults = freshDefaults()
        let tips = Tips(defaults: defaults)
        XCTAssertTrue(tips.show(.penSettings))
        XCTAssertTrue(InkTip.penSettings.isStatusLine)
        tips.dismiss(.lasso)
        XCTAssertEqual(tips.current, .penSettings, "putting away another tip leaves this one")
        tips.dismiss(.penSettings)
        XCTAssertNil(tips.current)
        tips.appOpened()
        XCTAssertFalse(tips.show(.penSettings), "seen once, never again")
        XCTAssertFalse(Tips(defaults: defaults).show(.penSettings), "also not after the app opens again")

        let off = Tips(defaults: freshDefaults())
        off.setEnabled(false)
        XCTAssertFalse(off.show(.penSettings), "Show tips off shows nothing")
    }

    func testTappingTheActivePenAgainOpensItsSettings() {
        let ballpoint = model.toolbarTools.first { $0.editorTool == .pen(.ballpoint) }
        guard let ballpoint else { return XCTFail("no ballpoint in the toolbar") }
        model.selectTool(.pen(.ballpoint))
        XCTAssertFalse(model.showsPenBox)
        model.pickToolbarTool(ballpoint)
        XCTAssertTrue(model.showsPenBox)
        model.pickToolbarTool(ballpoint)
        XCTAssertFalse(model.showsPenBox)
    }

    // MARK: Pen box

    func testHoldToReorderMovesASavedPen() {
        let ids = model.presets.map(\.id)
        XCTAssertGreaterThanOrEqual(ids.count, 3)
        model.movePreset(ids[0], onto: ids[2])
        XCTAssertEqual(model.presets.map(\.id), [ids[1], ids[2], ids[0]] + ids.dropFirst(3))
        model.movePreset(ids[0], onto: ids[1])
        XCTAssertEqual(model.presets.map(\.id).prefix(3), [ids[0], ids[1], ids[2]])
        XCTAssertEqual(try library.penPresets().map(\.id), model.presets.map(\.id), "the order is saved")
    }

    func testTheTrashDeletesTheChosenPenAndTheNameIsEditable() throws {
        let first = try XCTUnwrap(model.presets.first)
        model.applyPreset(first)
        model.renamePreset(first.id, to: "  Ink  ")
        XCTAssertEqual(model.activePreset?.name, "Ink")
        model.renamePreset(first.id, to: "   ")
        XCTAssertEqual(model.activePreset?.name, "Ink", "an empty name keeps the old one")

        let count = model.presets.count
        model.deleteActivePreset()
        XCTAssertEqual(model.presets.count, count - 1)
        XCTAssertFalse(model.presets.contains { $0.id == first.id })
        XCTAssertNil(model.activePresetID)
    }

    func testOpacityLivesInTheColorAndSurvivesAColorChange() {
        model.selectTool(.pen(.fountain))
        model.setOpacity(0.5)
        XCTAssertEqual(model.penOpacity, 0.5, accuracy: 0.01)
        XCTAssertTrue(model.activeStyleValue.color.hasSuffix("80"), model.activeStyleValue.color)
        let blue = InkPalette.pens[2].hex
        model.setColor(blue)
        XCTAssertEqual(InkColor.opaque(model.activeStyleValue.color), blue)
        XCTAssertEqual(model.penOpacity, 0.5, accuracy: 0.01)
        model.setOpacity(0.01)
        XCTAssertEqual(model.penOpacity, 0.1, accuracy: 0.01, "never fully clear")
    }

    // MARK: Lasso

    func testConvertedTextLineJoinsLinesAndCutsLongText() {
        XCTAssertEqual(NotebookEditorModel.convertedLine("pendulum\nswing"), "Converted to text: “pendulum, swing”")
        let long = NotebookEditorModel.convertedLine(String(repeating: "a", count: 100))
        XCTAssertTrue(long.hasSuffix("…”"))
    }

    // MARK: Pages panel

    private func page(_ id: String) -> InkPageInfo {
        InkPageInfo(id: id, index: 0, template: "lined", width: 595.28, height: 841.89, bookmarked: false, modifiedMs: 0)
    }

    private func heading(_ title: String, page: String, y: Float = 50, parent: String = "") -> InkOutlineItem {
        InkOutlineItem(id: UUID().uuidString, title: title, pageID: page, y: y, parent: parent, order: "a", pageDeleted: false)
    }

    func testPagesGroupUnderTheirHeadings() {
        let pages = ["p1", "p2", "p3", "p4"].map(page)
        let outline = [heading("Lab 3: springs", page: "p2"), heading("Lab 4: the pendulum", page: "p4"),
                       heading("Sub", page: "p3", parent: "x"), heading("Later on p2", page: "p2", y: 400)]
        let groups = PageGrouping.groups(pages: pages, outline: outline)
        XCTAssertEqual(groups.map(\.heading), [nil, "Lab 3: springs", "Lab 4: the pendulum"])
        XCTAssertEqual(groups.map(\.firstNumber), [1, 2, 4])
        XCTAssertEqual(groups[1].pages.map(\.id), ["p2", "p3"])
        XCTAssertEqual(PageGrouping.heading(for: "p3", in: groups), "Lab 3: springs")
        XCTAssertTrue(PageGrouping.groups(pages: pages, outline: []).isEmpty, "no headings, the plain grid")
    }

    // MARK: Add page

    func testThePaperLineNamesThePaperAndTheSizeThePageWillHave() {
        XCTAssertEqual(PaperSizeName.describe(CGSize(width: 595.28, height: 841.89)), "A4 portrait")
        XCTAssertEqual(PaperSizeName.describe(CGSize(width: 792, height: 612)), "Letter landscape")
        XCTAssertNil(PaperSizeName.describe(CGSize(width: 500, height: 500)))
        let size = model.currentPage?.size ?? .zero
        let line = model.paperSummary(template: "lined", position: .atEnd)
        if let sized = PaperSizeName.describe(size) {
            XCTAssertEqual(line, "Lined, \(sized)")
        } else {
            XCTAssertEqual(line, "Lined")
        }
        XCTAssertEqual(PaperTemplate.title("dotted"), "Dotted")
    }
}
