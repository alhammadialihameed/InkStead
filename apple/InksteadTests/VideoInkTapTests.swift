// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// #401 (docs/spec/tools/videos.md T3): ink written while a video played is a tap target for the touch
/// model (#193), so a finger tap on it plays the video from there, also while the finger draws.
final class VideoInkTapTests: XCTestCase {
    private var folder: URL!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!
    private let appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("inkstead-video-ink-\(UUID().uuidString)")
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let id = try library.createNotebook(title: "Lab 4").id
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

    private func line(y: Float) -> [InkSample] {
        (0...20).map { i in InkSample(x: 300 + Float(i) * 5, y: y, pressure: 0.5, altitude: 1, azimuth: 0, tMs: UInt32(i * 8)) }
    }

    @MainActor
    func testATapOnInkWrittenWhileAVideoPlayedPlaysItFromThere() throws {
        let json = InkObject.json(type: "video", rect: CGRect(x: 40, y: 60, width: 320, height: 180),
                                  extra: ["src": "assets/clip.mp4", "duration": 30.0])
        let video = try XCTUnwrap(model.addObject(json, select: false))
        let board = try XCTUnwrap(model.board)
        let pen = InkPenStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2)
        // The video plays at 0:02 while a line is written; paused, the next line is not tied.
        try board.setVideoPlaying(video.id, atMs: 2_000)
        XCTAssertNotNil(model.commitStroke(style: pen, points: line(y: 500)))
        try board.setVideoPlaying(nil, atMs: 0)
        XCTAssertNotNil(model.commitStroke(style: pen, points: line(y: 560)))
        model.reloadCurrentPageContent()
        canvas.layoutIfNeeded()

        XCTAssertTrue(canvas.pageView.hasTapTarget(at: CGPoint(x: 340, y: 500)), "a finger on tied ink is a tap")
        XCTAssertFalse(canvas.pageView.hasTapTarget(at: CGPoint(x: 340, y: 560)), "untied ink is not")
        let hit = model.canvasHit(at: CGPoint(x: 340, y: 500), radius: 6)
        XCTAssertTrue(model.canvasTap(at: CGPoint(x: 340, y: 500), hit: hit))
        XCTAssertEqual(model.videoPlayback?.objectID, video.id)
    }
}
