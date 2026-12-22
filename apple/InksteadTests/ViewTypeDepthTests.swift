// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
import XCTest
@testable import Inkstead

/// The Swift runtime reads the type of a view recursively, on the main thread's stack, which is 1 MB on a device.
/// A screen with all its modifiers in one chain runs that stack out, and the app closes as the screen opens. The
/// Simulator's main thread has 8 MB, so there it only shows in how deep the type nests.
@MainActor
final class ViewTypeDepthTests: XCTestCase {
    /// For screens built in stages. The PDF reader closed the app on an iPad at 82, in one stage.
    private let limit = 40
    /// For the screens that are one stage and work on devices: not deeper than now.
    private let oneStageLimit = 70

    func testThePDFReaderTypeStaysShallow() {
        assertShallow(PDFReaderView.Body.self, "body")
    }

    func testEachStageOfThePDFReaderStaysShallow() throws {
        let view = PDFReaderView(model: try stubReader(), backTitle: Text(verbatim: "Back"), startPage: 0, onClose: {})
        let content = AnyView(EmptyView())
        assertShallow(type(of: view.navigation), "navigation")
        assertShallow(type(of: view.sheets(content)), "sheets")
        assertShallow(type(of: view.dialogs(content)), "dialogs")
        assertShallow(type(of: view.lifecycle(content)), "lifecycle")
        assertShallow(type(of: view.readerBody), "readerBody")
        assertShallow(type(of: view.pages), "pages")
        assertShallow(type(of: view.bottomBars), "bottomBars")
    }

    func testEachStageOfTheNotebookEditorStaysShallow() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Depth")
        let model = try NotebookEditorModel(library: library, notebookID: item.id)
        let view = NotebookEditorView(model: model, backTitle: Text(verbatim: "Back"), onClose: {})
        assertShallow(NotebookEditorView.Body.self, "body")
        assertShallow(type(of: view.liveEditor), "liveEditor")
        assertShallow(type(of: view.notebookPanels), "notebookPanels")
        assertShallow(type(of: view.documentSheets), "documentSheets")
        assertShallow(type(of: view.editorLayout), "editorLayout")
        assertShallow(type(of: view.pageArea), "pageArea")
    }

    func testTheOtherLargeScreensStayShallow() {
        assertShallow(RootView.Body.self, "RootView", limit: oneStageLimit)
        assertShallow(PhoneRootView.Body.self, "PhoneRootView", limit: oneStageLimit)
        assertShallow(TabletRootView.Body.self, "TabletRootView", limit: oneStageLimit)
        assertShallow(LumenPhoneRootView.Body.self, "LumenPhoneRootView", limit: oneStageLimit)
        assertShallow(WorkspaceScreen.Body.self, "WorkspaceScreen", limit: oneStageLimit)
        assertShallow(EpubReaderView.Body.self, "EpubReaderView", limit: oneStageLimit)
        assertShallow(MarkdownEditorView.Body.self, "MarkdownEditorView", limit: oneStageLimit)
        assertShallow(ScanFlowView.Body.self, "ScanFlowView", limit: oneStageLimit)
        assertShallow(ReviewSessionView.Body.self, "ReviewSessionView", limit: oneStageLimit)
        assertShallow(SettingsView.Body.self, "SettingsView", limit: oneStageLimit)
        assertShallow(SyncSettingsView.Body.self, "SyncSettingsView", limit: oneStageLimit)
        assertShallow(LumenTodayView.Body.self, "LumenTodayView", limit: oneStageLimit)
        assertShallow(FolderScreen.Body.self, "FolderScreen", limit: oneStageLimit)
    }

    private func assertShallow(_ type: Any.Type, _ name: String, limit: Int? = nil,
                               file: StaticString = #filePath, line: UInt = #line) {
        let depth = Self.depth(of: type)
        XCTAssertLessThanOrEqual(depth, limit ?? self.limit, "\(name) nests \(depth) types deep", file: file, line: line)
    }

    /// How many types are nested inside each other, counted by the angle brackets of the full name.
    private static func depth(of type: Any.Type) -> Int {
        var depth = 0
        var deepest = 0
        var previous: Character = " "
        for character in String(reflecting: type) {
            if character == "<" { depth += 1 } else if character == ">", previous != "-" { depth -= 1 }
            deepest = max(deepest, depth)
            previous = character
        }
        return deepest
    }

    private func stubReader() throws -> PDFReaderModel {
        let library = StubLibraryBackend()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let url = dir.appendingPathComponent("Depth.pdf")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try StubPDF.blankDocument().write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: dir) }
        let entry = try library.importFile(at: url.path(percentEncoded: false), into: "")
        let backend = try XCTUnwrap((library as LibraryBackend).documents).openDocument(entry.path)
        let pdf = try XCTUnwrap(PDFDocument(data: StubPDF.blankDocument()))
        return PDFReaderModel(library: library, backend: backend, pdf: pdf)
    }
}
