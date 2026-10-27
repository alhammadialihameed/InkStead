// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

/// Quick capture "Photo" (ORG-14): a new notebook in the inbox with the photo
/// on its first page, prepared like any image placed on the canvas (PAG-17).
enum PhotoCapture {
    enum Failure: LocalizedError {
        case unreadable, noCanvas

        var errorDescription: String? {
            switch self {
            case .unreadable: KL.tr("This photo can't be read")
            case .noCanvas: KL.tr("Photos need the full app; this build has no canvas.")
            }
        }
    }

    /// The margin around the photo on the page, in points.
    static let margin: CGFloat = 48

    static func notebook(with data: Data, ext: String, library: LibraryBackend) throws -> LibraryEntry {
        let settings = CanvasSettings.shared
        guard let prepared = ImageImport.prepare(data, ext: ext, original: settings.imageOriginal, stripLocation: settings.stripLocation) else {
            throw Failure.unreadable
        }
        guard let knowledge = library.knowledge else { throw Failure.noCanvas }
        let entry = try knowledge.quickCapture(kind: "notebook", via: "app")
        guard let notebookID = entry.notebookID else { throw Failure.noCanvas }
        let notebook = try library.openNotebook(id: notebookID)
        guard let canvasNotebook = notebook as? CanvasNotebookBackend, let first = try notebook.pages().first else {
            throw Failure.noCanvas
        }
        let page = try notebook.openPage(id: first.id)
        guard let canvasPage = page as? CanvasPageBackend else { throw Failure.noCanvas }
        let src = try canvasNotebook.addAsset(prepared.data, ext: prepared.ext)
        // Fit inside the page with a margin, never larger than the photo itself.
        let room = CGSize(width: first.width - 2 * margin, height: first.height - 2 * margin)
        let scale = min(1, room.width / max(prepared.size.width, 1), room.height / max(prepared.size.height, 1))
        let size = CGSize(width: prepared.size.width * scale, height: prepared.size.height * scale)
        let origin = CGPoint(x: (first.width - size.width) / 2, y: margin)
        let json = InkObject.json(type: "image", rect: CGRect(origin: origin, size: size), extra: [
            "src": src, "alt": "", "opacity": 1, "flipH": false, "flipV": false,
            "locked": settings.lockImagesOnPlace,
        ])
        _ = try canvasPage.addObject(json: json)
        try page.save()
        return entry
    }
}
