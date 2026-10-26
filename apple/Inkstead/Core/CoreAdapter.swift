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
    /// The library folder, for reading tile previews and opening files.
    private let root: URL

    init(path: String) throws {
        library = try InksteadCore.openLibrary(path: path)
        root = URL(fileURLWithPath: path, isDirectory: true)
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
// MARK: - Library, Markdown and search (M2)

extension EntryKind {
    init(_ kind: ItemKind) {
        switch kind {
        case .folder: self = .folder
        case .notebook: self = .notebook
        case .note: self = .note
        case .file: self = .file
        }
    }
}

extension SortSpec {
    /// Qualified: Foundation has a `SortOrder` too.
    var core: InksteadCore.SortOrder {
        let field: SortField
        switch key {
        case .name: field = .name
        case .modified: field = .modified
        case .created: field = .created
        case .size: field = .size
        case .kind: field = .kind
        }
        return InksteadCore.SortOrder(field: field, ascending: ascending, foldersFirst: foldersFirst)
    }
}

extension LibraryEntry {
    init(_ item: LibraryItem) {
        self.init(
            path: item.path, name: item.name, kind: EntryKind(item.kind), parent: item.parent,
            modifiedMs: item.modifiedMs, createdMs: item.createdMs, size: item.size,
            childCount: Int(item.childCount), notebookID: item.notebookId
        )
    }
}

extension TrashItem {
    init(_ entry: TrashEntry) {
        self.init(
            id: entry.id, name: entry.name, kind: EntryKind(entry.kind), originalParent: entry.originalParent,
            trashedMs: entry.trashedMs, daysLeft: Int(entry.daysLeft)
        )
    }
}

extension MarkdownSpanKind {
    init(_ kind: MdSpanKind) {
        switch kind {
        case .heading: self = .heading
        case .bold: self = .bold
        case .italic: self = .italic
        case .strike: self = .strike
        case .highlight: self = .highlight
        case .inlineCode: self = .inlineCode
        case .codeBlock: self = .codeBlock
        case .quote: self = .quote
        case .listMarker: self = .listMarker
        case .taskOpen: self = .taskOpen
        case .taskDone: self = .taskDone
        case .link: self = .link
        case .wikilink: self = .wikilink
        case .embed: self = .embed
        case .tag: self = .tag
        case .url: self = .url
        case .frontMatter: self = .frontMatter
        case .rule: self = .rule
        case .table: self = .table
        case .math: self = .math
        case .comment: self = .comment
        case .syntax: self = .syntax
        }
    }
}

extension IndexState {
    init(_ status: IndexStatus) {
        self.init(indexed: Int(status.indexed), total: Int(status.total), ready: status.ready)
    }
}

extension Mention {
    init(_ ref: LinkRef) {
        self.init(sourcePath: ref.sourcePath, sourceTitle: ref.sourceTitle, line: Int(ref.line), context: ref.context)
    }
}

/// Clamps a count or offset to the UInt32 the core takes.
private func u32(_ value: Int) -> UInt32 {
    UInt32(clamping: max(0, value))
}

extension CoreLibraryBackend {
    func listFolder(_ path: String, sort: SortSpec) throws -> [LibraryEntry] {
        try library.listFolder(path: path, sort: sort.core).map(LibraryEntry.init)
    }

    func item(_ path: String) throws -> LibraryEntry {
        try LibraryEntry(library.item(path: path))
    }

    func createFolder(in parent: String, name: String) throws -> LibraryEntry {
        try LibraryEntry(library.createFolder(parent: parent, name: name))
    }

    func createNote(in parent: String, title: String) throws -> LibraryEntry {
        try LibraryEntry(library.createNote(parent: parent, title: title))
    }

    func createNotebook(in parent: String, title: String) throws -> LibraryEntry {
        try LibraryEntry(library.createNotebookIn(parent: parent, title: title))
    }

    func rename(_ path: String, to newName: String) throws -> LibraryEntry {
        try LibraryEntry(library.renameItem(path: path, newName: newName))
    }

    func move(_ path: String, to newParent: String) throws -> LibraryEntry {
        try LibraryEntry(library.moveItem(path: path, newParent: newParent))
    }

    func importFile(at sourcePath: String, into parent: String) throws -> LibraryEntry {
        try LibraryEntry(library.importFile(sourcePath: sourcePath, parent: parent))
    }

    func trash(_ path: String) throws -> TrashItem {
        try TrashItem(library.trashItem(path: path))
    }

    func listTrash() throws -> [TrashItem] {
        try library.listTrash().map(TrashItem.init)
    }

    func restoreTrash(id: String) throws -> LibraryEntry {
        try LibraryEntry(library.restoreTrash(id: id))
    }

    func deleteTrash(id: String) throws {
        try library.deleteTrash(id: id)
    }

    func emptyTrash() throws {
        try library.emptyTrash()
    }

    @discardableResult
    func purgeTrash(retentionDays: Int) throws -> Int {
        try Int(library.purgeTrash(retentionDays: u32(retentionDays)))
    }

    func openNote(_ path: String) throws -> NoteBackend {
        try CoreNoteBackend(library.openNote(path: path))
    }

    func attachIndex(cacheDir: String) throws -> IndexState {
        try IndexState(library.attachIndex(cacheDir: cacheDir))
    }

    func reindex() throws -> IndexState {
        try IndexState(library.reindex())
    }

    func search(_ query: String, limit: Int) throws -> [SearchResult] {
        try library.search(query: query, limit: u32(limit)).map { hit in
            SearchResult(path: hit.path, title: hit.title, kind: EntryKind(hit.kind), snippet: hit.snippet, line: Int(hit.line))
        }
    }

    func quickSwitch(_ query: String, limit: Int) throws -> [LibraryEntry] {
        try library.quickSwitch(query: query, limit: u32(limit)).map(LibraryEntry.init)
    }

    func markOpened(_ path: String) throws {
        try library.markOpened(path: path)
    }

    func recent(limit: Int) throws -> [LibraryEntry] {
        try library.recent(limit: u32(limit)).map(LibraryEntry.init)
    }

    func backlinks(_ path: String) throws -> [Mention] {
        try library.backlinks(path: path).map(Mention.init)
    }

    func unlinkedMentions(_ path: String) throws -> [Mention] {
        try library.unlinkedMentions(path: path).map(Mention.init)
    }

    func resolveLink(_ target: String, from path: String) throws -> String? {
        try library.resolveLink(target: target, fromPath: path)
    }

    func tags() throws -> [TagInfo] {
        try library.tags().map { TagInfo(tag: $0.tag, count: Int($0.count)) }
    }

    func items(withTag tag: String) throws -> [LibraryEntry] {
        try library.itemsWithTag(tag: tag).map(LibraryEntry.init)
    }

    func preview(of path: String) -> String? {
        guard path.lowercased().hasSuffix(".md") else { return nil }
        let url = root.appendingPathComponent(path)
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 2048) else { return nil }
        // Cut at the last whole character; the read may end inside one.
        var text = String(decoding: data, as: UTF8.self)
        if text.hasSuffix("\u{FFFD}") { text.removeLast() }
        return MarkdownPreview.body(text)
    }

    func fileURL(for path: String) -> URL? {
        let url = root.appendingPathComponent(path)
        return FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) ? url : nil
    }

    func markdownSpans(_ text: String) -> [MarkdownSpan] {
        let spans = InksteadCore.markdownSpans(text: text)
        return spans.map { span in
            MarkdownSpan(start: Int(span.start), end: Int(span.end), kind: MarkdownSpanKind(span.kind), level: Int(span.level))
        }
    }

    func markdownHTML(_ text: String, notePath: String) -> String {
        // The library's version resolves links against this library.
        (try? library.markdownHtml(text: text, notePath: notePath))
            ?? InksteadCore.markdownHtml(text: text, notePath: notePath)
    }

    func noteProperties(_ text: String) -> [PropertyEntry] {
        let properties = InksteadCore.noteProperties(text: text)
        return properties.map { PropertyEntry(key: $0.key, value: $0.value) }
    }
}

final class CoreNoteBackend: NoteBackend {
    private let note: InkNote

    init(_ note: InkNote) {
        self.note = note
    }

    var path: String { note.path() }
    var title: String { note.title() }

    func text() -> String {
        note.text()
    }

    func replace(start: Int, length: Int, with text: String) throws {
        try note.replace(start: u32(start), len: u32(length), text: text)
    }

    func setText(_ text: String) throws {
        note.setText(text: text)
    }

    @discardableResult
    func undo() throws -> Bool {
        note.undo()
    }

    @discardableResult
    func redo() throws -> Bool {
        note.redo()
    }

    func canUndo() -> Bool {
        note.canUndo()
    }

    func canRedo() -> Bool {
        note.canRedo()
    }

    func save() throws {
        try note.save()
    }
}
#endif
