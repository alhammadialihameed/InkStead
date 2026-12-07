// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

// The parts of flow 2 that the editor could not build before: the title
// bar's context line and notebook info, the pen box's order, names and
// opacity, the lasso's text, space and image actions, the page groups of the
// pages panel and the paper line of the Add page sheet.

// MARK: - Paper

/// A page's paper size by its name, from its size in points (A4 is 595 by
/// 842). The core gives a new page the size of the page before it.
enum PaperSizeName {
    private static let known: [(String, CGSize)] = [
        ("A4", CGSize(width: 595.28, height: 841.89)),
        ("Letter", CGSize(width: 612, height: 792)),
        ("A5", CGSize(width: 419.53, height: 595.28)),
        ("A3", CGSize(width: 841.89, height: 1190.55)),
        ("Legal", CGSize(width: 612, height: 1008)),
    ]

    /// "A4 portrait", "Letter landscape"; nil for a size without a name.
    static func describe(_ size: CGSize) -> String? {
        guard size.width > 0, size.height > 0 else { return nil }
        let portrait = size.height >= size.width
        let short = min(size.width, size.height), long = max(size.width, size.height)
        guard let match = known.first(where: { abs($0.1.width - short) < 2 && abs($0.1.height - long) < 2 }) else { return nil }
        return portrait ? L10n.tr("\(match.0) portrait") : L10n.tr("\(match.0) landscape")
    }

    /// The size name without the orientation ("A4"), as the info panel shows it.
    static func name(_ size: CGSize) -> String? {
        let short = min(size.width, size.height), long = max(size.width, size.height)
        return known.first(where: { abs($0.1.width - short) < 2 && abs($0.1.height - long) < 2 })?.0
    }
}

extension NotebookEditorModel {
    /// The page a new page takes its size from: the one before where it goes,
    /// or the first page when it goes first (the core's rule).
    func sizeNeighbor(for position: PagePosition) -> InkPageInfo? {
        let at: Int
        switch position {
        case .afterCurrent: at = currentIndex + 1
        case .beforeCurrent: at = currentIndex
        case .atEnd: at = pages.count
        }
        return pages.indices.contains(at - 1) ? pages[at - 1] : pages.first
    }

    /// The foot of the Add page sheet (flow 2, Templates A1): "Lined, A4
    /// portrait". The paper color is not stored per page, so it is left out.
    func paperSummary(template: String, position: PagePosition?) -> String {
        let name = PaperTemplate.title(template)
        let page = position.flatMap { sizeNeighbor(for: $0) } ?? currentPage
        guard let size = page?.size, let sized = PaperSizeName.describe(size) else { return name }
        return "\(name), \(sized)"
    }
}

// MARK: - Title bar

/// What the info panel says about a notebook (flow 2, Notebook info).
struct NotebookInfo: Equatable {
    var folder: String
    var created: Date?
    var modified: Date?
    var pages: Int
    var paper: String
    var sizeBytes: UInt64?
    var recordings: Int
    var cards: Int?
    var path: String

    /// "School", or "Library" for a notebook at the top.
    static func folderName(of path: String) -> String {
        let parent = LibraryPath.parent(path)
        return parent.isEmpty ? L10n.tr("Library") : LibraryPath.lastComponent(parent)
    }
}

extension NotebookEditorModel {
    /// "School · Page 48 of 48": the folder, then the page. A notebook at
    /// the top of the library has the page alone.
    var contextLine: String {
        guard !pages.isEmpty else { return "" }
        // During a replay the line says so (e2-replay, e2-replay-paused).
        if let replay = strokeReplay {
            return replay.playing ? L10n.tr("Replaying page \(currentIndex + 1)") : L10n.tr("Replay paused")
        }
        // The page in view while the flow scrolls, as the corner chip; at rest the live page.
        let shown = visiblePageIndex ?? currentIndex
        let page = L10n.tr("Page \(shown + 1) of \(pages.count)")
        let parent = LibraryPath.parent(notebookPath)
        guard !parent.isEmpty else { return page }
        return "\(LibraryPath.lastComponent(parent)) · \(page)"
    }

    /// The notebook's info; the card count comes later (`countCards`).
    func notebookInfo() -> NotebookInfo {
        let entry = notebookPath.isEmpty ? nil : try? library.item(notebookPath)
        let paper: String = {
            guard let page = currentPage else { return "" }
            let name = PaperTemplate.title(page.template)
            guard let size = PaperSizeName.name(page.size) else { return name }
            return "\(name), \(size)"
        }()
        return NotebookInfo(
            folder: NotebookInfo.folderName(of: notebookPath),
            created: entry.flatMap { $0.createdMs > 0 ? Date(timeIntervalSince1970: Double($0.createdMs) / 1000) : nil },
            modified: entry.flatMap { $0.modifiedMs > 0 ? Date(timeIntervalSince1970: Double($0.modifiedMs) / 1000) : nil },
            pages: pages.count,
            paper: paper,
            sizeBytes: entry.flatMap { $0.size > 0 ? $0.size : nil },
            recordings: audio.recordings.count,
            cards: nil,
            path: notebookPath
        )
    }

    /// Cards made from this notebook's pages: the distinct cards that mark
    /// any page. Nil without Study.
    func countCards() async -> Int? {
        guard let study = library.study else { return nil }
        let notebook = notebookID
        let ids = pages.map(\.id)
        return await Task.detached {
            var blocks = Set<String>()
            for id in ids {
                for mark in (try? study.pageCardMarks(notebook: notebook, page: id)) ?? [] {
                    blocks.insert(mark.deckFile + "#" + mark.block)
                }
            }
            return blocks.count
        }.value
    }

    /// The whole notebook as a PDF for Share; nil without the canvas core.
    func notebookPDF() -> URL? {
        guard hasCanvas else { return nil }
        let layerIDs = layers.filter { !$0.isDeleted }.map(\.id)
        return exportPDF(pageIDs: pages.map(\.id), layerIDs: layerIDs, tape: false)
    }

    /// "Find in notebook" (flow 5's search in handwriting, scans and
    /// transcripts), the hits of this notebook in page order.
    var canFindInNotebook: Bool { library is SourceSearchBackend && !notebookPath.isEmpty }

    func findInNotebook(_ query: String) async -> [InkSourceHit] {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, let backend = library as? SourceSearchBackend else { return [] }
        let path = notebookPath
        let libraryBox = UncheckedSendable(library)
        return await Task.detached {
            // The notebook's own name is no hit inside it.
            let hits = ((try? backend.searchIn(path, query: text, limit: 200).hits) ?? []).filter { $0.source != .title }
            // Words on its scans: on the page that carries them, boxed.
            return NotebookPictureReader.place(hits, library: libraryBox.value)
        }.value
    }

    /// Opens a hit's page with its words boxed.
    func openHit(_ hit: InkSourceHit) {
        if let pageID = hit.pageID {
            go(toPage: pageID)
            if !hit.boxes.isEmpty { showSearchBoxes(pageID: pageID, boxes: hit.boxes.map(\.rect)) }
        } else if let page = hit.page, pages.indices.contains(page) {
            go(to: page)
        }
    }
}

// MARK: - Pen box

extension InkColor {
    /// `#RRGGBBFF`: the color without its opacity, to match a palette color.
    static func opaque(_ hex: String) -> String {
        guard var color = InkColor(hex: hex) else { return hex.uppercased() }
        color.alpha = 1
        return color.hex
    }
}

extension NotebookEditorModel {
    /// The current pen's opacity, 0.1 to 1, kept in its color's alpha.
    var penOpacity: Double {
        InkColor(hex: activeStyleValue.color)?.alpha ?? 1
    }

    func setOpacity(_ value: Double) {
        let pen = tool.pen ?? lastPen
        guard var color = styles[pen].flatMap({ InkColor(hex: $0.color) }) else { return }
        color.alpha = min(max((value * 100).rounded() / 100, 0.1), 1)
        styles[pen]?.color = color.hex
        activePresetID = nil
    }

    /// The saved pen in use, for the pen box's name field and trash.
    var activePreset: InkPreset? {
        presets.first { $0.id == activePresetID }
    }

    /// Renames a saved pen; an empty name keeps the old one.
    func renamePreset(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = presets.firstIndex(where: { $0.id == id }), presets[index].name != trimmed else { return }
        var next = presets
        next[index].name = trimmed
        updatePresets(next)
    }

    /// Hold to reorder: `id` goes to where `target` is.
    func movePreset(_ id: String, onto target: String) {
        guard id != target, let from = presets.firstIndex(where: { $0.id == id }),
              let to = presets.firstIndex(where: { $0.id == target }) else { return }
        movePresets(from: IndexSet(integer: from), to: to > from ? to + 1 : to)
    }

    /// The pen box's trash: deletes the chosen saved pen.
    func deleteActivePreset() {
        guard let preset = activePreset else { return }
        deletePreset(preset)
        activePresetID = nil
    }
}

// MARK: - Lasso

/// Flow 5: where recognized handwriting goes after "Convert to text".
enum ConvertToTextDestination: Equatable {
    case replaceWithTextBox
    case insertIntoNote(String?)
}

/// Recognized lasso handwriting ready for "Replace with text box" or "Insert into note".
struct PendingTextConversion: Identifiable, Equatable {
    let id = UUID()
    var text: String
    let bounds: CGRect
    let notes: [LibraryEntry]
    var selectedNotePath: String?
}

/// Pure note lookup and text appending helpers for "Convert to text › Insert into note".
enum ConvertToTextHelper {
    /// Lists Markdown notes in `library`, preferring notes in the same folder or with a matching stem to `notebookPath`.
    static func candidateNotes(in library: LibraryBackend, near notebookPath: String) -> [LibraryEntry] {
        let all = collectNotes(in: library, folder: "")
        let notebookFolder = LibraryPath.parent(notebookPath)
        let notebookStem = URL(fileURLWithPath: notebookPath).deletingPathExtension().lastPathComponent.lowercased()
        return all.sorted { lhs, rhs in
            let lMatch = lhs.name.lowercased() == notebookStem
            let rMatch = rhs.name.lowercased() == notebookStem
            if lMatch != rMatch { return lMatch }
            let lSameFolder = LibraryPath.parent(lhs.path) == notebookFolder
            let rSameFolder = LibraryPath.parent(rhs.path) == notebookFolder
            if lSameFolder != rSameFolder { return lSameFolder }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    /// Appends `insertion` to `existing` Markdown note content cleanly.
    static func appendedText(existing: String, insertion: String) -> String {
        let cleaned = insertion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return existing }
        let trimmedExisting = existing.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedExisting.isEmpty {
            return cleaned + "\n"
        }
        if existing.hasSuffix("\n\n") {
            return existing + cleaned + "\n"
        }
        if existing.hasSuffix("\n") {
            return existing + "\n" + cleaned + "\n"
        }
        return existing + "\n\n" + cleaned + "\n"
    }

    private static func collectNotes(in library: LibraryBackend, folder: String) -> [LibraryEntry] {
        guard let entries = try? library.listFolder(folder, sort: SortSpec()) else { return [] }
        var out: [LibraryEntry] = []
        for entry in entries {
            if entry.kind == .folder {
                out.append(contentsOf: collectNotes(in: library, folder: entry.path))
            } else if entry.kind == .note {
                out.append(entry)
            }
        }
        return out
    }
}

extension NotebookEditorModel {
    /// "Convert to text": recognizes the selected handwriting and asks whether to
    /// "Replace with text box" or "Insert into note" (flow 5, `to-text`).
    @MainActor
    func prepareConvertSelectionToText() async {
        guard let box = selectionBounds, !canvasSelection.strokes.isEmpty else { return }
        guard !selectionIsLocked else {
            toast = EditorToast(message: CanvasL10n.tr("Unlock it first"))
            return
        }
        guard let image = Self.snapshot(selectedStrokes) else { return }
        let text = await Self.readText(image).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            toast = EditorToast(message: CanvasL10n.tr("No handwriting to read here"))
            return
        }
        let notes = ConvertToTextHelper.candidateNotes(in: library, near: notebookPath)
        pendingTextConversion = PendingTextConversion(
            text: text,
            bounds: box,
            notes: notes,
            selectedNotePath: notes.first?.path
        )
    }

    /// Executes the chosen destination for "Convert to text".
    /// - `.replaceWithTextBox` replaces the selected ink with a text box on the page.
    /// - `.insertIntoNote` appends the text to the chosen Markdown note (or creates one) without deleting the ink.
    @MainActor
    @discardableResult
    func applyTextConversion(_ conversion: PendingTextConversion, destination: ConvertToTextDestination) -> String? {
        pendingTextConversion = nil
        let text = conversion.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        switch destination {
        case .replaceWithTextBox:
            deleteSelection()
            addTextBox(at: conversion.bounds.origin, width: max(120, conversion.bounds.width), text: text, edit: false)
            toast = EditorToast(message: Self.convertedLine(text))
            return nil
        case .insertIntoNote(let requestedPath):
            do {
                let targetPath: String
                let targetTitle: String
                if let requestedPath, !requestedPath.isEmpty, let existing = try? library.item(requestedPath) {
                    targetPath = existing.path
                    targetTitle = existing.name
                } else {
                    let parent = notebookPath.isEmpty ? "" : LibraryPath.parent(notebookPath)
                    let baseTitle = notebook.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    let noteTitle = baseTitle.isEmpty ? CanvasL10n.tr("Converted notes") : baseTitle
                    let created = try library.createNote(in: parent, title: noteTitle)
                    targetPath = created.path
                    targetTitle = created.name
                }
                let note = try library.openNote(targetPath)
                let updated = ConvertToTextHelper.appendedText(existing: note.text(), insertion: text)
                try note.setText(updated)
                try note.save()
                toast = EditorToast(message: CanvasL10n.format("Inserted into “%@”", targetTitle))
                return targetPath
            } catch {
                report(error)
                return nil
            }
        }
    }

    /// "Convert to text": the handwriting read on the device replaces the ink
    /// as a text box in the same place (flow 2, Lasso A2). On the main actor:
    /// after reading, it changes the page, which lays out views.
    @MainActor
    func convertSelectionToText() async {
        guard let box = selectionBounds, !canvasSelection.strokes.isEmpty else { return }
        guard !selectionIsLocked else {
            toast = EditorToast(message: CanvasL10n.tr("Unlock it first"))
            return
        }
        guard let image = Self.snapshot(selectedStrokes) else { return }
        let text = await Self.readText(image).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            toast = EditorToast(message: CanvasL10n.tr("No handwriting to read here"))
            return
        }
        deleteSelection()
        addTextBox(at: box.origin, width: max(120, box.width), text: text, edit: false)
        toast = EditorToast(message: Self.convertedLine(text))
    }

    /// "Converted to text: “pendulum, L, θ”", lines joined and long text cut.
    static func convertedLine(_ text: String) -> String {
        var line = text.split(whereSeparator: \.isNewline).joined(separator: ", ")
        if line.count > 60 { line = String(line.prefix(59)) + "…" }
        return CanvasL10n.format("Converted to text: “%@”", line)
    }

    /// "Insert space above": room above the selection, three lines high.
    func insertSpaceAboveSelection() {
        guard let box = selectionBounds else { return }
        clearSelection()
        insertSpace(y: box.minY, dy: Self.spaceAbove)
        if errorMessage == nil, toast == nil {
            toast = EditorToast(message: CanvasL10n.tr("Space inserted above"))
        }
    }

    /// Three lines of lined paper.
    static let spaceAbove: CGFloat = 60.39

    /// The selection as a picture, for "Share as image".
    func selectionImage() -> UIImage? {
        guard let board, !canvasSelection.isEmpty else { return nil }
        if let fragment = try? board.copy(canvasSelection), let svg = try? board.fragmentSVG(fragment),
           let image = SVGImage(svg) {
            let size = image.viewBox.size
            if size.width > 0, size.height > 0 {
                return image.image(size: size, background: .white, scale: 3)
            }
        }
        return Self.snapshot(selectedStrokes)
    }

    /// The lasso bar's Delete, with the prototype's line.
    func deleteSelectionFromBar() {
        guard !selection.isEmpty, !selectionIsLocked else {
            deleteSelection()
            return
        }
        let count = selectionCountPhrase
        deleteSelection()
        toast = EditorToast(message: CanvasL10n.format("%@ deleted", count),
                            actionTitle: CanvasL10n.tr("Undo")) { [weak self] in self?.undo() }
    }
}

// MARK: - Pages panel

/// The pages under a heading of the outline (flow 2, Pages A1): the
/// heading, its first page and the pages up to the next heading.
struct PageGroup: Identifiable, Equatable {
    /// Nil for the pages before the first heading.
    var heading: String?
    var pages: [InkPageInfo]
    var id: String { pages.first?.id ?? heading ?? "" }
    /// The first page's number, from 1.
    var firstNumber: Int
}

enum PageGrouping {
    /// Groups `pages` under the outline's top-level headings, in page order.
    /// Empty when the notebook has no headings, so the panel shows the plain
    /// grid. A page with two headings goes under the first.
    static func groups(pages: [InkPageInfo], outline: [InkOutlineItem]) -> [PageGroup] {
        let index = Dictionary(uniqueKeysWithValues: pages.enumerated().map { ($1.id, $0) })
        var firstHeading: [Int: InkOutlineItem] = [:]
        for item in outline where item.parent.isEmpty && !item.pageDeleted {
            guard let at = index[item.pageID] else { continue }
            if let other = firstHeading[at], other.y <= item.y { continue }
            firstHeading[at] = item
        }
        guard !firstHeading.isEmpty else { return [] }
        var groups: [PageGroup] = []
        for (number, page) in pages.enumerated() {
            if let item = firstHeading[number] {
                groups.append(PageGroup(heading: item.title, pages: [page], firstNumber: number + 1))
            } else if groups.isEmpty {
                groups.append(PageGroup(heading: nil, pages: [page], firstNumber: number + 1))
            } else {
                groups[groups.count - 1].pages.append(page)
            }
        }
        return groups
    }

    /// The heading a page sits under, for the bookmarks list.
    static func heading(for pageID: String, in groups: [PageGroup]) -> String? {
        groups.first { group in group.pages.contains { $0.id == pageID } }?.heading
    }
}
