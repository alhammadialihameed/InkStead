// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

/// Quick capture "Photo" (ORG-14): a new notebook in the inbox with the photo
/// on its first page, prepared like any image placed on the canvas (PAG-17).
enum PhotoCapture {
    enum Failure: LocalizedError {
        case unreadable, noCanvas
        /// The photo was saved, but reading the page back didn't find it.
        case notOnPage
        /// The notebook was made, but the photo isn't in it. The notebook stays.
        case photoNotAdded(LibraryEntry, underlying: Error)

        var errorDescription: String? {
            switch self {
            case .unreadable: KL.tr("This photo can't be read")
            case .noCanvas: KL.tr("Photos need the full app; this build has no canvas.")
            case .notOnPage: KL.tr("The photo couldn't be added to the page.")
            case .photoNotAdded(_, let underlying): underlying.userMessage
            }
        }
    }

    /// The margin around the photo on the page, in points.
    static let margin: CGFloat = 48

    /// A new quick-capture notebook with the photo. The photo is read and prepared first, so an unreadable one makes no
    /// notebook. If a later step fails, the notebook is kept and `photoNotAdded` names it.
    static func notebook(with data: Data, ext: String, library: LibraryBackend) throws -> LibraryEntry {
        let prepared = try prepare(data, ext: ext)
        guard let knowledge = library.knowledge else { throw Failure.noCanvas }
        let entry = try knowledge.quickCapture(kind: "notebook", via: "app")
        do {
            guard let notebookID = entry.notebookID else { throw Failure.noCanvas }
            try add(prepared, toNotebook: notebookID, pageID: nil, library: library)
        } catch {
            throw Failure.photoNotAdded(entry, underlying: error)
        }
        return entry
    }

    /// Adds the photo to a notebook that already exists: on `pageID` when it's still there, else on the first page.
    static func add(_ data: Data, ext: String, toNotebook notebookID: String, pageID: String?, library: LibraryBackend) throws {
        try add(try prepare(data, ext: ext), toNotebook: notebookID, pageID: pageID, library: library)
    }

    private static func prepare(_ data: Data, ext: String) throws -> ImageImport.Prepared {
        let settings = CanvasSettings.shared
        guard let prepared = ImageImport.prepare(data, ext: ext, original: settings.imageOriginal, stripLocation: settings.stripLocation) else {
            throw Failure.unreadable
        }
        return prepared
    }

    /// Places the photo, saves the page, and reads it back: it only counts as added when the saved page has it.
    private static func add(_ prepared: ImageImport.Prepared, toNotebook notebookID: String, pageID: String?, library: LibraryBackend) throws {
        let settings = CanvasSettings.shared
        let notebook = try library.openNotebook(id: notebookID)
        let pages = try notebook.pages()
        guard let canvasNotebook = notebook as? CanvasNotebookBackend,
              let target = pages.first(where: { $0.id == pageID }) ?? pages.first else {
            throw Failure.noCanvas
        }
        let page = try notebook.openPage(id: target.id)
        guard let canvasPage = page as? CanvasPageBackend else { throw Failure.noCanvas }
        let src = try canvasNotebook.addAsset(prepared.data, ext: prepared.ext)
        // Fit inside the page with a margin, never larger than the photo itself.
        let room = CGSize(width: target.width - 2 * margin, height: target.height - 2 * margin)
        let scale = min(1, room.width / max(prepared.size.width, 1), room.height / max(prepared.size.height, 1))
        let size = CGSize(width: prepared.size.width * scale, height: prepared.size.height * scale)
        let origin = CGPoint(x: (target.width - size.width) / 2, y: margin)
        let json = InkObject.json(type: "image", rect: CGRect(origin: origin, size: size), extra: [
            "src": src, "alt": "", "opacity": 1, "flipH": false, "flipV": false,
            "locked": settings.lockImagesOnPlace,
        ])
        let object = try canvasPage.addObject(json: json)
        try page.save()
        let saved = try notebook.openPage(id: target.id)
        guard let savedCanvas = saved as? CanvasPageBackend, try savedCanvas.objects().contains(where: { $0.id == object.id }) else {
            throw Failure.notOnPage
        }
    }
}
