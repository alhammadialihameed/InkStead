// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import ImageIO
import Observation
import UIKit

// Text recognition of the pictures on notebook pages, the scans above all
// (flow 10, Save A1 with Notebook pages; flow 5's search). A scan saved as
// notebook pages is a locked picture on each page; the core reads such a
// picture as `Name.ink/assets/<file>` and stores `<file>.ocr.json` beside it,
// which its index finds as a Scan hit with the picture as its target. Here
// the app says which pictures still need reading, reads them, and turns a
// hit on a picture into its page with the words boxed in page points.

/// A picture on a notebook page.
struct NotebookPicture: Equatable, Hashable {
    /// The object's `src`: `assets/<file>`.
    var src: String
    var pageID: String
    /// From 0, in page order.
    var pageIndex: Int
    /// Where the picture sits on the page, in page points.
    var rect: CGRect
    /// Degrees, clockwise.
    var rotation: Double = 0
    var flipH = false
    var flipV = false
}

/// Which pictures to read and where their words are, kept apart for tests.
enum NotebookPictureRules {
    /// The kinds of pictures the recognizer reads.
    static let extensions: Set<String> = ["jpg", "jpeg", "png", "heic", "heif", "webp", "gif", "tif", "tiff", "bmp"]

    /// The suffix of a recognized picture's text.
    static let ocrSuffix = ".ocr.json"

    static func isPicture(_ fileName: String) -> Bool {
        guard !fileName.hasPrefix("."), let dot = fileName.lastIndex(of: ".") else { return false }
        return extensions.contains(fileName[fileName.index(after: dot)...].lowercased())
    }

    /// The pictures in a notebook's `assets` folder whose text is not read
    /// yet, as `assets/<file>`, in name order.
    static func unread(_ fileNames: [String]) -> [String] {
        let names = Set(fileNames)
        return fileNames.filter { isPicture($0) && !names.contains($0 + ocrSuffix) }.sorted().map { "assets/" + $0 }
    }

    /// The item path the core reads a picture by: `Name.ink/assets/<file>`.
    static func itemPath(notebook: String, src: String) -> String {
        notebook + "/" + src
    }

    /// The pictures to read, in page order, each once. Only pictures on a
    /// page count: one taken off its page stays unread, so search finds no
    /// words that are nowhere to be seen.
    static func toRead(_ unread: [String], on pictures: [NotebookPicture]) -> [String] {
        let wanted = Set(unread)
        var seen = Set<String>()
        return pictures.sorted { $0.pageIndex < $1.pageIndex }
            .map(\.src)
            .filter { wanted.contains($0) && seen.insert($0).inserted }
    }

    /// Word boxes in picture pixels as page points, or nil when the picture
    /// is turned and the boxes would sit askew.
    static func pageBoxes(_ boxes: [CGRect], pixelSize: CGSize, picture: NotebookPicture) -> [CGRect]? {
        guard pixelSize.width > 0, pixelSize.height > 0, picture.rect.width > 0, picture.rect.height > 0 else { return nil }
        guard abs(picture.rotation.truncatingRemainder(dividingBy: 360)) < 0.5 else { return nil }
        let sx = picture.rect.width / pixelSize.width, sy = picture.rect.height / pixelSize.height
        return boxes.map { box in
            let x = picture.flipH ? pixelSize.width - box.maxX : box.minX
            let y = picture.flipV ? pixelSize.height - box.maxY : box.minY
            return CGRect(x: picture.rect.minX + x * sx, y: picture.rect.minY + y * sy, width: box.width * sx, height: box.height * sy)
        }
    }

    /// A Scan hit on a picture in a notebook, placed on the picture's page,
    /// its words boxed in page points where they can be. Other hits stay.
    static func place(_ hit: InkSourceHit, pictures: [NotebookPicture], pixelSize: (String) -> CGSize?) -> InkSourceHit {
        guard isOnPicture(hit), let target = hit.target,
              let picture = pictures.filter({ $0.src == target }).min(by: { $0.pageIndex < $1.pageIndex }) else { return hit }
        var placed = hit
        placed.pageID = picture.pageID
        placed.page = picture.pageIndex
        let boxes = hit.boxes.map(\.rect)
        if let size = pixelSize(target), let onPage = pageBoxes(boxes, pixelSize: size, picture: picture) {
            placed.boxes = onPage.map { InkBox(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height) }
        } else {
            placed.boxes = []
        }
        return placed
    }

    /// A hit in a picture of a notebook that is not placed on its page yet.
    static func isOnPicture(_ hit: InkSourceHit) -> Bool {
        hit.source == .scan && hit.kind == .notebook && hit.pageID == nil && hit.page == nil
            && (hit.target?.hasPrefix("assets/") ?? false)
    }
}

/// Reads notebook pictures with the core and finds them on their pages.
enum NotebookPictureReader {
    /// The pictures of the notebook at `notebookPath` whose text is not read
    /// yet, as `assets/<file>`. Lists the folder only; nothing is opened.
    static func unread(notebookPath: String, library: LibraryBackend) -> [String] {
        guard let dir = library.fileURL(for: notebookPath + "/assets"),
              let names = try? FileManager.default.contentsOfDirectory(atPath: dir.path(percentEncoded: false)) else { return [] }
        return NotebookPictureRules.unread(names)
    }

    /// The pictures on the notebook's pages, in page order. Opens each page
    /// once per change: slow, call off the main thread.
    static func pictures(in notebook: NotebookBackend) -> [NotebookPicture] {
        guard let pages = try? notebook.pages() else { return [] }
        return pages.enumerated().flatMap { index, info in
            PageCache.shared.pictures(notebook: notebook.id, page: info) {
                guard let page = (try? notebook.openPage(id: info.id)) as? CanvasPageBackend,
                      let objects = try? page.objects() else { return [] }
                return objects.compactMap { object -> NotebookPicture? in
                    guard object.kind == .image, let src = object.string("src"), src.hasPrefix("assets/") else { return nil }
                    return NotebookPicture(
                        src: src, pageID: info.id, pageIndex: 0, rect: object.rect, rotation: Double(object.rot),
                        flipH: object.bool("flipH") ?? false, flipV: object.bool("flipV") ?? false
                    )
                }
            }.map { picture in
                var placed = picture
                placed.pageIndex = index
                return placed
            }
        }
    }

    /// Reads one picture and stores its text next to it; the words found.
    /// Slow: call off the main thread.
    @discardableResult
    static func read(src: String, notebookPath: String, library: LibraryBackend, languages: [String]) throws -> Int {
        let path = NotebookPictureRules.itemPath(notebook: notebookPath, src: src)
        guard let backend = library as? ScanTextBackend, let url = library.fileURL(for: path),
              let picture = grayImage(url: url) else { throw ScanSaver.Failure.unreadable }
        return try backend.ocrImage(path: path, size: picture.pixelSize, image: picture.image, languages: languages)
    }

    /// Places the Scan hits on notebook pictures on their pages. Slow: call
    /// off the main thread.
    static func place(_ hits: [InkSourceHit], library: LibraryBackend) -> [InkSourceHit] {
        let notebooks = Set(hits.filter(NotebookPictureRules.isOnPicture).map(\.path))
        guard !notebooks.isEmpty else { return hits }
        var found: [String: [NotebookPicture]] = [:]
        for path in notebooks {
            guard let entry = try? library.item(path), !entry.encrypted, !entry.locked, let id = entry.notebookID,
                  let notebook = try? library.openNotebook(id: id) else { continue }
            found[path] = pictures(in: notebook)
        }
        return hits.map { hit in
            guard let pictures = found[hit.path] else { return hit }
            return NotebookPictureRules.place(hit, pictures: pictures) { src in
                library.fileURL(for: NotebookPictureRules.itemPath(notebook: hit.path, src: src)).flatMap(pixelSize(url:))
            }
        }
    }

    /// A picture's size in pixels, upright, from its header.
    static func pixelSize(url: URL) -> CGSize? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = (properties[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
              let height = (properties[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue else { return nil }
        let orientation = (properties[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        // Orientations 5 to 8 turn the picture a quarter.
        return orientation >= 5 ? CGSize(width: height, height: width) : CGSize(width: width, height: height)
    }

    /// The picture as an 8-bit grey image, about 2,200 pixels on its long
    /// side, with its own upright size in pixels.
    static func grayImage(url: URL, longSide: Int = 2200) -> (image: ScanGrayImage, pixelSize: CGSize)? {
        guard let size = pixelSize(url: url), let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, min(longSide, Int(max(size.width, size.height)))),
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        let width = image.width, height = image.height
        guard width > 0, height > 0 else { return nil }
        var pixels = Data(count: width * height)
        let drawn = pixels.withUnsafeMutableBytes { raw -> Bool in
            guard let context = CGContext(data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return drawn ? (ScanGrayImage(width: width, height: height, pixels: pixels), size) : nil
    }

    /// The pictures of each page, kept per page and modification time.
    private final class PageCache: @unchecked Sendable {
        static let shared = PageCache()
        private var pages: [String: [NotebookPicture]] = [:]
        private let lock = NSLock()

        func pictures(notebook: String, page: InkPageInfo, read: () -> [NotebookPicture]) -> [NotebookPicture] {
            let key = "\(notebook)#\(page.id)#\(page.modifiedMs)"
            lock.lock()
            if let cached = pages[key] { lock.unlock(); return cached }
            lock.unlock()
            let found = read()
            lock.lock()
            if pages.count > 2000 { pages.removeAll() }
            pages[key] = found
            lock.unlock()
            return found
        }
    }
}

/// Reads the pictures of a scan saved as notebook pages right after the
/// save, when Recognize text is on (flow 10, Save A1). One notebook after
/// another, at the pace of the PDF path: it does not wait for the
/// background queue's pauses, since the person asked for it. The notebook
/// editor says so in a toast; it has no progress bar.
@MainActor
@Observable
final class ScanPictureOCR {
    static let shared = ScanPictureOCR()

    struct Job: Equatable {
        var notebookPath: String
        var srcs: [String]
        var languages: [String]
        var done = 0
        var total: Int { srcs.count }
    }

    /// Posted on the main thread when a notebook's pictures are read;
    /// `userInfo` holds `path` and `pages`.
    static let finished = Notification.Name("ScanPictureOCR.finished")

    /// The jobs not finished yet, the running one first.
    private(set) var jobs: [Job] = []
    /// Who says a notebook's pictures were read, when not its editor (the
    /// library, for a notebook it made from a scan: its toast shows over
    /// the editor, so one says it, not both).
    @ObservationIgnored private var announcers: [String: (Int) -> Void] = [:]
    @ObservationIgnored private var library: LibraryBackend?
    @ObservationIgnored private var runner: Task<Void, Never>?

    /// The job for a notebook, while it runs or waits.
    func job(for notebookPath: String) -> Job? {
        jobs.first { $0.notebookPath == notebookPath }
    }

    /// Whether the pictures of a notebook are being read here.
    func isReading(_ notebookPath: String) -> Bool { job(for: notebookPath) != nil }

    /// `action` says the notebook's pictures were read, instead of its editor.
    func announce(_ notebookPath: String, with action: @escaping (Int) -> Void) {
        guard isReading(notebookPath) else { return }
        announcers[notebookPath] = action
    }

    /// Whether someone other than the editor speaks for this notebook.
    func isAnnouncedElsewhere(_ notebookPath: String) -> Bool { announcers[notebookPath] != nil }

    /// Reads `srcs` of the notebook at `notebookPath`.
    func start(notebookPath: String, srcs: [String], languages: [String], library: LibraryBackend) {
        guard !srcs.isEmpty, library is ScanTextBackend else { return }
        if self.library !== library {
            runner?.cancel()
            runner = nil
            jobs = []
        }
        self.library = library
        if let index = jobs.firstIndex(where: { $0.notebookPath == notebookPath }) {
            jobs[index].srcs += srcs.filter { !jobs[index].srcs.contains($0) }
        } else {
            jobs.append(Job(notebookPath: notebookPath, srcs: srcs, languages: languages))
        }
        guard runner == nil else { return }
        runner = Task { [weak self] in
            await self?.run()
            self?.runner = nil
        }
    }

    /// Waits until every job is done, for tests.
    func waitUntilDone() async {
        while let runner { await runner.value }
    }

    private func run() async {
        while !Task.isCancelled, let job = jobs.first, let library {
            let box = UncheckedSendable(library)
            var index = job.done
            while index < (jobs.first?.srcs.count ?? 0), !Task.isCancelled {
                let src = jobs[0].srcs[index]
                _ = await Task.detached(priority: .utility) {
                    try? NotebookPictureReader.read(src: src, notebookPath: job.notebookPath, library: box.value, languages: job.languages)
                }.value
                await Task.detached(priority: .utility) {
                    (box.value as? SourceSearchBackend)?.refreshSearchSources(job.notebookPath)
                }.value
                guard !Task.isCancelled, jobs.first?.notebookPath == job.notebookPath else { return }
                index += 1
                jobs[0].done = index
                HandwritingQueue.shared.pictureRead(NotebookPictureRules.itemPath(notebook: job.notebookPath, src: src))
            }
            guard !Task.isCancelled, let finished = jobs.first else { return }
            jobs.removeFirst()
            HandwritingQueue.shared.libraryChanged()
            let announcer = announcers.removeValue(forKey: finished.notebookPath)
            announcer?(finished.total)
            NotificationCenter.default.post(name: Self.finished, object: nil, userInfo: [
                "path": finished.notebookPath, "pages": finished.total, "announced": announcer != nil,
            ])
        }
    }
}
