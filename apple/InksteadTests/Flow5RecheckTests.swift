// SPDX-License-Identifier: GPL-3.0-or-later

import XCTest
@testable import Inkstead

/// Flow 5 recheck: search inside a notebook (counts per page, the order of
/// the matches, "2 of 7", the recording with the spoken matches), Skip
/// silence, the "Said at" line, numbered marked moments, the ink strip of a
/// handwriting hit and where the stroke menu goes.
@MainActor
final class Flow5RecheckTests: XCTestCase {
    private func hit(
        _ source: InkHitSource, page: String? = nil, index: Int? = nil, box: CGRect? = nil,
        rec: String? = nil, at: Int64? = nil
    ) -> InkSourceHit {
        InkSourceHit(
            path: "Physics.ink", title: "Physics", kind: .notebook, source: source, snippet: "\u{2}damping\u{3}", line: 0,
            page: index, pageID: page, target: rec, atMs: at, endMs: at.map { $0 + 400 }, speaker: nil,
            boxes: box.map { [InkBox(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height)] } ?? [], likely: false
        )
    }

    // MARK: Search inside a notebook

    func testInkMatchesAreCountedPerPageAndLeaveSpokenOnesOut() {
        let pages = ["p1", "p2", "p3"]
        let hits = [
            hit(.handwriting, page: "p3", box: CGRect(x: 10, y: 300, width: 40, height: 20)),
            hit(.transcript, rec: "r1", at: 12_000),
            hit(.handwriting, page: "p2", box: CGRect(x: 10, y: 100, width: 40, height: 20)),
            hit(.handwriting, page: "p3", box: CGRect(x: 10, y: 100, width: 40, height: 20)),
            hit(.scan, index: 1),
            hit(.title),
        ]
        let ink = NotebookFind.inkHits(hits, pageIDs: pages)
        XCTAssertEqual(ink.count, 4)
        XCTAssertEqual(NotebookFind.counts(ink, pageIDs: pages), ["p2": 2, "p3": 2])
        // Page order, then down the page.
        XCTAssertEqual(ink.map { NotebookFind.pageIndex($0, pageIDs: pages) }, [1, 1, 2, 2])
        XCTAssertEqual(ink[2].boxes.first?.y, 100)
        XCTAssertEqual(ink[3].boxes.first?.y, 300)
    }

    func testMatchesOnOneLineGoLeftToRight() {
        let pages = ["p1"]
        let right = hit(.handwriting, page: "p1", box: CGRect(x: 300, y: 100, width: 40, height: 20))
        let left = hit(.handwriting, page: "p1", box: CGRect(x: 20, y: 104, width: 40, height: 20))
        XCTAssertEqual(NotebookFind.inkHits([right, left], pageIDs: pages).map { $0.boxes.first?.x }, [20, 300])
    }

    func testPositionReadsTwoOfSevenAndWrapsAround() {
        XCTAssertEqual(NotebookFind.position(1, of: 7), SearchL10n.format("%lld of %lld", 2, 7))
        XCTAssertEqual(NotebookFind.position(-1, of: 7), SearchL10n.format("%lld of %lld", 7, 7))
        XCTAssertEqual(NotebookFind.position(7, of: 7), SearchL10n.format("%lld of %lld", 1, 7))
        XCTAssertEqual(NotebookFind.position(0, of: 0), SearchL10n.tr("No matches"))
    }

    func testSpokenMatchesUseThePlayersRecordingOrTheOneWithMost() {
        let a = InkRecording(id: "a", title: "A", file: "a.m4a", started: "", durationMs: 60_000)
        let b = InkRecording(id: "b", title: "B", file: "b.m4a", started: "", durationMs: 60_000)
        let hits = [hit(.transcript, rec: "b", at: 30_000), hit(.transcript, rec: "b", at: 6_000), hit(.transcript, rec: "a", at: 1_000)]
        XCTAssertEqual(NotebookFind.recording(for: hits, loaded: nil, recordings: [a, b])?.id, "b")
        XCTAssertEqual(NotebookFind.recording(for: hits, loaded: "a", recordings: [a, b])?.id, "a")
        XCTAssertNil(NotebookFind.recording(for: [hit(.handwriting, page: "p1")], loaded: "a", recordings: [a, b]))
        XCTAssertEqual(NotebookFind.spoken(hits, rec: "b").map(\.atMs), [6_000, 30_000])
        XCTAssertEqual(NotebookFind.fraction(30_000, durationMs: 60_000), 0.5)
        XCTAssertEqual(NotebookFind.fraction(90_000, durationMs: 60_000), 1)
        XCTAssertEqual(NotebookFind.fraction(nil, durationMs: 0), 0)
    }

    // MARK: Skip silence

    func testSilentStretchesKeepAMarginAndSkipShortPauses() {
        // 100 ms windows: speech, 2 s quiet, speech, 0.5 s quiet, speech.
        let loud: [Float] = Array(repeating: 0.3, count: 10)
        let levels = loud + Array(repeating: 0.001, count: 20) + loud + Array(repeating: 0.001, count: 5) + loud
        let spans = SilenceSpans.find(levels: levels)
        XCTAssertEqual(spans, [1_250..<2_750])
        XCTAssertEqual(SilenceSpans.skipTarget(1_500, in: spans), 2_750)
        XCTAssertNil(SilenceSpans.skipTarget(2_700, in: spans), "a stretch about to end is left alone")
        XCTAssertNil(SilenceSpans.skipTarget(500, in: spans))
    }

    func testSilenceAtTheEndsIsSkippedWholeAndAllSilenceIsNot() {
        let loud: [Float] = Array(repeating: 0.3, count: 10)
        let quiet: [Float] = Array(repeating: 0.0005, count: 15)
        XCTAssertEqual(SilenceSpans.find(levels: quiet + loud + quiet), [0..<1_250, 2_750..<4_000])
        XCTAssertEqual(SilenceSpans.find(levels: quiet + quiet), [], "nothing to tell speech from")
        XCTAssertEqual(SilenceSpans.find(levels: []), [])
    }

    // MARK: "Said at"

    func testSaidAtListsThePassagesSpokenWhileWriting() {
        let passages = [
            TranscriptPanel.Passage(cues: 0..<1, speaker: nil, speakerName: nil, startMs: 12_000, endMs: 20_000),
            TranscriptPanel.Passage(cues: 1..<2, speaker: nil, speakerName: nil, startMs: 37_000, endMs: 45_000),
            TranscriptPanel.Passage(cues: 2..<3, speaker: nil, speakerName: nil, startMs: 90_000, endMs: 95_000),
        ]
        let said = SaidAt.passages(passages, range: (fromMs: 18_000, toMs: 40_000)).map(\.startMs)
        XCTAssertEqual(said, [12_000, 37_000])
        XCTAssertEqual(
            SaidAt.line(passageStarts: said, writtenAtMs: 18_000),
            AudioL10n.format("Said at %@", AudioTime.clock(12_000) + AudioL10n.tr(", ") + AudioTime.clock(37_000))
        )
        XCTAssertEqual(SaidAt.passages(passages, range: nil), [])
        XCTAssertEqual(SaidAt.line(passageStarts: [], writtenAtMs: 37_000), AudioL10n.format("Written at %@", AudioTime.clock(37_000)))
        XCTAssertEqual(SaidAt.playFrom(passageStarts: said, writtenAtMs: 18_000, leadInMs: 2_000), 12_000)
        XCTAssertEqual(SaidAt.playFrom(passageStarts: [], writtenAtMs: 37_000, leadInMs: 2_000), 35_000)
        XCTAssertEqual(SaidAt.playFrom(passageStarts: [], writtenAtMs: 1_000, leadInMs: 2_000), 0)
    }

    // MARK: Marked moments

    func testMarkedMomentsAreNumberedInOrder() {
        XCTAssertEqual(MarkLabel.text(index: 0, label: ""), AudioL10n.format("Marked moment %lld", 1))
        XCTAssertEqual(MarkLabel.text(index: 2, label: "  "), AudioL10n.format("Marked moment %lld", 3))
        XCTAssertEqual(MarkLabel.text(index: 1, label: "Exam tip"), "Exam tip")
    }

    func testTranscriptPutsNumberedMarksInThePassageTheyFallIn() {
        let passages = [
            TranscriptPanel.Passage(cues: 0..<1, speaker: nil, speakerName: nil, startMs: 5_000, endMs: 9_000),
            TranscriptPanel.Passage(cues: 1..<2, speaker: nil, speakerName: nil, startMs: 20_000, endMs: 25_000),
        ]
        let marks = [
            InkRecordingEvent(atMs: 22_000, kind: "marker", detail: ""),
            InkRecordingEvent(atMs: 1_000, kind: "marker", detail: "Start"),
            InkRecordingEvent(atMs: 12_000, kind: "marker", detail: ""),
        ]
        let placed = TranscriptPanel.marks(marks, in: passages)
        XCTAssertEqual(placed[0]?.map(\.number), [1, 2], "before the first passage counts as the first")
        XCTAssertEqual(placed[1]?.map(\.number), [3])
        XCTAssertEqual(placed[0]?.first?.event.detail, "Start")
        XCTAssertEqual(TranscriptPanel.marks(marks, in: []), [:])
    }

    // MARK: Handwriting as ink

    func testInkStripFramesTheWordWithTheLineAroundIt() {
        let page = CGSize(width: 595, height: 842)
        let crop = InkCropGeometry.crop(for: CGRect(x: 300, y: 400, width: 80, height: 24), page: page)
        XCTAssertEqual(crop.minX, 0)
        XCTAssertEqual(crop.maxX, 595)
        XCTAssertEqual(crop.height, 52.8, accuracy: 0.01)
        XCTAssertEqual(crop.midY, 412, accuracy: 0.01)
        // Near the top edge the strip stays on the page.
        XCTAssertEqual(InkCropGeometry.crop(for: CGRect(x: 10, y: 2, width: 40, height: 20), page: page).minY, 0)
        XCTAssertEqual(InkCropGeometry.union([
            InkBox(x: 10, y: 10, width: 10, height: 10), InkBox(x: 30, y: 12, width: 10, height: 10),
        ]), CGRect(x: 10, y: 10, width: 30, height: 12))
        XCTAssertNil(InkCropGeometry.union([]))
    }

    func testInkStripSlidesSoTheWordShows() {
        XCTAssertEqual(InkCropGeometry.offset(wordX: 50, stripWidth: 300, frameWidth: 400), 0)
        XCTAssertEqual(InkCropGeometry.offset(wordX: 500, stripWidth: 900, frameWidth: 300), -400)
        XCTAssertEqual(InkCropGeometry.offset(wordX: 880, stripWidth: 900, frameWidth: 300), -600)
    }

    // MARK: Stroke menu

    func testStrokeMenuGoesAboveTheInkWhenTheTrayWouldCoverIt() {
        let height = StrokeAudioMenu.height(transcript: true, select: true, card: true)
        XCTAssertEqual(height, 12 + 30 + 5 * StrokeAudioMenu.rowHeight)
        XCTAssertEqual(StrokeAudioMenu.centerY(at: 100, height: height, in: 800), 100 + 22 + height / 2)
        XCTAssertEqual(StrokeAudioMenu.centerY(at: 600, height: height, in: 800), 600 - 22 - height / 2)
        XCTAssertLessThan(StrokeAudioMenu.height(transcript: false, select: false, card: false), height)
    }
}

/// "Select strokes" picks the line of ink written around the stroke.
@MainActor
final class Flow5StrokeLineTests: XCTestCase {
    func testSelectStrokesTakesTheLineWrittenAroundTheStroke() {
        let items = [
            InkStampedItem(id: "d", rec: "r", atMs: 10_000),
            InkStampedItem(id: "a", rec: "r", atMs: 11_000),
            InkStampedItem(id: "dot", rec: "r", atMs: 12_000),
            InkStampedItem(id: "below", rec: "r", atMs: 13_000),
            InkStampedItem(id: "later", rec: "r", atMs: 200_000),
        ]
        let boxes: [String: CGRect] = [
            "d": CGRect(x: 100, y: 90, width: 20, height: 34),
            "a": CGRect(x: 125, y: 100, width: 20, height: 24),
            "dot": CGRect(x: 150, y: 92, width: 3, height: 3),
            "below": CGRect(x: 100, y: 200, width: 80, height: 24),
            "later": CGRect(x: 200, y: 100, width: 20, height: 24),
        ]
        XCTAssertEqual(StrokeLine.ids(around: "dot", items: items, boxes: boxes), ["d", "a", "dot"])
        XCTAssertEqual(StrokeLine.ids(around: "gone", items: items, boxes: boxes), ["gone"])
    }
}
