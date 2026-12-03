// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

// Saving a scan (flow 10, Save A1–A3): a new PDF through the core's import,
// notebook pages with the scan as the picture the person writes on, or a
// PDF next to a note and embedded in it the way the note editor embeds
// files (`![[file]]`).

/// What Save does, worked out from the sheet; kept apart for tests.
struct ScanSavePlan: Equatable {
    var destination: ScanDestination
    var name: String
    var folder: String
    /// Notebook pages from a notebook: its id, title and the page they go after.
    var notebook: (id: String, title: String, after: Int)?
    /// Note attachment: the note it goes into.
    var notePath: String?
    var pages: Int

    static func == (a: ScanSavePlan, b: ScanSavePlan) -> Bool {
        a.destination == b.destination && a.name == b.name && a.folder == b.folder && a.notePath == b.notePath
            && a.pages == b.pages && a.notebook?.id == b.notebook?.id && a.notebook?.after == b.notebook?.after
    }

    /// The file the PDF gets.
    var fileName: String { ScanRules.fileName(name) + ".pdf" }

    /// Where the PDF goes: next to the note for an attachment.
    var targetFolder: String {
        if destination == .attachment, let notePath { return LibraryPath.parent(notePath) }
        return folder
    }

    /// The button's words.
    var buttonTitle: String { ScanRules.saveTitle(destination, pages: pages, notebook: destination == .notebook ? notebook?.title : nil) }

    /// The line under the fields.
    var pathLine: String {
        switch destination {
        case .pdf: return ScanRules.pathLine(folder: folder, name: name, destination: .pdf)
        case .notebook:
            if let notebook {
                return ScanL10n.format("Pages %lld to %lld of %@", notebook.after + 2, notebook.after + 1 + pages, notebook.title)
            }
            return ScanRules.pathLine(folder: folder, name: name, destination: .notebook)
        case .attachment:
            guard let notePath else { return ScanL10n.tr("Pick the note it goes in") }
            return ScanRules.pathLine(folder: LibraryPath.parent(notePath), name: name, destination: .pdf)
        }
    }

    /// Why Save cannot go yet, or nil.
    var problem: String? {
        if pages == 0 { return ScanL10n.tr("There are no pages to save") }
        switch destination {
        case .pdf:
            return name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ScanL10n.tr("Give the scan a name first") : nil
        case .notebook:
            return notebook == nil && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ScanL10n.tr("Give the scan a name first") : nil
        case .attachment:
            if notePath == nil { return ScanL10n.tr("Pick the note it goes in") }
            return name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? ScanL10n.tr("Give the scan a name first") : nil
        }
    }

    /// Whether the saved scan is a PDF the core can recognize.
    var makesPDF: Bool { destination != .notebook }
    /// The embed that goes into the note.
    static func embed(_ fileName: String) -> String { "![[\(fileName)]]" }

    /// The note's text with the embed at its end, on a line of its own.
    static func appending(_ embed: String, to text: String) -> String {
        let body = text.hasSuffix("\n") || text.isEmpty ? text : text + "\n"
        return body + (body.isEmpty ? "" : "\n") + embed + "\n"
    }
}

/// What a save made, for the result.
enum ScanSaved {
    case pdf(LibraryEntry)
    case notebook(LibraryEntry, firstPage: Int)
    case pages(notebookID: String, firstPageID: String?)
    case attachment(pdf: LibraryEntry, note: LibraryEntry)
}

enum ScanSaver {
    enum Failure: LocalizedError {
        case unreadable, noCanvas
        /// A finished page's picture can't be read: no blank page is made instead.
        case unreadablePage(Int)

        var errorDescription: String? {
            switch self {
            case .unreadable: ScanL10n.tr("The scanned pages could not be read")
            case .noCanvas: ScanL10n.tr("Notebook pages need the full app; this build has no canvas.")
            case .unreadablePage(let index): ScanL10n.format("Page %lld can't be read, so nothing was saved.", index + 1)
            }
        }
    }

    /// The finished pages as JPEG pictures with their pixel sizes. Slow.
    static func finished(_ pages: [ScanPage]) throws -> [(jpeg: Data, size: CGSize)] {
        try pages.map { page in
            guard let image = ScanImaging.render(page), let jpeg = ScanImaging.jpeg(image) else { throw Failure.unreadable }
            return (jpeg, CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale))
        }
    }

    /// One PDF page per picture, A4 wide. A picture that can't be read stops it: no blank page.
    static func pdfData(_ pictures: [(jpeg: Data, size: CGSize)]) throws -> Data {
        let images = pictures.map { UIImage(data: $0.jpeg) }
        if let bad = images.firstIndex(where: { $0 == nil }) { throw Failure.unreadablePage(bad) }
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: Units.a4))
        return renderer.pdfData { context in
            for (picture, image) in zip(pictures, images) {
                let size = ScanRules.pdfPageSize(for: picture.size)
                context.beginPage(withBounds: CGRect(origin: .zero, size: size), pageInfo: [:])
                // Drawn from the JPEG, so the PDF keeps it compressed.
                image?.draw(in: CGRect(origin: .zero, size: size))
            }
        }
    }

    /// Writes the PDF in a folder of its own and imports it into the library.
    static func importPDF(_ data: Data, named fileName: String, into folder: String, library: LibraryBackend) throws -> LibraryEntry {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("scan-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent(fileName)
        try data.write(to: file)
        return try library.importFile(at: file.path(percentEncoded: false), into: folder)
    }

    /// Saves the scan as the plan says. Slow: call off the main thread.
    static func save(_ pages: [ScanPage], plan: ScanSavePlan, library: LibraryBackend) throws -> ScanSaved {
        try saveWithPictures(pages, plan: plan, library: library).saved
    }

    /// Saves the scan; for notebook pages also the pictures they carry
    /// (`assets/<file>`, in page order), to recognize. Slow: call off the
    /// main thread.
    static func saveWithPictures(_ pages: [ScanPage], plan: ScanSavePlan, library: LibraryBackend) throws -> (saved: ScanSaved, pictures: [String]) {
        let pictures = try finished(pages)
        switch plan.destination {
        case .pdf:
            return (.pdf(try importPDF(try pdfData(pictures), named: plan.fileName, into: plan.folder, library: library)), [])
        case .attachment:
            guard let notePath = plan.notePath else { throw Failure.unreadable }
            let pdf = try importPDF(try pdfData(pictures), named: plan.fileName, into: plan.targetFolder, library: library)
            let note = try library.openNote(notePath)
            try note.setText(ScanSavePlan.appending(ScanSavePlan.embed(pdf.fileName), to: note.text()))
            try note.save()
            return (.attachment(pdf: pdf, note: try library.item(notePath)), [])
        case .notebook:
            if let target = plan.notebook {
                let added = try addPages(pictures, to: target.id, after: target.after, library: library)
                return (.pages(notebookID: target.id, firstPageID: added.first?.pageID), added.map(\.src))
            }
            var entry = try library.createNotebook(in: plan.folder, title: ScanRules.fileName(plan.name))
            guard let id = entry.notebookID else { throw Failure.noCanvas }
            let notebook = try library.openNotebook(id: id)
            // The new notebook's empty first page gives way to the scan.
            let blank = try notebook.pages().first
            let added = try addPages(pictures, to: id, after: -1, library: library)
            if let blank { try notebook.deletePage(id: blank.id) }
            // Its tile shows the first scanned page, as a scanned PDF's does:
            // the scan itself as the cover (the core draws page covers
            // without their pictures).
            if let first = pictures.first, let covered = try? library.setNotebookCoverImage(entry.path, data: first.jpeg, ext: "jpg") {
                entry = covered
            }
            return (.notebook(entry, firstPage: 0), added.map(\.src))
        }
    }

    /// Adds one page per picture after page `after` (-1: at the start),
    /// each with the picture over the whole page, locked, to write on.
    /// Returns the new pages with their pictures, in order.
    @discardableResult
    static func addPages(_ pictures: [(jpeg: Data, size: CGSize)], to notebookID: String, after: Int, library: LibraryBackend) throws -> [(pageID: String, src: String)] {
        let notebook = try library.openNotebook(id: notebookID)
        guard let canvas = notebook as? CanvasNotebookBackend else { throw Failure.noCanvas }
        var added: [(pageID: String, src: String)] = []
        for (offset, picture) in pictures.enumerated() {
            let info = try notebook.addPage(at: after + 1 + offset, template: "blank")
            let page = try notebook.openPage(id: info.id)
            guard let canvasPage = page as? CanvasPageBackend else { throw Failure.noCanvas }
            let src = try canvas.addAsset(picture.jpeg, ext: "jpg")
            added.append((info.id, src))
            let rect = fit(picture.size, in: info.size)
            let json = InkObject.json(type: "image", rect: rect, extra: [
                "src": src, "alt": ScanL10n.tr("Scanned page"), "opacity": 1, "flipH": false, "flipV": false, "locked": true,
            ])
            _ = try canvasPage.addObject(json: json)
            try page.save()
        }
        return added
    }

    /// The picture over as much of the page as it can take, centred.
    static func fit(_ picture: CGSize, in page: CGSize) -> CGRect {
        guard picture.width > 0, picture.height > 0 else { return CGRect(origin: .zero, size: page) }
        let scale = min(page.width / picture.width, page.height / picture.height)
        let size = CGSize(width: picture.width * scale, height: picture.height * scale)
        return CGRect(x: (page.width - size.width) / 2, y: (page.height - size.height) / 2, width: size.width, height: size.height)
    }

    /// The finished pages' size in bytes, for "4 pages, 2.4 MB". Slow.
    static func estimatedBytes(_ pages: [ScanPage]) -> Int {
        pages.reduce(0) { total, page in
            total + (ScanImaging.render(page, maxSide: 2400).flatMap(ScanImaging.jpeg)?.count ?? 0)
        }
    }
}

extension NotebookEditorModel {
    /// Scanned pages went into this notebook: show the first of them.
    @MainActor
    func scanAdded(_ saved: ScanSaved, pages count: Int) {
        // A PDF saved from here: said here; its text is recognized when it opens.
        var pdfPath: String?
        if case .pdf(let entry) = saved { pdfPath = entry.path }
        if case .attachment(let pdf, _) = saved { pdfPath = pdf.path }
        if let pdfPath, let request = ScanOpenRequests.pending[pdfPath] {
            toast = EditorToast(message: request.toast)
            ScanOpenRequests.pending[pdfPath]?.toast = ""
        }
        guard case .pages(_, let first) = saved else { return }
        try? reloadPages()
        if let first { go(toPage: first) }
        if let message = ScanResult.notebookToast(saved, pages: count, title: title) {
            toast = EditorToast(message: ScanResult.withReading(message, job: ScanPictureOCR.shared.job(for: notebookPath)))
        }
    }

    /// The scan's pictures are being read: says so when the notebook opens
    /// (a notebook made from a scan in the library).
    @MainActor
    func sayScanReading() {
        guard let job = ScanPictureOCR.shared.job(for: notebookPath), job.done < job.total,
              !ScanPictureOCR.shared.isAnnouncedElsewhere(notebookPath) else { return }
        toast = EditorToast(message: ScanResult.readingToast(pages: job.total - job.done))
    }

    /// The scan's pictures were read: says so, and finds their words if
    /// the find bar is open.
    @MainActor
    func scanRead(_ note: Notification) {
        guard let path = note.userInfo?["path"] as? String, path == notebookPath,
              let pages = note.userInfo?["pages"] as? Int else { return }
        if note.userInfo?["announced"] as? Bool != true { toast = EditorToast(message: ScanResult.readToast(pages: pages)) }
        if find.isOpen, !find.query.isEmpty { Task { await runFind() } }
    }
}
