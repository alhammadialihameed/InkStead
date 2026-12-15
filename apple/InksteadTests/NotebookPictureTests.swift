// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Scans saved as notebook pages, read for search (flow 10 and flow 5):
/// which pictures still need reading, how many the search note counts,
/// where their words sit on the page, the thumbnails that show them; and,
/// with the core, a scan read right after saving and found from search.
@MainActor
final class NotebookPictureTests: XCTestCase {
    // MARK: Which pictures

    func testOnlyPicturesWithoutTheirTextAreUnread() {
        let names = ["b.png", "a.jpg", "a.jpg.ocr.json", "c.svg", "d.JPG", ".e.jpg", "f.heic", "f.heic.ocr.json", "g.inkj", "h.webp"]
        XCTAssertEqual(NotebookPictureRules.unread(names), ["assets/b.png", "assets/d.JPG", "assets/h.webp"])
        XCTAssertEqual(NotebookPictureRules.unread([]), [])
        XCTAssertEqual(NotebookPictureRules.itemPath(notebook: "School/Lab.ink", src: "assets/b.png"), "School/Lab.ink/assets/b.png")
    }

    func testPicturesAreReadInPageOrderAndOnlyWhenOnAPage() {
        let pictures = [
            NotebookPicture(src: "assets/y.jpg", pageID: "p3", pageIndex: 2, rect: .zero),
            NotebookPicture(src: "assets/x.jpg", pageID: "p1", pageIndex: 0, rect: .zero),
            // The same picture on a later page: read once.
            NotebookPicture(src: "assets/x.jpg", pageID: "p2", pageIndex: 1, rect: .zero),
            NotebookPicture(src: "assets/read.jpg", pageID: "p2", pageIndex: 1, rect: .zero),
        ]
        // z.jpg is on no page: it stays unread.
        XCTAssertEqual(NotebookPictureRules.toRead(["assets/z.jpg", "assets/y.jpg", "assets/x.jpg"], on: pictures),
                       ["assets/x.jpg", "assets/y.jpg"])
    }

    // MARK: The count

    func testTheSearchNoteCountsUnreadPicturesOfReadableNotebooks() {
        var lab = QueueNotebook(path: "Lab.ink", notebookID: "lab", modifiedMs: 1)
        lab.unreadPictures = ["assets/a.jpg", "assets/b.jpg"]
        var diary = QueueNotebook(path: "Diary.ink", notebookID: "diary", modifiedMs: 2, isClosed: true)
        diary.unreadPictures = ["assets/c.jpg"]
        let unread = HandwritingQueueRules.unreadPictures([lab, diary], skipped: ["Lab.ink/assets/b.jpg"])
        XCTAssertEqual(unread, ["Lab.ink/assets/a.jpg"], "locked notebooks and skipped pictures are left out")
        XCTAssertEqual(HandwritingQueueRules.pending(core: 4, pictures: unread.count), 5)
        XCTAssertEqual(HandwritingQueueRules.pending(core: 0, pictures: 0), 0)
    }

    // MARK: Where the words are

    func testWordBoxesGoFromPicturePixelsToPagePoints() throws {
        let picture = NotebookPicture(src: "assets/x.jpg", pageID: "p", pageIndex: 0, rect: CGRect(x: 10, y: 20, width: 200, height: 100))
        let size = CGSize(width: 2000, height: 1000)
        let box = CGRect(x: 100, y: 100, width: 200, height: 50)
        XCTAssertEqual(NotebookPictureRules.pageBoxes([box], pixelSize: size, picture: picture), [CGRect(x: 20, y: 30, width: 20, height: 5)])
        var flipped = picture
        flipped.flipH = true
        XCTAssertEqual(NotebookPictureRules.pageBoxes([box], pixelSize: size, picture: flipped), [CGRect(x: 180, y: 30, width: 20, height: 5)])
        var turned = picture
        turned.rotation = 90
        XCTAssertNil(NotebookPictureRules.pageBoxes([box], pixelSize: size, picture: turned), "boxes on a turned picture would be askew")
    }

    func testAHitOnAPictureOpensItsPage() {
        let hit = InkSourceHit(
            path: "Lab.ink", title: "Lab", kind: .notebook, source: .scan, snippet: "the \u{2}pendulum\u{3}", line: 0, page: nil,
            pageID: nil, target: "assets/x.jpg", atMs: nil, endMs: nil, speaker: nil,
            boxes: [InkBox(x: 100, y: 100, width: 200, height: 50)], likely: false
        )
        let pictures = [NotebookPicture(src: "assets/x.jpg", pageID: "p2", pageIndex: 1, rect: CGRect(x: 0, y: 0, width: 200, height: 100))]
        let placed = NotebookPictureRules.place(hit, pictures: pictures) { _ in CGSize(width: 2000, height: 1000) }
        XCTAssertEqual(placed.pageID, "p2")
        XCTAssertEqual(placed.page, 1)
        XCTAssertEqual(placed.boxes.map(\.rect), [CGRect(x: 10, y: 10, width: 20, height: 5)])
        XCTAssertTrue(NotebookFind.isInk(placed), "the find bar counts it")
        // Without its size the page still opens, without boxes.
        XCTAssertEqual(NotebookPictureRules.place(hit, pictures: pictures) { _ in nil }.boxes, [])
        // A picture on no page, and other hits, stay as they are.
        XCTAssertNil(NotebookPictureRules.place(hit, pictures: []) { _ in nil }.pageID)
        var handwriting = hit
        handwriting.source = .handwriting
        XCTAssertEqual(NotebookPictureRules.place(handwriting, pictures: pictures) { _ in nil }, handwriting)
    }

    // MARK: After the save

    func testTheSaveSaysWhichNotebookIsRead() {
        let entry = LibraryEntry(path: "Lab.ink", name: "Lab", kind: .notebook, parent: "", modifiedMs: 0, createdMs: 0, size: 0,
                                 childCount: 0, notebookID: "lab")
        XCTAssertEqual(ScanSession.notebookPath(.notebook(entry, firstPage: 0), origin: .library(folder: "")), "Lab.ink")
        let origin = ScanOrigin.notebook(id: "nb", title: "Physics", path: "School/Physics.ink", afterIndex: 2)
        XCTAssertEqual(ScanSession.notebookPath(.pages(notebookID: "nb", firstPageID: "p"), origin: origin), "School/Physics.ink")
        XCTAssertNil(ScanSession.notebookPath(.pages(notebookID: "other", firstPageID: nil), origin: origin))
    }

    func testTheToastSaysTheTextIsBeingRecognized() {
        TestLanguage.pinEnglish(for: self)
        let job = ScanPictureOCR.Job(notebookPath: "Lab.ink", srcs: ["assets/a.jpg", "assets/b.jpg", "assets/c.jpg"], languages: ["en-US"])
        XCTAssertEqual(ScanResult.withReading("3 pages added to Lab", job: job), "3 pages added to Lab. Recognizing text on 3 pages…")
        XCTAssertEqual(ScanResult.withReading("3 pages added to Lab", job: nil), "3 pages added to Lab")
    }

    // MARK: Thumbnails

    func testThePagePreviewDrawsItsPicture() throws {
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 200"><image href="assets/x.jpg" x="0" y="0" width="100" height="200" \
        preserveAspectRatio="xMidYMid meet"/><path d="M0 0 L10 10" stroke="#000000" stroke-width="2" fill="none"/></svg>
        """
        let image = try XCTUnwrap(SVGImage(svg))
        XCTAssertEqual(image.pictureRefs, ["assets/x.jpg"])
        // A black picture: the thumbnail is dark where the scan is.
        let black = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 4, height: 8)).image { context in
            UIColor.black.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 8))
        }.cgImage)
        var asked: [String] = []
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: 50, height: 100)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 50, height: 100))
            image.draw(in: context.cgContext, rect: CGRect(x: 0, y: 0, width: 50, height: 100)) { href in
                asked.append(href)
                return black
            }
        }
        XCTAssertEqual(asked, ["assets/x.jpg"])
        XCTAssertLessThan(try brightness(drawn, at: CGPoint(x: 25, y: 60)), 0.2)
        // Without pictures the page stays as it was.
        let plain = UIGraphicsImageRenderer(size: CGSize(width: 50, height: 100)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 50, height: 100))
            image.draw(in: context.cgContext, rect: CGRect(x: 0, y: 0, width: 50, height: 100))
        }
        XCTAssertGreaterThan(try brightness(plain, at: CGPoint(x: 25, y: 60)), 0.9)
    }

    private func brightness(_ image: UIImage, at point: CGPoint) throws -> CGFloat {
        let cg = try XCTUnwrap(image.cgImage)
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                              space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let scale = CGFloat(cg.width) / image.size.width
        context.draw(cg, in: CGRect(x: -point.x * scale, y: -(image.size.height - point.y) * scale, width: CGFloat(cg.width), height: CGFloat(cg.height)))
        return (CGFloat(pixel[0]) + CGFloat(pixel[1]) + CGFloat(pixel[2])) / (3 * 255)
    }

    // MARK: With the core

    private func openLibrary() throws -> (LibraryBackend, URL, URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-scanread-\(UUID().uuidString)", isDirectory: true)
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-scanread-index-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        _ = try library.attachIndex(cacheDir: cache.path(percentEncoded: false))
        return (library, folder, cache)
    }

    /// Recognize text on: the scan saved as a new notebook is read right
    /// after the save, its word found by search on the page that carries
    /// it, and nothing is left for the background queue.
    func testScannedNotebookPagesAreReadAtSaveAndFound() async throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        let (library, folder, cache) = try openLibrary()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: cache)
        }
        let session = ScanSession(origin: .library(folder: ""), library: library)
        await session.add(Array(ScanSamples.photos().prefix(2)), findEdges: false)
        session.destination = .notebook
        session.name = "Lab scans"
        session.recognitionLanguages = ["en-US"]
        XCTAssertTrue(session.recognize, "on by default")
        guard case .notebook(let entry, _) = await session.save() else { return XCTFail("no notebook") }
        XCTAssertTrue(entry.cover?.hasPrefix("image:") ?? false, "its tile shows the first scanned page: \(entry.cover ?? "none")")
        XCTAssertNotNil(library.notebookCover(entry.path, widthPx: 360), "the cover draws")
        XCTAssertEqual(ScanPictureOCR.shared.job(for: entry.path)?.total, 2, "both pictures are being read")
        await ScanPictureOCR.shared.waitUntilDone()
        XCTAssertNil(ScanPictureOCR.shared.job(for: entry.path))
        XCTAssertEqual(NotebookPictureReader.unread(notebookPath: entry.path, library: library), [], "nothing left to read")

        let search = try XCTUnwrap(library as? SourceSearchBackend)
        let hits = NotebookPictureReader.place(try search.searchAll("pendulum", limit: 20).hits, library: library)
        let hit = try XCTUnwrap(hits.first { $0.source == .scan && $0.path == entry.path }, "\(hits)")
        let notebook = try library.openNotebook(id: XCTUnwrap(entry.notebookID))
        let pages = try notebook.pages()
        XCTAssertTrue(pages.map(\.id).contains(try XCTUnwrap(hit.pageID)), "the hit opens a page of the notebook")
        XCTAssertEqual(hit.page, pages.firstIndex { $0.id == hit.pageID })
        // The word is boxed inside the page.
        let box = try XCTUnwrap(hit.boxes.first?.rect)
        XCTAssertTrue(CGRect(origin: .zero, size: pages[0].size).insetBy(dx: -1, dy: -1).contains(box), "\(box)")
        // The find bar's search in the notebook finds it too.
        let inside = NotebookPictureReader.place(try search.searchIn(entry.path, query: "pendulum", limit: 20).hits, library: library)
        XCTAssertTrue(inside.contains { $0.source == .scan && $0.pageID != nil && NotebookFind.isInk($0) }, "\(inside)")
    }

    /// Recognize text off: the pictures wait, are counted, and are read
    /// later the way the background queue reads them.
    func testPicturesSavedWithoutRecognitionWaitAndAreReadLater() async throws {
        try XCTSkipUnless(CoreBridge.isLinked, "needs the core")
        let (library, folder, cache) = try openLibrary()
        defer {
            try? FileManager.default.removeItem(at: folder)
            try? FileManager.default.removeItem(at: cache)
        }
        let session = ScanSession(origin: .library(folder: ""), library: library)
        await session.add(Array(ScanSamples.photos().prefix(2)), findEdges: false)
        session.destination = .notebook
        session.name = "Unread scans"
        session.recognize = false
        guard case .notebook(let entry, _) = await session.save() else { return XCTFail("no notebook") }
        XCTAssertNil(ScanPictureOCR.shared.job(for: entry.path), "nothing is read at save")
        let unread = NotebookPictureReader.unread(notebookPath: entry.path, library: library)
        XCTAssertEqual(unread.count, 2)

        // The queue sees them, counts them and reads them in page order.
        let found = HandwritingQueue.notebooks(in: library, encrypted: [])
        var book = try XCTUnwrap(found.first { $0.path == entry.path })
        book.unreadPictures = NotebookPictureReader.unread(notebookPath: book.path, library: library)
        XCTAssertEqual(HandwritingQueueRules.unreadPictures([book], skipped: []).count, 2)
        let notebook = try library.openNotebook(id: book.notebookID)
        let order = NotebookPictureRules.toRead(unread, on: NotebookPictureReader.pictures(in: notebook))
        XCTAssertEqual(Set(order), Set(unread))
        XCTAssertGreaterThan(try NotebookPictureReader.read(src: order[0], notebookPath: entry.path, library: library, languages: ["en-US"]), 0)
        XCTAssertEqual(NotebookPictureReader.unread(notebookPath: entry.path, library: library).count, 1, "one left")
    }
}
