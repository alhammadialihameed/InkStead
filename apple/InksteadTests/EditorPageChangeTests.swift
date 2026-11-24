// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import XCTest
@testable import Inkstead

/// Scrolling through a notebook turns page after page (the page flow calls `go(toPage:)` each time
/// a scroll rests on another page). A page change must update only what shows the page, never run
/// the whole editor's body again, nor the workspace and the tab around it (#180; on Android
/// PageChangeRecompositionTest). `EditorPageHooks`, which follows the open page, runs on each
/// change: it shows the changes reached SwiftUI.
@MainActor
final class EditorPageChangeTests: XCTestCase {
    private var window: UIWindow?

    override func tearDown() {
        window?.isHidden = true
        window = nil
        super.tearDown()
    }

    /// A stub library with one notebook of three pages.
    private func library() throws -> (StubLibraryBackend, NotebookItem) {
        let library = StubLibraryBackend()
        let notebook = try library.createNotebook(title: "Pages")
        let pages = try library.openNotebook(id: notebook.id)
        let template = library.builtinTemplates().first ?? PaperTemplate.fallbackNames[0]
        for at in 1...2 { _ = try pages.addPage(at: at, template: template) }
        return (library, notebook)
    }

    /// Shows `view` in a window of its own over the test host's.
    private func show(_ view: some View) throws {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        try XCTSkipIf(scene == nil, "the test host has no window scene")
        let window = UIWindow(windowScene: scene!)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        self.window = window
    }

    /// Lets SwiftUI apply what changed. Past the editor's 600 ms before its first tip, so the
    /// counts taken after it don't include the tip.
    private func settle(_ seconds: Double = 0.5) {
        RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    }

    private func counts() -> [EditorBodies.Part: Int] {
        Dictionary(uniqueKeysWithValues: EditorBodies.Part.allCases.map { ($0, EditorBodies.count($0)) })
    }

    /// Turns to pages 2 and 3 and returns how often each body ran meanwhile.
    private func turnTwoPages(_ model: NotebookEditorModel) -> [EditorBodies.Part: Int] {
        let before = counts()
        model.go(to: 1)
        settle()
        model.go(to: 2)
        settle()
        XCTAssertEqual(model.currentIndex, 2)
        return counts().merging(before) { after, before in after - before }
    }

    func testAPageChangeDoesNotRunTheEditorsBodyAgain() throws {
        let (library, notebook) = try library()
        let model = try NotebookEditorModel(library: library, notebookID: notebook.id)
        XCTAssertEqual(model.pages.count, 3)
        try show(
            NotebookEditorView(model: model, backTitle: Text(verbatim: "Back"), onClose: {})
                .inkThemed()
                .environment(LibraryStore(backend: library))
        )
        settle(1.2)
        XCTAssertGreaterThan(EditorBodies.count(.editor), 0, "the editor was not shown")

        let ran = turnTwoPages(model)
        XCTAssertGreaterThanOrEqual(ran[.pageHooks] ?? 0, 2, "the page changes did not reach SwiftUI")
        XCTAssertEqual(ran[.editor], 0, "the editor's whole body ran again for 2 page changes")

        // The count does see the editor's body run: the tape card is read there.
        let editor = EditorBodies.count(.editor)
        model.showsTapeCard = true
        settle()
        XCTAssertGreaterThan(EditorBodies.count(.editor), editor, "the editor's body is not counted")
    }

    func testAPageChangeDoesNotRebuildTheWorkspaceOrTheTab() throws {
        let (library, notebook) = try library()
        let store = LibraryStore(backend: library)
        let workspace = WorkspaceModel()
        workspace.open(.notebook(notebook), path: notebook.id)
        EditorBodies.lastModel = nil
        try show(
            WorkspaceScreen(workspace: workspace, onLibrary: {}, onEmpty: {})
                .environment(store)
                .inkThemed()
        )
        let opened = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in EditorBodies.lastModel != nil }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [opened], timeout: 10), .completed, "the notebook did not open in the tab")
        settle(1.2)
        let model = try XCTUnwrap(EditorBodies.lastModel)

        let ran = turnTwoPages(model)
        XCTAssertGreaterThanOrEqual(ran[.pageHooks] ?? 0, 2, "the page changes did not reach SwiftUI")
        XCTAssertEqual(ran[.workspace], 0, "the workspace ran again for 2 page changes")
        XCTAssertEqual(ran[.tab], 0, "the tab's editor host ran again for 2 page changes")
        XCTAssertEqual(ran[.screen], 0, "the notebook's screen ran again for 2 page changes")
        XCTAssertEqual(ran[.editor], 0, "the editor's whole body ran again for 2 page changes")
        // The workspace still knows the page, for the tab's next open (it is not observed).
        XCTAssertEqual(workspace.page(of: try XCTUnwrap(workspace.active)), model.pages[2].id)
    }
}
