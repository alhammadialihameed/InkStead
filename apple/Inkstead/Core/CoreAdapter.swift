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
        case .calligraphy: self = .calligraphy
        case .softPaint: self = .softpaint
        case .brush: self = .brush
        case .tape: self = .tape
        case .watercolor: self = .watercolor
        }
    }

    var core: PenTool {
        switch self {
        case .ballpoint: .ballpoint
        case .fountain: .fountain
        case .pencil: .pencil
        case .highlighter: .highlighter
        case .calligraphy: .calligraphy
        case .softpaint: .softPaint
        case .brush: .brush
        case .tape: .tape
        case .watercolor: .watercolor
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
        applyCanvasFields(view)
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
            modifiedMs: summary.modifiedMs,
            rotation: Int(summary.rotation)
        )
        applyCanvasFields(summary)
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
        applyCanvasFields(change)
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

final class CoreLibraryBackend: LibraryBackend, SampleNotebookBackend {
    let library: InkLibrary
    /// The library folder, for reading tile previews and opening files.
    private let root: URL
    let events = LibraryEventHub()

    /// Opens the library with the device id and the folder for device keys
    /// the app keeps in its private storage (never inside the library).
    /// With `cloudFolder` the library sits in a folder a provider syncs (M8):
    /// other devices' changes come in with `rescan()`.
    convenience init(path: String, appDataDir: String, deviceID: String, cloudFolder: Bool = false) throws {
        let library = cloudFolder
            ? try InksteadCore.openLibraryInCloudFolder(path: path, appDataDir: appDataDir, deviceId: deviceID)
            : try InksteadCore.openLibraryWith(path: path, appDataDir: appDataDir, deviceId: deviceID)
        self.init(library: library, path: path)
    }

    /// Wraps a library the core already opened (join or recover).
    init(library: InkLibrary, path: String) {
        self.library = library
        root = URL(fileURLWithPath: path, isDirectory: true)
        try? library.setObserver(observer: CoreLibraryObserver(hub: events))
        installLanAdapter()
    }

    deinit {
        try? library.setObserver(observer: nil)
        try? library.setLanAdapter(adapter: nil)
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

    func movePages(from: String, pageIDs: [String], to: String) throws -> [String] {
        try library.movePages(from: from, pageIds: pageIDs, to: to)
    }

    func undoMovePages(from: String, pageIDs: [String], to: String, copies: [String]) throws {
        try library.undoMovePages(from: from, pageIds: pageIDs, to: to, copies: copies)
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

    func wetStroke(style: InkStyle) -> WetInkStroke {
        CoreWetStroke(style: style)
    }

    func builtinTemplates() -> [String] {
        (try? InksteadCore.builtinTemplates()) ?? PaperTemplate.fallbackNames
    }
}

/// The core's wet ink (#190): only the new samples cross over per event.
final class CoreWetStroke: WetInkStroke {
    private let stroke: WetStroke

    init(style: InkStyle) {
        stroke = WetStroke(style: style.core)
    }

    func add(_ samples: [InkSample], predicted: [InkSample]) -> WetInkUpdate {
        let ink = stroke.add(points: samples.map(\.core), predicted: predicted.map(\.core))
        return WetInkUpdate(restart: ink.restart, piece: ink.piece, live: ink.live)
    }
}

final class CoreNotebookBackend: NotebookBackend {
    let notebook: InkNotebook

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

    func deletedPages() -> [InkDeletedPage] {
        notebook.deletedPages().map {
            InkDeletedPage(page: InkPageInfo($0.page), deletedMs: $0.deletedMs, daysLeft: Int($0.daysLeft))
        }
    }

    func restorePage(id: String) throws -> InkPageInfo {
        try InkPageInfo(notebook.restorePage(pageId: id))
    }

    func setTemplate(pageID: String, template: String) throws {
        try notebook.setTemplate(pageId: pageID, template: template)
    }

    func setBookmark(pageID: String, bookmarked: Bool) throws {
        try notebook.setBookmark(pageId: pageID, bookmarked: bookmarked)
    }

    func rotatePages(ids: [String], quarters: Int) throws -> [InkPageInfo] {
        try notebook.rotatePages(pageIds: ids, quarters: Int32(quarters)).map(InkPageInfo.init)
    }

    func openPage(id: String) throws -> PageBackend {
        try CorePageBackend(notebook.openPage(pageId: id))
    }

    func pageSVG(pageID: String) throws -> String {
        try notebook.pageSvg(pageId: pageID)
    }

    func pagesToRecognize() -> [String] {
        (try? notebook.pagesToRecognize(ignoreMarks: true)) ?? []
    }
}

final class CorePageBackend: PageBackend {
    let page: InkPage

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

    func takeRemoteChange() -> InkPageChange {
        (try? InkPageChange(page.takeRemoteChange())) ?? InkPageChange()
    }

    func recognizedText() -> String? {
        guard let text = try? page.recognizedText(ignoreMarks: true), text.current else { return nil }
        return text.text
    }

    func recognizePage() throws -> String? {
        let settings = RecognizeSettings(
            langs: VisionTextReader.preferredLanguages, ignoreMarks: true, coreOnly: false, context: nil
        )
        let text = try page.recognizeForSearch(platform: VisionTextReader(), settings: settings)
        return text.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text.text
    }
}
extension CorePageBackend: RecognizedWordsBackend {
    func recognizedWords() -> [RecognizedWordInfo] {
        guard let text = try? page.recognizedText(ignoreMarks: true) else { return [] }
        return text.words.map {
            RecognizedWordInfo(
                text: $0.text,
                rect: CGRect(x: CGFloat($0.rect.x), y: CGFloat($0.rect.y), width: CGFloat($0.rect.width), height: CGFloat($0.rect.height)),
                line: Int($0.line), strokes: $0.strokes
            )
        }
    }

    func correctRecognizedWord(strokes: [String], text: String) throws -> Bool {
        try page.correctRecognizedWord(strokes: strokes, text: text) != nil
    }

    func readStrokes(_ ids: [String]) throws -> String {
        let settings = RecognizeSettings(
            langs: VisionTextReader.preferredLanguages, ignoreMarks: true, coreOnly: false, context: nil
        )
        return try page.recognizeSelection(ids: ids, platform: VisionTextReader(), settings: settings)
            .text.trimmingCharacters(in: .whitespacesAndNewlines)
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
            childCount: Int(item.childCount), notebookID: item.notebookId, encrypted: item.encrypted,
            color: item.color, symbol: item.symbol, cover: item.cover, pinned: item.pinned,
            locked: item.locked, titleHidden: item.titleHidden
        )
    }
}

extension TrashItem {
    init(_ entry: TrashEntry) {
        self.init(
            id: entry.id, name: entry.name, kind: EntryKind(entry.kind), originalParent: entry.originalParent,
            trashedMs: entry.trashedMs, daysLeft: Int(entry.daysLeft), locked: entry.locked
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
        // M6
        case .callout: self = .callout
        case .mathBlock: self = .mathBlock
        case .mermaid: self = .mermaid
        case .codeLang: self = .codeLang
        case .div: self = .div
        case .columnBreak: self = .columnBreak
        case .slideBreak: self = .slideBreak
        case .speakerNote: self = .speakerNote
        case .taskField: self = .taskField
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

    func addSampleNotebook(parent: String, sampleJSON: String) throws -> LibraryEntry {
        try LibraryEntry(library.addSampleNotebook(parent: parent, sampleJson: sampleJSON))
    }

    func rename(_ path: String, to newName: String) throws -> LibraryEntry {
        try LibraryEntry(library.renameItem(path: path, newName: newName))
    }

    func titleFromHeading(_ path: String, untitled: String) throws -> LibraryEntry? {
        try library.titleFromHeading(path: path, untitled: untitled).map(LibraryEntry.init)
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

    func indexStatus() -> IndexState? {
        IndexState(library.indexStatus())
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
        try Perf.measure("mark opened") { try library.markOpened(path: path) }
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

    func renameTag(_ oldTag: String, to newTag: String) throws -> TagOperationResult {
        let report = try library.renameTag(oldTag: oldTag, newTag: newTag)
        return TagOperationResult(
            changedNotes: Int(report.changedNotes),
            skippedLockedNotes: Int(report.skippedLockedNotes)
        )
    }

    func mergeTags(from sourceTag: String, into targetTag: String) throws -> TagOperationResult {
        let report = try library.mergeTags(sourceTag: sourceTag, targetTag: targetTag)
        return TagOperationResult(
            changedNotes: Int(report.changedNotes),
            skippedLockedNotes: Int(report.skippedLockedNotes)
        )
    }

    @discardableResult
    func removeTag(_ tag: String, fromNote path: String) throws -> Bool {
        try library.removeTagFromNote(path: path, tag: tag)
    }

    func listSavedSearches() throws -> [SavedSearchEntry] {
        try library.listSavedSearches().map { search in
            SavedSearchEntry(
                id: search.id,
                name: search.name,
                query: search.query,
                folder: search.folder,
                tag: search.tag,
                kind: search.kind
            )
        }
    }

    func saveSearch(_ search: SavedSearchEntry) throws -> SavedSearchEntry {
        let saved = try library.saveSearch(
            search: SavedSearch(
                id: search.id,
                name: search.name,
                query: search.query,
                folder: search.folder,
                tag: search.tag,
                kind: search.kind
            )
        )
        return SavedSearchEntry(
            id: saved.id,
            name: saved.name,
            query: saved.query,
            folder: saved.folder,
            tag: saved.tag,
            kind: saved.kind
        )
    }

    func deleteSavedSearch(id: String) throws {
        try library.deleteSavedSearch(id: id)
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

    var retiredByLock: Bool { note.retiredByLock() }
    var path: String { note.path() }
    var title: String { note.title() }

    func text() -> String {
        note.text()
    }

    func replace(start: Int, length: Int, with text: String) throws {
        try note.replace(start: u32(start), len: u32(length), text: text)
    }

    func setText(_ text: String) throws {
        guard !retiredByLock else { throw InksteadError.Locked(detail: "Note closed by lock") }
        note.setText(text: text)
    }

    func setTextInParts(_ text: String) throws {
        guard !retiredByLock else { throw InksteadError.Locked(detail: "Note closed by lock") }
        note.setTextInParts(text: text)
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

    func takeRemoteEdits() -> [RemoteTextEdit] {
        let edits = (try? note.takeRemoteEdits()) ?? []
        return edits.map { RemoteTextEdit(start: Int($0.start), length: Int($0.len), text: $0.text) }
    }

    func hasRemoteEdits() -> Bool {
        note.hasRemoteEdits()
    }
}
// MARK: - Sync (M2b)

extension SyncPhase {
    init(_ state: SyncState) {
        switch state {
        case .off: self = .off
        case .connecting: self = .connecting
        case .online: self = .online
        case .offline: self = .offline
        case .error: self = .error
        }
    }
}

extension SyncInfo {
    init(_ status: SyncStatus) {
        self.init(
            phase: SyncPhase(status.state), server: status.server, pending: Int(status.pending),
            lastSyncedMs: status.lastSyncedMs, deviceCount: Int(status.deviceCount), message: status.message,
            transports: status.transports.map(SyncTransport.init), lanPeers: Int(status.lanPeers),
            lastChangeDevice: status.lastChangeDevice, lastChangeMs: status.lastChangeMs
        )
    }
}

extension SyncDevice {
    init(_ device: DeviceInfo) {
        self.init(
            id: device.id, name: device.name, platform: device.platform,
            lastSeenMs: device.lastSeenMs, isThisDevice: device.thisDevice,
            fingerprint: device.fingerprint, joinedMs: device.joinedMs
        )
    }
}

extension SyncDeviceDetails {
    init(_ details: DeviceDetails) {
        self.init(
            id: details.id,
            name: details.name,
            platform: details.platform,
            lastSeenMs: details.lastSeenMs,
            isThisDevice: details.thisDevice,
            fingerprint: details.fingerprint,
            joinedMs: details.joinedMs,
            transports: details.transports.map(SyncTransport.init),
            pending: Int(details.pending),
            online: details.online
        )
    }
}

extension MoveSyncServerResult {
    init(_ result: MoveServerResult) {
        self.init(
            previousServer: result.previousServer,
            newServer: result.newServer,
            unmovableFiles: result.unmovableFiles,
            oldServerDeleted: result.oldServerDeleted,
            oldServerDeleteError: result.oldServerDeleteError,
            status: SyncInfo(result.status)
        )
    }
}

extension SyncNoticeSeverity {
    init(_ level: SyncNoticeLevel) {
        switch level {
        case .info: self = .info
        case .warning: self = .warning
        case .error: self = .error
        }
    }
}

extension SyncNoticeInfo {
    init(_ notice: SyncNotice) {
        self.init(
            id: notice.id,
            timestampMs: notice.timestampMs,
            level: SyncNoticeSeverity(notice.level),
            code: notice.code,
            message: notice.message,
            detail: notice.detail
        )
    }
}

extension LibraryEvent {
    init(_ change: LibraryChange) {
        let kind: LibraryEventKind
        switch change.kind {
        case .tree: kind = .tree
        case .document: kind = .document
        case .status: kind = .status
        case .settings: kind = .settings
        case .handoff: kind = .handoff
        case .presence: kind = .presence
        case .members: kind = .members
        }
        self.init(kind: kind, path: change.path)
    }
}

/// The core calls `onChange` on one of its own threads; the hub passes the
/// event on and the listeners hop to the main thread themselves.
final class CoreLibraryObserver: LibraryObserver, @unchecked Sendable {
    private weak var hub: LibraryEventHub?

    init(hub: LibraryEventHub) {
        self.hub = hub
    }

    func onChange(change: LibraryChange) {
        hub?.post(LibraryEvent(change))
    }
}

extension CoreLibraryBackend {
    func syncStatus() -> SyncInfo {
        var info = (try? SyncInfo(library.syncStatus())) ?? .off
        info.configured = library.configuredTransports().map(SyncTransport.init)
        info.secretsMissing = library.syncSecretsMissing()
        info.secretsUnavailable = library.syncSecretsUnavailable()
        return info
    }

    func enableSync(serverURL: String, deviceName: String, platform: String) throws -> SyncInfo {
        try SyncInfo(library.enableSync(serverUrl: serverURL, deviceName: deviceName, platform: platform))
    }

    func disableSync() throws {
        try library.disableSync()
    }

    func moveSyncServer(serverURL: String, inviteToken: String?, deleteFromOldServer: Bool) throws -> MoveSyncServerResult {
        try MoveSyncServerResult(library.moveSyncServer(
            serverUrl: serverURL,
            inviteToken: inviteToken,
            deleteFromOldServer: deleteFromOldServer
        ))
    }

    func deleteOldSyncServer(oldServerURL: String) throws {
        try library.deleteOldSyncServer(oldServerUrl: oldServerURL)
    }

    func pairingOffer() throws -> PairingInfo {
        let offer = try library.pairingOffer()
        return PairingInfo(qrPayload: offer.qrPayload, code: offer.code, words: offer.words, expiresMs: offer.expiresMs)
    }

    func pairingRequest() -> PairingRequestInfo? {
        guard let request = library.pairingRequest(), !request.id.isEmpty else { return nil }
        return PairingRequestInfo(id: request.id, deviceName: request.deviceName, platform: request.platform, confirmCode: request.confirmCode)
    }

    func answerPairing(id: String, accept: Bool) throws {
        try library.answerPairing(id: id, accept: accept)
    }

    func devices() throws -> [SyncDevice] {
        try library.devices().map(SyncDevice.init)
    }

    func deviceDetails(id: String) -> SyncDeviceDetails? {
        library.deviceDetails(id: id).map(SyncDeviceDetails.init)
    }

    func syncNotices() -> [SyncNoticeInfo] {
        library.syncNotices().map(SyncNoticeInfo.init)
    }

    func clearSyncNotices() throws {
        try library.clearSyncNotices()
    }

    func revokeDevice(id: String) throws {
        try library.revokeDevice(id: id)
    }

    func recoveryCode() throws -> String {
        try library.recoveryCode()
    }

    func setOnline(_ online: Bool) {
        try? library.setOnline(online: online)
    }

    func pauseSync() {
        try? library.pause()
    }

    func resumeSync() {
        try? library.resume()
    }

    func syncNow() {
        try? library.syncNow()
    }

    func setting(_ key: String) -> String? {
        (try? library.setting(key: key)) ?? nil
    }

    func setSetting(_ key: String, value: String) throws {
        try library.setSetting(key: key, value: value)
    }

    func setPosition(path: String, pageID: String?) {
        try? library.setPosition(path: path, pageId: pageID)
    }

    func handoff() -> HandoffInfo? {
        guard let handoff = (try? library.handoff()) ?? nil else { return nil }
        return HandoffInfo(path: handoff.path, pageID: handoff.pageId, deviceName: handoff.deviceName, atMs: handoff.atMs)
    }
}

/// A join waiting for the other device, around the core's `JoinPending`.
final class CorePendingJoin: PendingJoin, @unchecked Sendable {
    private let pending: JoinPending
    private let targetDir: String
    let confirmCode: String

    init(_ pending: JoinPending, targetDir: String) {
        self.pending = pending
        self.targetDir = targetDir
        confirmCode = pending.confirmCode()
    }

    func finish() throws -> LibraryBackend {
        CoreLibraryBackend(library: try pending.finish(), path: targetDir)
    }

    func cancel() {
        pending.cancel()
    }
}

/// The free functions for a new device. They wait for the network, so the
/// app calls them off the main thread.
enum CoreSync {
    static func startJoin(
        offer: String, serverURL: String?, targetDir: String, appDataDir: String, deviceName: String, platform: String
    ) throws -> CorePendingJoin {
        let pending = try InksteadCore.startJoin(
            offer: offer, serverUrl: serverURL, targetDir: targetDir, appDataDir: appDataDir,
            deviceName: deviceName, platform: platform
        )
        return CorePendingJoin(pending, targetDir: targetDir)
    }

    static func recoverLibrary(
        recoveryCode: String, serverURL: String, targetDir: String, appDataDir: String, deviceName: String, platform: String
    ) throws -> CoreLibraryBackend {
        let library = try InksteadCore.recoverLibrary(
            recoveryCode: recoveryCode, serverUrl: serverURL, targetDir: targetDir, appDataDir: appDataDir,
            deviceName: deviceName, platform: platform
        )
        return CoreLibraryBackend(library: library, path: targetDir)
    }

    static func newDeviceID() -> String {
        InksteadCore.newDeviceId()
    }

    static func deviceFingerprint(_ deviceID: String) throws -> String {
        try InksteadCore.deviceFingerprint(deviceId: deviceID)
    }
}

// MARK: - ORG-20

extension CoreLibraryBackend: AssistantBackend {
    var assistantShowsNotes: Bool { library.assistantShowsNotes() }

    func assistantFindNotes(_ query: String, limit: Int, appLocked: Bool) throws -> [AssistantNoteInfo] {
        try library.assistantFindNotes(query: query, limit: UInt32(max(0, limit)), appLocked: appLocked).map {
            AssistantNoteInfo(path: $0.path, title: $0.title, firstLine: $0.firstLine)
        }
    }

    func assistantOpenNote(_ path: String, appLocked: Bool) throws -> AssistantNoteInfo {
        let n = try library.assistantOpenNote(path: path, appLocked: appLocked)
        return AssistantNoteInfo(path: n.path, title: n.title, firstLine: n.firstLine)
    }

    func assistantNewNote(text: String, lock: AssistantLock) throws -> String {
        try library.assistantNewNote(
            text: text, appLocked: lock.appLocked, capturesWhileLocked: lock.capturesWhileLocked
        ).path
    }

    func assistantAddToNote(_ path: String, text: String, appLocked: Bool, capturesWhileLocked: Bool) throws {
        try library.assistantAddToNote(
            path: path, text: text, appLocked: appLocked, capturesWhileLocked: capturesWhileLocked)
    }

    func assistantNewNotebook(title: String, lock: AssistantLock) throws -> String {
        if lock.appLocked { throw AssistantFailure.locked }
        return try createNotebook(in: "", title: AssistantLibrary.notebookTitle(title)).path
    }

    func assistantAddTask(_ text: String, due: String?, lock: AssistantLock) throws {
        _ = try library.assistantAddTask(
            text: text, due: due, appLocked: lock.appLocked, capturesWhileLocked: lock.capturesWhileLocked)
    }
}
#endif
