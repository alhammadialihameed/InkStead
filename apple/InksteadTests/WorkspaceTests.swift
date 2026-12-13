// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// The tabs, the split view and the floating window (M9).
@MainActor
final class WorkspaceTests: XCTestCase {
    private func note(_ path: String) -> PresentedItem { .note(path: path, line: nil) }

    private func model(_ paths: [String], backend: WorkspaceBackend? = nil) -> WorkspaceModel {
        let model = WorkspaceModel(backend: backend)
        for path in paths { model.open(note(path), path: path) }
        return model
    }

    private func paths(_ model: WorkspaceModel) -> [String] { model.tabs.map(\.path) }

    func testOnlyLumenHidesTheSingleDocumentStrip() {
        XCTAssertTrue(WorkspaceScreen.showsTabStrip(lumen: false, count: 1))
        XCTAssertFalse(WorkspaceScreen.showsTabStrip(lumen: true, count: 1))
        XCTAssertTrue(WorkspaceScreen.showsTabStrip(lumen: true, count: 2))
    }

    func testSinglePDFTabUsesLumenChromeWhenOnlyLumenPDFIsOn() {
        let defaults = UserDefaults(suiteName: "WorkspaceTests.lumenPDF")!
        let off = LumenFlags(defaults: defaults, savedValues: [:], allOn: false, launched: [])
        let pdfOnly = LumenFlags(defaults: defaults, savedValues: [:], allOn: false, launched: [.pdf])
        let pdf = PresentedItem.document(path: "Mechanics.pdf")
        let epub = PresentedItem.document(path: "Book.epub")

        XCTAssertFalse(WorkspaceScreen.usesLumenChrome(item: pdf, flags: off))
        XCTAssertTrue(WorkspaceScreen.usesLumenChrome(item: pdf, flags: pdfOnly))
        XCTAssertFalse(WorkspaceScreen.usesLumenChrome(item: epub, flags: pdfOnly))
        XCTAssertFalse(WorkspaceScreen.showsTabStrip(lumen: WorkspaceScreen.usesLumenChrome(item: pdf, flags: pdfOnly), count: 1))
        XCTAssertTrue(WorkspaceScreen.showsTabStrip(lumen: WorkspaceScreen.usesLumenChrome(item: pdf, flags: pdfOnly), count: 2))
    }

    func testOpeningAddsAfterTheFrontTabOrShowsTheOpenOne() {
        let m = model(["a.md", "b.md"])
        XCTAssertEqual(paths(m), ["a.md", "b.md"])
        XCTAssertEqual(m.active?.path, "b.md")
        m.activate(m.tabs[0].id)
        m.open(note("c.md"), path: "c.md")
        XCTAssertEqual(paths(m), ["a.md", "c.md", "b.md"])
        m.open(note("b.md"), path: "b.md")
        XCTAssertEqual(m.tabs.count, 3)
        XCTAssertEqual(m.active?.path, "b.md")
    }

    func testOpeningAgainAtALineReloadsTheTab() {
        let m = model(["a.md"])
        let id = m.tabs[0].id
        m.open(.note(path: "a.md", line: 12), path: "a.md", line: 12)
        XCTAssertEqual(m.tabs[0].id, id)
        XCTAssertEqual(m.tabs[0].line, 12)
        XCTAssertEqual(m.tabs[0].generation, 1)
    }

    func testClosingShowsTheNeighbour() {
        let m = model(["a.md", "b.md", "c.md"])
        m.activate(m.tabs[1].id)
        XCTAssertTrue(m.close(m.tabs[1].id))
        XCTAssertEqual(m.active?.path, "c.md")
        XCTAssertTrue(m.close(m.tabs[1].id))
        XCTAssertEqual(m.active?.path, "a.md")
        XCTAssertFalse(m.close(m.tabs[0].id))
        XCTAssertNil(m.active)
    }

    func testSplitViewAndSwapping() {
        let m = model(["a.md", "b.md", "c.md"])
        m.activate(m.tabs[0].id)
        m.openBeside(m.tabs[2].id)
        XCTAssertEqual(m.active?.path, "a.md")
        XCTAssertEqual(m.split?.path, "c.md")
        // Tapping the tab beside swaps the sides.
        m.activate(m.tabs[2].id)
        XCTAssertEqual(m.active?.path, "c.md")
        XCTAssertEqual(m.split?.path, "a.md")
        m.swapSides()
        XCTAssertEqual(m.active?.path, "a.md")
        // Closing the front tab gives the whole screen to the other side.
        m.close(m.tabs[0].id)
        XCTAssertEqual(m.active?.path, "c.md")
        XCTAssertNil(m.split)
    }

    func testOpeningBesideFromTheSwitcher() {
        let m = model(["a.md"])
        m.opensBeside = true
        m.open(note("b.md"), path: "b.md")
        XCTAssertEqual(m.active?.path, "a.md")
        XCTAssertEqual(m.split?.path, "b.md")
        XCTAssertFalse(m.opensBeside)
    }

    func testFloatingWindow() {
        let m = model(["a.md", "b.md"])
        m.float(m.tabs[1].id)
        XCTAssertEqual(m.pip?.path, "b.md")
        XCTAssertEqual(m.active?.path, "a.md")
        // Bringing it to the front ends the window.
        m.activate(m.tabs[1].id)
        XCTAssertNil(m.pip)
        XCTAssertEqual(m.active?.path, "b.md")
        m.float(m.tabs[0].id)
        m.closeFloating()
        XCTAssertNil(m.pip)
        XCTAssertEqual(m.tabs.count, 2)
    }

    func testRatioIsClamped() {
        let m = model(["a.md", "b.md"])
        m.setSplitRatio(0.95, save: false)
        XCTAssertEqual(m.splitRatio, 0.8, accuracy: 1e-9)
        m.setSplitRatio(0.01, save: false)
        XCTAssertEqual(m.splitRatio, 0.2, accuracy: 1e-9)
        XCTAssertEqual(WorkspaceScreen.ratio(x: 507, width: 1014, divider: 14), 0.5, accuracy: 1e-9)
    }

    func testTabsFollowMovesAndRenames() {
        let m = model(["Work/a.md", "b.md"])
        m.moved(from: "Work", to: "Archive/Work")
        XCTAssertEqual(paths(m), ["Archive/Work/a.md", "b.md"])
        XCTAssertEqual(m.tabs[0].item, .note(path: "Archive/Work/a.md", line: nil))
    }

    func testSavedTabsComeBack() {
        let backend = StubLibraryBackend()
        let first = model(["a.md", "b.md", "c.md"], backend: backend)
        first.openBeside(first.tabs[0].id)
        first.float(first.tabs[1].id)
        first.setSplitRatio(0.3, save: true)
        first.notePage(first.tabs[2].id, page: "p-7")

        let second = WorkspaceModel()
        second.restore(from: backend) { path in path == "b.md" ? nil : .note(path: path, line: nil) }
        // b.md is gone: the floating window goes with it.
        XCTAssertEqual(paths(second), ["a.md", "c.md"])
        XCTAssertEqual(second.active?.path, "c.md")
        XCTAssertEqual(second.active?.page, "p-7")
        XCTAssertEqual(second.split?.path, "a.md")
        XCTAssertNil(second.pip)
        XCTAssertEqual(second.splitRatio, 0.3, accuracy: 1e-9)
    }

    /// The page an editor follows to is remembered without changing the tab,
    /// which would rebuild the whole editor on every page turn (#180).
    func testFollowingAPageLeavesTheTabAlone() {
        let m = model(["a.md"])
        let before = m.tabs
        m.notePage(m.tabs[0].id, page: "p-3")
        XCTAssertEqual(m.tabs, before)
        XCTAssertEqual(m.page(of: m.tabs[0]), "p-3")
        // Asked to open on another page: that page wins.
        m.open(note("a.md"), path: "a.md", page: "p-9")
        XCTAssertEqual(m.page(of: m.tabs[0]), "p-9")
    }

    /// A page turn saves the tabs but changes nothing the panes read: setting the split's ratio
    /// again, even to the same value, rebuilt both editors of a split on every page turn.
    func testAPageTurnChangesNothingThePanesRead() {
        let m = model(["a.md", "b.md"], backend: StubLibraryBackend())
        m.openBeside(m.tabs[0].id)
        var changed = false
        withObservationTracking {
            _ = m.splitRatio
            _ = m.tabs
            _ = m.split
            _ = m.active
        } onChange: { changed = true }
        m.notePage(m.tabs[1].id, page: "p-2")
        m.notePage(m.tabs[1].id, page: "p-3")
        XCTAssertFalse(changed)
        XCTAssertEqual(m.page(of: m.tabs[1]), "p-3")
    }

    func testFloatingFrameStaysOnScreen() {
        let container = CGSize(width: 1000, height: 700)
        let frame = WorkspaceScreen.clamped(CGRect(x: 900, y: -50, width: 100, height: 2000), in: container)
        XCTAssertEqual(frame.width, WorkspaceScreen.minFloatSize.width)
        XCTAssertEqual(frame.height, 684)
        XCTAssertEqual(frame.maxX, 992)
        XCTAssertEqual(frame.minY, 8)
    }

    func testStubRepairsLikeTheCore() {
        let state = WorkspaceState(
            tabs: [.init(path: "a.md"), .init(path: ""), .init(path: "a.md"), .init(path: "b.md")],
            active: 2, split: 2, splitRatio: 3, pip: 9
        ).repaired()
        XCTAssertEqual(state.tabs.map(\.path), ["a.md", "b.md"])
        XCTAssertEqual(state.active, 0)
        XCTAssertNil(state.split)
        XCTAssertNil(state.pip)
        XCTAssertEqual(state.splitRatio, 0.8, accuracy: 1e-9)
    }
}
