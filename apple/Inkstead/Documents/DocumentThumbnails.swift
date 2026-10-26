// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import QuickLookThumbnailing
import UIKit

/// Library tiles for PDFs (first page), ePubs (cover) and Office files.
enum DocumentThumbnails {
    static let tileSize = CGSize(width: 240, height: 320)

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 300
        return cache
    }()

    static func handles(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ext == "pdf" || ext == "epub" || DocumentFileTypes.officeExtensions.contains(ext)
    }

    /// The tile image, cached until the file changes.
    /// `cover` reads an ePub's cover through the core; the system has no ePub thumbnails on iOS.
    static func thumbnail(for url: URL, modified: Date, cover: (() -> Data?)? = nil) async -> UIImage? {
        let key = "\(url.path(percentEncoded: false))|\(modified.timeIntervalSince1970)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let image: UIImage?
        if url.pathExtension.lowercased() == "pdf" {
            image = await Task.detached(priority: .utility) { firstPage(of: url) }.value
        } else if url.pathExtension.lowercased() == "epub", let cover,
                  let picture = await Task.detached(priority: .utility, operation: {
                      cover().flatMap(UIImage.init(data:)).map { $0.preparingThumbnail(of: tileSize) ?? $0 }
                  }).value {
            image = picture
        } else {
            image = await quickLook(url)
        }
        if let image { cache.setObject(image, forKey: key) }
        return image
    }

    /// PDFKit draws the first page on white; locked PDFs have no tile.
    private static func firstPage(of url: URL) -> UIImage? {
        guard let document = PDFDocument(url: url), !document.isLocked, let page = document.page(at: 0) else { return nil }
        return page.thumbnail(of: tileSize, for: .cropBox)
    }

    /// The system's thumbnail: the cover for ePubs, the first page for Office files.
    private static func quickLook(_ url: URL) async -> UIImage? {
        let scale = await MainActor.run { UITraitCollection.current.displayScale }
        let request = QLThumbnailGenerator.Request(
            fileAt: url, size: tileSize, scale: max(scale, 1), representationTypes: .thumbnail
        )
        let representation = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request)
        return representation?.uiImage
    }
}
