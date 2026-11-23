// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Videos on the iPad and iPhone (docs/spec/tools/videos.md): a frame takes the video's shape and
/// shows its length (T1), a tap plays it in place and a tap pauses it (T2), and VoiceOver reads its
/// length (T5).
final class VideoTests: XCTestCase {
    private var folder: URL!
    private var library: LibraryBackend!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-video-\(UUID().uuidString)", isDirectory: true)
        library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let id = try library.createNotebook(title: "Physics lab").id
        model = try NotebookEditorModel(library: library, notebookID: id)
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        canvas = InkCanvasView(frame: window.bounds)
        window.addSubview(canvas)
        model.attach(canvas, appearance: appearance)
        canvas.layoutIfNeeded()
        window.isHidden = false
    }

    override func tearDownWithError() throws {
        model.stopVideo()
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    private func addFrame(duration: Double = 734.2) throws -> InkObject {
        let size = PageVideo.frameSize(for: CGSize(width: 1920, height: 1080))
        let json = InkObject.json(type: "video", rect: CGRect(origin: CGPoint(x: 72, y: 140), size: size),
                                  extra: ["src": "assets/clip.mp4", "duration": duration, "title": "Lecture 4"])
        return try XCTUnwrap(model.addObject(json, select: false))
    }

    @MainActor
    func testAFrameTakesTheVideosShapeAndLength() throws {
        XCTAssertEqual(PageVideo.frameSize(for: CGSize(width: 1920, height: 1080)), CGSize(width: 320, height: 180))
        XCTAssertEqual(PageVideo.frameSize(for: .zero), CGSize(width: 320, height: 180))
        XCTAssertEqual(PageVideo.frameSize(for: CGSize(width: 1080, height: 1920)).height, 320 * 1920 / 1080, accuracy: 0.01)
        XCTAssertEqual(PageVideo.label(7.2), "0:07")
        XCTAssertEqual(PageVideo.label(734.2), "12:14")
        XCTAssertEqual(PageVideo.label(3723), "1:02:03")
        let frame = try addFrame()
        XCTAssertTrue(frame.isVideo)
        XCTAssertEqual(PageVideo(frame)?.duration, 734.2)
        XCTAssertNil(model.videoPlayback, "videos never play by themselves")
    }

    /// Insert › Video crashed: after reading the file the frame went on the page from a background
    /// thread ("Modifications to the layout engine must not be performed from a background thread").
    func testInsertingAVideoPutsItsFrameOnThePageFromTheMainThread() async throws {
        // Not a real video: the frame takes the default 16:9 shape and no poster.
        let url = folder.appendingPathComponent("clip.mp4")
        try Data(repeating: 7, count: 1024).write(to: url)
        let model = self.model!
        await Task.detached { await model.insertVideo(at: url) }.value
        let frames = try await MainActor.run { try model.board?.objects().filter(\.isVideo) ?? [] }
        XCTAssertEqual(frames.count, 1, "no video frame in the notebook")
        let frame = try XCTUnwrap(frames.first)
        let shown = await MainActor.run { model.canvas?.pageView.object(frame.id) }
        XCTAssertNotNil(shown, "the frame is not on the page")
    }

    @MainActor
    func testATapPlaysAndATapPauses() throws {
        let frame = try addFrame()
        let hit = InkSelection(strokes: [], objects: [frame.id])
        XCTAssertTrue(model.canvasTap(at: CGPoint(x: 100, y: 160), hit: hit))
        let playback = try XCTUnwrap(model.videoPlayback)
        XCTAssertEqual(playback.objectID, frame.id)
        XCTAssertNotNil(playback.layer.superlayer, "it plays in place, in the page view")
        XCTAssertTrue(model.canvasTap(at: CGPoint(x: 100, y: 160), hit: hit))
        XCTAssertFalse(playback.isPlaying, "a second tap pauses it")
        model.stopVideo()
        XCTAssertNil(playback.layer.superlayer)
    }

    func testVoiceOverReadsTheLength() throws {
        let frame = try addFrame()
        XCTAssertEqual(PageVideo(frame)?.accessibilityLabel, CanvasL10n.format("Video, %@, %@", "12:14", "Lecture 4"))
    }
}
