// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the UniFFI-generated module `InksteadCore` to the backend protocols in
// InkTypes.swift. Compiled only when the core framework is linked; otherwise
// the app uses StubCore.swift.
//
// Calls are written with `try` throughout. A generated function that does not
// throw only produces a warning there, so this file builds whichever way the
// core declares its errors.

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

// MARK: - Conversions

extension InkTool {
    init(_ tool: PenTool) {
        switch tool {
        case .ballpoint: self = .ballpoint
        case .fountain: self = .fountain
        case .pencil: self = .pencil
        case .highlighter: self = .highlighter
        }
    }

    var core: PenTool {
        switch self {
        case .ballpoint: .ballpoint
        case .fountain: .fountain
        case .pencil: .pencil
        case .highlighter: .highlighter
        }
    }
}

extension InkStyle {
    init(_ style: StrokeStyle) {
        self.init(tool: InkTool(style.tool), color: style.color, width: style.width)
    }

    var core: StrokeStyle {
        StrokeStyle(tool: tool.core, color: color, width: width)
    }
}

extension InkSample {
    var core: InkPoint {
        InkPoint(x: x, y: y, pressure: pressure, altitude: altitude, azimuth: azimuth, tMs: tMs)
    }
}

extension InkStroke {
    init(_ view: StrokeView) {
        self.init(
            id: view.id,
            style: InkStyle(view.style),
            bbox: CGRect(
                x: CGFloat(view.bbox.x), y: CGFloat(view.bbox.y),
                width: CGFloat(view.bbox.width), height: CGFloat(view.bbox.height)
            ),
            outline: view.outline,
            opacity: view.opacity
        )
    }
}

extension InkPageInfo {
    init(_ summary: PageSummary) {
        self.init(
            id: summary.id,
            index: Int(summary.index),
            template: summary.template,
            width: CGFloat(summary.width),
            height: CGFloat(summary.height),
            bookmarked: summary.bookmarked,
            modifiedMs: summary.modifiedMs
        )
    }
}

extension InkPreset {
    init(_ preset: PenPreset) {
        self.init(id: preset.id, name: preset.name, style: InkStyle(preset.style))
    }

    var core: PenPreset {
        PenPreset(id: id, name: name, style: style.core)
    }
}

extension InkPageChange {
    init(_ change: PageChange) {
        self.init(added: change.added.map(InkStroke.init), removed: change.removed)
    }
}

extension NotebookItem {
    init(_ summary: NotebookSummary) {
        self.init(
            id: summary.id,
            title: summary.title,
            kind: String(describing: summary.kind),
            modified: Date(timeIntervalSince1970: Double(summary.modifiedMs) / 1000)
        )
    }
}

// MARK: - Backends

final class CoreLibraryBackend: LibraryBackend {
    private let library: InkLibrary

    init(path: String) throws {
        library = try InksteadCore.openLibrary(path: path)
    }

    var isStub: Bool { false }

    func listNotebooks() throws -> [NotebookItem] {
        try library.listNotebooks().map(NotebookItem.init)
    }

    func createNotebook(title: String) throws -> NotebookItem {
        try NotebookItem(library.createNotebook(title: title))
    }

    func openNotebook(id: String) throws -> NotebookBackend {
        try CoreNotebookBackend(library.openNotebook(id: id))
    }

    func penPresets() throws -> [InkPreset] {
        try library.penPresets().map(InkPreset.init)
    }

    func setPenPresets(_ presets: [InkPreset]) throws {
        try library.setPenPresets(presets: presets.map(\.core))
    }

    func strokeOutline(style: InkStyle, points: [InkSample]) -> [Float] {
        (try? InksteadCore.strokeOutline(style: style.core, points: points.map(\.core))) ?? []
    }

    func builtinTemplates() -> [String] {
        (try? InksteadCore.builtinTemplates()) ?? PaperTemplate.fallbackNames
    }
}

final class CoreNotebookBackend: NotebookBackend {
    private let notebook: InkNotebook

    init(_ notebook: InkNotebook) {
        self.notebook = notebook
    }

    var id: String { (try? notebook.id()) ?? "" }
    var title: String { (try? notebook.title()) ?? "" }

    func pages() throws -> [InkPageInfo] {
        try notebook.pages().map(InkPageInfo.init)
    }

    func addPage(at index: Int, template: String) throws -> InkPageInfo {
        try InkPageInfo(notebook.addPage(at: UInt32(max(0, index)), template: template))
    }

    func movePage(from: Int, to: Int) throws {
        try notebook.movePage(from: UInt32(max(0, from)), to: UInt32(max(0, to)))
    }

    func duplicatePage(id: String) throws -> InkPageInfo {
        try InkPageInfo(notebook.duplicatePage(pageId: id))
    }

    func deletePage(id: String) throws {
        try notebook.deletePage(pageId: id)
    }

    func setTemplate(pageID: String, template: String) throws {
        try notebook.setTemplate(pageId: pageID, template: template)
    }

    func setBookmark(pageID: String, bookmarked: Bool) throws {
        try notebook.setBookmark(pageId: pageID, bookmarked: bookmarked)
    }

    func openPage(id: String) throws -> PageBackend {
        try CorePageBackend(notebook.openPage(pageId: id))
    }

    func pageSVG(pageID: String) throws -> String {
        try notebook.pageSvg(pageId: pageID)
    }
}

final class CorePageBackend: PageBackend {
    private let page: InkPage

    init(_ page: InkPage) {
        self.page = page
    }

    func summary() throws -> InkPageInfo {
        try InkPageInfo(page.summary())
    }

    func strokes() throws -> [InkStroke] {
        try page.strokes().map(InkStroke.init)
    }

    func addStroke(style: InkStyle, points: [InkSample]) throws -> InkStroke {
        try InkStroke(page.addStroke(style: style.core, points: points.map(\.core)))
    }

    func eraseStrokes(along path: [InkSample], radius: Float) throws -> InkPageChange {
        try InkPageChange(page.eraseStrokesAt(path: path.map(\.core), radius: radius))
    }

    func erasePartial(along path: [InkSample], radius: Float) throws -> InkPageChange {
        try InkPageChange(page.erasePartial(path: path.map(\.core), radius: radius))
    }

    func selectLasso(polygon: [Float]) throws -> [String] {
        try page.selectLasso(polygon: polygon)
    }

    func transform(ids: [String], by t: CGAffineTransform) throws -> InkPageChange {
        let m = Affine(
            a: Float(t.a), b: Float(t.b), c: Float(t.c), d: Float(t.d),
            tx: Float(t.tx), ty: Float(t.ty)
        )
        return try InkPageChange(page.transform(ids: ids, m: m))
    }

    func delete(ids: [String]) throws -> InkPageChange {
        try InkPageChange(page.delete(ids: ids))
    }

    func undo() throws -> InkPageChange {
        try InkPageChange(page.undo())
    }

    func redo() throws -> InkPageChange {
        try InkPageChange(page.redo())
    }

    func canUndo() -> Bool {
        (try? page.canUndo()) ?? false
    }

    func canRedo() -> Bool {
        (try? page.canRedo()) ?? false
    }

    func save() throws {
        try page.save()
    }
}
#endif
