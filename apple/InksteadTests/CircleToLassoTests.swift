// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import XCTest
@testable import Inkstead
#if canImport(InksteadCore)
import InksteadCore
#endif

/// Circle to lasso on the iPad and iPhone (PEN-35, docs/spec/tools/lasso.md): a held loop around
/// ink selects it (T11), only real loops around something (T12), never while filling or with tape
/// (T13), nothing to undo (T14), and the tip and the setting (T15).
final class CircleToLassoTests: XCTestCase {
    private var model: NotebookEditorModel!
    private var saved: (on: Bool, tips: Int, mostly: Bool, kinds: InkSelectKinds)!

    override func setUpWithError() throws {
        let library = StubLibraryBackend()
        let item = try library.createNotebook(title: "Circle")
        model = try NotebookEditorModel(library: library, notebookID: item.id)
        let settings = CanvasSettings.shared
        saved = (settings.circleToSelect, settings.circleToSelectTips, settings.lassoMostly, settings.lassoKinds)
        settings.circleToSelect = true
        settings.circleToSelectTips = 0
        settings.lassoMostly = true
        settings.lassoKinds = .all
    }

    override func tearDown() {
        let settings = CanvasSettings.shared
        settings.circleToSelect = saved.on
        settings.circleToSelectTips = saved.tips
        settings.lassoMostly = saved.mostly
        settings.lassoKinds = saved.kinds
        super.tearDown()
    }

    private func samples(_ points: [CGPoint]) -> [InkSample] {
        points.enumerated().map { k, p in
            InkSample(x: Float(p.x), y: Float(p.y), pressure: 0.5, altitude: 1.2, azimuth: 0, tMs: UInt32(k * 8))
        }
    }

    /// A loop round (cx, cy), `turns` times round (1 closes it).
    private func loop(cx: CGFloat, cy: CGFloat, r: CGFloat, turns: CGFloat = 1) -> [InkSample] {
        let n = Int(64 * turns)
        return samples((0...n).map { k in
            let a = 2 * CGFloat.pi * CGFloat(k) / 64
            return CGPoint(x: cx + r * cos(a), y: cy + r * sin(a))
        })
    }

    @discardableResult
    private func word(at x: CGFloat, _ y: CGFloat) throws -> InkStroke {
        model.selectTool(.pen(.ballpoint))
        let points = samples((0...20).map { CGPoint(x: x + CGFloat($0) * 3, y: y + 6 * sin(CGFloat($0) / 2)) })
        return try XCTUnwrap(model.canvasCommitStroke(style: model.activeStyle, points: points))
    }

    private func strokeCount() throws -> Int {
        try XCTUnwrap(model.page).strokes().count
    }

    // MARK: T11 loop and hold

    func testAHeldLoopAroundInkSelectsItAndLeavesNoInk() throws {
        let inside = try word(at: 170, 200)
        try word(at: 500, 600)
        let before = try strokeCount()
        model.selectTool(.pen(.ballpoint))
        let picked = try XCTUnwrap(model.canvasCircleToLasso(style: model.activePenStyle, points: loop(cx: 200, cy: 200, r: 80)))
        XCTAssertEqual(picked.strokes, [inside.id], "the loop took more or less than what it holds")
        XCTAssertEqual(try strokeCount(), before, "the loop became ink")
    }

    // MARK: T12 only real loops, only around something

    func testAnEmptyLoopOrAnOpenOneGoesOnToHoldToShape() throws {
        try word(at: 170, 200)
        model.selectTool(.pen(.ballpoint))
        XCTAssertNil(model.canvasCircleToLasso(style: model.activePenStyle, points: loop(cx: 600, cy: 600, r: 80)), "an empty loop selected")
        XCTAssertNil(model.canvasCircleToLasso(style: model.activePenStyle, points: loop(cx: 200, cy: 200, r: 80, turns: 0.6)), "an open arc selected")
        XCTAssertNotNil(model.canvasRecognizeShape(style: model.activePenStyle, points: loop(cx: 600, cy: 600, r: 80)),
                        "the empty loop is no shape any more")
    }

    // MARK: T13 never with tape or while filling

    func testTapeAndAFillingHighlighterNeverSelect() throws {
        try word(at: 170, 200)
        let around = loop(cx: 200, cy: 200, r: 80).flatMap { [$0.x, $0.y] }
        let board = try XCTUnwrap(model.board)
        XCTAssertNil(board.circleToLasso(tool: .tape, fillMode: false, points: around, mostly: true, kinds: .all))
        XCTAssertNil(board.circleToLasso(tool: .highlighter, fillMode: true, points: around, mostly: true, kinds: .all))
        XCTAssertNotNil(board.circleToLasso(tool: .highlighter, fillMode: false, points: around, mostly: true, kinds: .all))
        XCTAssertNotNil(board.circleToLasso(tool: .pencil, fillMode: false, points: around, mostly: true, kinds: .all))
    }

    // MARK: T14 nothing to undo

    func testUndoAfterACircleToLassoPutsNothingBack() throws {
        try word(at: 170, 200)
        let undoBefore = try XCTUnwrap(model.page).canUndo()
        let count = try strokeCount()
        model.selectTool(.pen(.ballpoint))
        XCTAssertNotNil(model.canvasCircleToLasso(style: model.activePenStyle, points: loop(cx: 200, cy: 200, r: 80)))
        XCTAssertEqual(try XCTUnwrap(model.page).canUndo(), undoBefore)
        _ = try XCTUnwrap(model.page).undo()
        XCTAssertEqual(try strokeCount(), count - 1, "undo took back more than the last stroke written")
    }

    // MARK: T15 the tip and the setting

    func testTheTipShowsThreeTimesAndTheSettingTurnsItOff() throws {
        try word(at: 170, 200)
        model.selectTool(.pen(.ballpoint))
        for k in 1...4 {
            model.toast = nil
            XCTAssertNotNil(model.canvasCircleToLasso(style: model.activePenStyle, points: loop(cx: 200, cy: 200, r: 80)))
            if k <= 3, Tips.shared.isEnabled {
                XCTAssertNotNil(model.toast, "no tip the \(k). time")
            } else {
                XCTAssertNil(model.toast, "a tip the \(k). time")
            }
        }
        model.toast = nil
        CanvasSettings.shared.circleToSelectTips = 0
        model.showCircleToSelectTip(phone: true)
        if Tips.shared.isEnabled { XCTAssertEqual(model.toast?.message, CanvasL10n.tr("Hold still to select")) }
        model.showCircleToSelectTip(phone: false)
        if Tips.shared.isEnabled { XCTAssertEqual(model.toast?.message, CanvasL10n.tr("Hold still to select what's inside")) }

        CanvasSettings.shared.circleToSelect = false
        XCTAssertNil(model.canvasCircleToLasso(style: model.activePenStyle, points: loop(cx: 200, cy: 200, r: 80)))
    }

    func testCircleToSelectIsOnByDefaultAndBelongsToTheDevice() {
        let defaults = UserDefaults(suiteName: "circle-\(UUID().uuidString)")!
        let settings = CanvasSettings(defaults: defaults)
        XCTAssertTrue(settings.circleToSelect)
        XCTAssertEqual(settings.circleToSelectTips, 0)
        settings.circleToSelect = false
        settings.circleToSelectTips = 2
        let again = CanvasSettings(defaults: defaults)
        XCTAssertFalse(again.circleToSelect)
        XCTAssertEqual(again.circleToSelectTips, 2)
    }

    // MARK: With the core

    func testTheCoreSelectsALoopAroundInk() throws {
        #if canImport(InksteadCore)
        XCTAssertTrue(InksteadCore.circleToLassoAllowed(tool: .pencil, fillMode: false))
        XCTAssertFalse(InksteadCore.circleToLassoAllowed(tool: .tape, fillMode: false))
        XCTAssertFalse(InksteadCore.circleToLassoAllowed(tool: .highlighter, fillMode: true))
        XCTAssertEqual(Double(InksteadCore.circleToLassoClosePt()), Units.mm(8), accuracy: 0.5)
        #else
        throw XCTSkip("needs the core")
        #endif
    }
}
