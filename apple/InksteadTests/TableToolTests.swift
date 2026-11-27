// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Tables on the iPad and iPhone (docs/spec/tools/table.md): Tab moves to the next cell and adds
/// a row after the last one, Shift-Tab goes back (T4); in a right-to-left table the first column
/// is on the right (T7); a pen tap opens a cell (T2).
final class TableToolTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryBackend!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-table-\(UUID().uuidString)", isDirectory: true)
        library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let notebookID = try library.createNotebook(title: "Table").id
        model = try NotebookEditorModel(library: library, notebookID: notebookID)
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        }
        canvas = InkCanvasView(frame: window.bounds)
        window.addSubview(canvas)
        model.attach(canvas, appearance: appearance)
        canvas.layoutIfNeeded()
        window.isHidden = false
    }

    override func tearDownWithError() throws {
        canvas.endTextEditing()
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    /// A table of `rows` × `columns` at (100, 400).
    private func addTable(rows: Int, columns: Int) throws -> InkObject {
        try XCTSkipUnless(model.hasCanvas, "tables need the canvas")
        model.addTable(rows: rows, columns: columns, at: CGPoint(x: 100, y: 400))
        let added = try XCTUnwrap(model.selectedObject(of: .table), "the new table is not selected")
        // Reloading the page shows the table as saved; it also clears the selection, so pick it again.
        model.reloadCurrentPageContent()
        canvas.layoutIfNeeded()
        model.reselect(InkSelection(objects: [added.id]))
        return try XCTUnwrap(canvas.pageView.object(added.id), "the new table is not on the page")
    }

    private func current(_ id: String) throws -> TableLayout {
        TableLayout(try XCTUnwrap(canvas.pageView.object(id)))
    }

    /// The row and column of the cell being edited.
    private func editing(_ id: String) throws -> (row: Int, column: Int)? {
        let layout = try current(id)
        guard let cell = canvas.pageView.editingCell else { return nil }
        for r in layout.rows.indices {
            for c in layout.columns.indices where layout.cellKey(row: r, column: c) == cell { return (r, c) }
        }
        return nil
    }

    private func editor() -> TextBoxEditorView? {
        func find(_ view: UIView) -> TextBoxEditorView? {
            (view as? TextBoxEditorView) ?? view.subviews.lazy.compactMap(find).first
        }
        return find(canvas)
    }

    // MARK: T4 keyboard

    func testTabMovesToTheNextCellAndAddsARowAtTheEnd() throws {
        let table = try addTable(rows: 2, columns: 2)
        let first = try XCTUnwrap(try current(table.id).cellKey(row: 0, column: 0))
        model.beginEditing(table, cell: first)
        // Tab and Shift-Tab are the cell's own key commands, ahead of the system's.
        let commands = try XCTUnwrap(editor()?.keyCommands)
        XCTAssertTrue(commands.contains { $0.input == "\t" && $0.modifierFlags.isEmpty && $0.wantsPriorityOverSystemBehavior })
        XCTAssertTrue(commands.contains { $0.input == "\t" && $0.modifierFlags == .shift })

        func tab(back: Bool = false) { editor()?.onTableAction?(back ? "previousCell" : "nextCell") }
        tab()
        XCTAssertEqual(try editing(table.id)?.column, 1)
        tab()
        XCTAssertEqual(try editing(table.id).map { [$0.row, $0.column] }, [1, 0], "Tab did not go on to the next row")
        tab(back: true)
        XCTAssertEqual(try editing(table.id).map { [$0.row, $0.column] }, [0, 1])
        // The last cell: Tab adds a row and goes on in its first cell.
        tab()
        tab()
        tab()
        XCTAssertEqual(try current(table.id).rows.count, 3)
        XCTAssertEqual(try editing(table.id).map { [$0.row, $0.column] }, [2, 0])
    }

    // MARK: T2 the pen opens a cell

    func testAPenTapOpensTheCellUnderIt() throws {
        let table = try addTable(rows: 3, columns: 3)
        let rect = try current(table.id).cellRect(row: 1, column: 2)
        XCTAssertTrue(canvas.pageView.tapObjectWithPen(at: CGPoint(x: rect.midX, y: rect.midY)))
        XCTAssertEqual(canvas.editingObjectID, table.id)
        XCTAssertEqual(try editing(table.id).map { [$0.row, $0.column] }, [1, 2])
    }

    // MARK: T7 right to left

    func testInARightToLeftTableTheFirstColumnIsOnTheRight() throws {
        let object = try XCTUnwrap(InkObject(fields: [
            "id": "o-1", "type": "table", "layer": "", "z": "a0", "x": 100, "y": 50, "w": 288, "h": 56, "rot": 0, "locked": false,
            "rows": [["id": "r1", "h": 28, "header": true], ["id": "r2", "h": 28]],
            "cols": [["id": "c1", "w": 96], ["id": "c2", "w": 96], ["id": "c3", "w": 96]],
            "cells": ["r1:c1": ["md": "الاسم"]], "style": ["dir": "rtl", "borders": "all"],
        ]))
        let layout = TableLayout(object)
        XCTAssertTrue(layout.rightToLeft)
        let first = layout.cellRect(row: 0, column: 0)
        XCTAssertEqual(first.maxX, layout.frame.maxX, accuracy: 0.01, "the first column is not on the right")
        XCTAssertEqual(layout.cellRect(row: 0, column: 2).minX, layout.frame.minX, accuracy: 0.01)
        XCTAssertEqual(layout.cell(at: CGPoint(x: 380, y: 60)).map { [$0.row, $0.column] }, [0, 0])
        XCTAssertEqual(layout.cell(at: CGPoint(x: 110, y: 60)).map { [$0.row, $0.column] }, [0, 2])
        // Left to right, the first column is on the left.
        var fields = object.fields
        fields["style"] = ["dir": "ltr", "borders": "all"]
        let ltr = TableLayout(try XCTUnwrap(InkObject(fields: fields)))
        XCTAssertEqual(ltr.cellRect(row: 0, column: 0).minX, ltr.frame.minX, accuracy: 0.01)
    }

    /// A tap on a cell line or just outside the table still opens the nearest cell (the owner's beta, #173).
    func testATapOnALineOpensTheNearestCell() throws {
        let object = try XCTUnwrap(InkObject(fields: [
            "id": "o-1", "type": "table", "layer": "", "z": "a0", "x": 100, "y": 50, "w": 288, "h": 56, "rot": 0, "locked": false,
            "rows": [["id": "r1", "h": 28, "header": true], ["id": "r2", "h": 28]],
            "cols": [["id": "c1", "w": 96], ["id": "c2", "w": 96], ["id": "c3", "w": 96]],
            "cells": [:], "style": ["dir": "ltr", "borders": "all"],
        ]))
        let layout = TableLayout(object)
        // Inside a cell: that cell.
        XCTAssertEqual(layout.nearestCell(to: CGPoint(x: 110, y: 60)).map { [$0.row, $0.column] }, [0, 0])
        // Just above the table, over the second column: the top cell of that column.
        XCTAssertEqual(layout.nearestCell(to: CGPoint(x: 250, y: 46)).map { [$0.row, $0.column] }, [0, 1])
        // Just below, past the last column: the bottom-right cell.
        XCTAssertEqual(layout.nearestCell(to: CGPoint(x: 392, y: 110)).map { [$0.row, $0.column] }, [1, 2])
    }
}
