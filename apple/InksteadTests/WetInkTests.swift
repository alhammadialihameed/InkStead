// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import XCTest
@testable import Inkstead

/// Wet ink on the iPad (#190): the work per touch event must not grow with
/// the length of the stroke. A long handwriting stroke goes through the
/// canvas the way the zoom window feeds it (page points, two samples per
/// event, as an Apple Pencil at 240 Hz on a 120 Hz display), against the
/// real core when it is linked. Each event includes Core Animation's commit.
/// The numbers are printed; the device numbers are on #190.
final class WetInkTests: XCTestCase {
    private var folder: URL!
    private var model: NotebookEditorModel!
    private var canvas: InkCanvasView!
    private var window: UIWindow!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("inkstead-wet-\(UUID().uuidString)", isDirectory: true)
        let library = try CoreBridge.openLibrary(path: folder.path(percentEncoded: false))
        let item = try library.createNotebook(title: "Wet ink")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
        // In the test host's scene, so the window is really drawn.
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 1032, height: 1376)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 1032, height: 1376))
        }
        window.windowLevel = .alert + 1
        canvas = InkCanvasView(frame: window.bounds)
        window.addSubview(canvas)
        window.isHidden = false
        model.attach(canvas, appearance: CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground))
        canvas.layoutIfNeeded()
    }

    override func tearDownWithError() throws {
        window.isHidden = true
        try? FileManager.default.removeItem(at: folder)
    }

    /// A page made live from the page flow shows the flow's picture first
    /// and is drawn once that frame is on screen (#180).
    func testAPageFromTheFlowIsDrawnAfterItsPicture() {
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 12, height: 17)).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 12, height: 17))
        }.cgImage!
        let page = canvas.pageView
        page.load(
            template: "blank", size: Units.a4, origin: .zero, whiteboard: false, strokes: [],
            content: CanvasPageContent(),
            appearance: CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground),
            picture: picture
        )
        XCTAssertTrue(page.pageImage === picture, "the picture is not shown first")
        let drawn = expectation(description: "the page is drawn after the frame")
        func check() {
            if let image = page.pageImage, image !== picture {
                XCTAssertGreaterThan(image.width, picture.width)
                drawn.fulfill()
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.01, execute: check)
            }
        }
        check()
        wait(for: [drawn], timeout: 2)
    }

    /// Cursive-like handwriting: loops moving right, lines wrapping down,
    /// pressure and tilt changing, 4 ms between samples.
    static func handwriting(_ n: Int) -> [InkSample] {
        (0..<n).map { i in
            let t = Double(i) * 0.09
            let line = Double(i / 700)
            let x = 40 + Double(i % 700) * 0.7 + 6 * cos(t)
            let y = 80 + line * 40 + 9 * sin(t) + 2 * sin(t * 0.37)
            return InkSample(
                x: Float(x), y: Float(y),
                pressure: Float(0.45 + 0.25 * sin(t * 0.5)),
                altitude: Float((55 + 10 * cos(t * 0.2)) * .pi / 180),
                azimuth: Float((40 + 20 * sin(t * 0.1)) * .pi / 180),
                tMs: UInt32(i * 4)
            )
        }
    }

    /// Writes `samples` as one stroke. Returns the time of each event with
    /// the stroke's length at that event, and the time of the pen lift.
    private func write(_ samples: [InkSample]) -> (events: [(count: Int, seconds: Double)], lift: Double) {
        let page = canvas.pageView
        page.externalBegin(samples[0], pencil: true)
        CATransaction.flush()
        var events: [(Int, Double)] = []
        var end = 1
        while end < samples.count {
            let next = min(end + 2, samples.count)
            let start = CACurrentMediaTime()
            page.externalMove(Array(samples[end..<next]))
            CATransaction.flush()
            events.append((next, CACurrentMediaTime() - start))
            end = next
        }
        let start = CACurrentMediaTime()
        page.externalEnd()
        CATransaction.flush()
        return (events, CACurrentMediaTime() - start)
    }

    private func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        return sorted[sorted.count / 2]
    }

    /// Median time per event near 200 and near 2,000 samples, over a few runs.
    private func measure(_ name: String) -> (early: Double, late: Double, lift: Double) {
        let samples = Self.handwriting(2000)
        _ = write(Array(samples.prefix(300)))
        var perEvent: [Int: [Double]] = [:]
        var lifts: [Double] = []
        for _ in 0..<5 {
            let run = write(samples)
            for (count, seconds) in run.events { perEvent[count, default: []].append(seconds) }
            lifts.append(run.lift)
        }
        // Each event's fastest of the runs: other work on a busy machine only ever adds time, so the minimum is the
        // event's own cost, while work that really grows with the stroke grows in every run (the old way, about 10x).
        // The median of the runs let one slow run through: 3.4x on a loaded Mac with the code unchanged.
        let fastest = perEvent.mapValues { $0.min() ?? 0 }
        let early = median(fastest.filter { (150..<250).contains($0.key) }.map(\.value))
        let late = median(fastest.filter { (1900...2000).contains($0.key) }.map(\.value))
        let lift = median(lifts)
        print(String(format: "%@ (%@): %.1f µs per event at 200 samples, %.1f µs at 2000 (%.1fx); pen lift %.1f ms",
                     name, CoreBridge.isLinked ? "core" : "stub", early * 1e6, late * 1e6, late / early, lift * 1e3))
        return (early, late, lift)
    }

    #if canImport(InksteadCore)
    func testFirstStrokeIsCountedAndSavedOnImmediateClose() throws {
        model.selectTool(.pen(.fountain))
        let bookID = model.notebookID
        let pageID = try XCTUnwrap(model.currentPage?.id)
        XCTAssertEqual(canvas.strokeCount, 0)
        _ = write(Self.handwriting(256))
        XCTAssertEqual(canvas.strokeCount, 1)
        XCTAssertEqual(model.strokeCount, canvas.strokeCount)
        let saved = try XCTUnwrap(model.page).strokes()
        XCTAssertEqual(saved.count, 1)
        XCTAssertTrue(model.flushSavesForClosing())
        window.isHidden = true
        canvas.removeFromSuperview()
        canvas = nil
        model = nil

        // Reopen from disk through a separate core instance, outside CoreBridge's weak cache.
        let data = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: data) }
        let reopened = try CoreLibraryBackend(path: folder.path(percentEncoded: false),
                                              appDataDir: data.path(percentEncoded: false), deviceID: "d-first-stroke")
        let page = try reopened.openNotebook(id: bookID).openPage(id: pageID)
        let restored = try page.strokes()
        XCTAssertEqual(restored.map(\.id), saved.map(\.id))
        XCTAssertFalse(try XCTUnwrap(restored.first).outline.isEmpty)
    }
    #endif

    func testInkWorkPerEventDoesNotGrowWithTheStroke() {
        let result = measure("wet ink")
        // The old way grew about 10x over this stroke; timing is noisy on a
        // busy machine, so 2.5x still tells the two apart.
        XCTAssertLessThan(result.late / result.early, 2.5)
    }

    /// Handwriting is many short strokes: what a pen lift costs once the
    /// page already has a lot of ink. Printed only.
    func testShortStrokeLift() {
        let word = Array(Self.handwriting(40))
        var lifts: [Double] = []
        for i in 0..<120 {
            let dy = Float(i / 12) * 60, dx = Float(i % 12) * 40
            let shifted = word.map { var s = $0; s.x += dx; s.y += dy; return s }
            lifts.append(write(shifted).lift)
        }
        let early = median(Array(lifts[5..<25])), late = median(Array(lifts[100...]))
        print(String(format: "short stroke lift (%@): %.2f ms with 10 strokes on the page, %.2f ms with 110", CoreBridge.isLinked ? "core" : "stub", early * 1e3, late * 1e3))
    }

    /// The color on screen at a page point, while the pen is still down.
    private func screenColor(atPage point: CGPoint) -> (red: CGFloat, green: CGFloat, blue: CGFloat) {
        let at = canvas.viewPoint(ofPage: point)
        var pixel = [UInt8](repeating: 0, count: 4)
        pixel.withUnsafeMutableBytes { bytes in
            guard let ctx = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            // UIKit's y runs down; move the point to the pixel's spot.
            ctx.translateBy(x: -at.x, y: at.y + 1)
            ctx.scaleBy(x: 1, y: -1)
            UIGraphicsPushContext(ctx)
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
            UIGraphicsPopContext()
        }
        return (CGFloat(pixel[0]) / 255, CGFloat(pixel[1]) / 255, CGFloat(pixel[2]) / 255)
    }

    /// Translucent wet ink (the highlighter) shows while the pen is down:
    /// its pieces and tail are drawn opaque with the alpha on the group.
    func testTranslucentWetInkShowsWhileWriting() {
        model.highlighterFills = false
        model.selectTool(.pen(.highlighter))
        let samples = (0..<300).map { i in
            InkSample(x: 60 + Float(i) * 1.2, y: 200, pressure: 0.5, altitude: 1.0, azimuth: 0.5, tMs: UInt32(i * 4))
        }
        let page = canvas.pageView
        page.externalBegin(samples[0], pencil: true)
        for chunk in stride(from: 1, to: samples.count, by: 2) {
            page.externalMove(Array(samples[chunk..<min(chunk + 2, samples.count)]))
        }
        CATransaction.flush()
        let blank = screenColor(atPage: CGPoint(x: 200, y: 400))
        // Early (a settled piece) and late (the live tail) along the stroke.
        for x in [CGFloat(90), 380] {
            let ink = screenColor(atPage: CGPoint(x: x, y: 200))
            XCTAssertLessThan(ink.blue, blank.blue - 0.1, "no highlighter at x \(x): \(ink) vs paper \(blank)")
            XCTAssertGreaterThan(ink.blue, 0.2, "highlighter at x \(x) is not translucent: \(ink)")
        }
        page.externalEnd()
    }

    func testEraserTrailWorkPerEventDoesNotGrowWithTheStroke() {
        model.selectTool(.eraser)
        model.eraserMode = .precise
        let result = measure("eraser trail")
        XCTAssertLessThan(result.late / result.early, 2.5)
    }
}
