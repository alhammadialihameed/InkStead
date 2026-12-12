// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import XCTest
@testable import Inkstead

final class LumenRecordingSamplerTests: XCTestCase {
    // One silent half and one audible half distinguish seeking from repeated reads at zero.
    private func fixture(_ url: URL) throws {
        let file = try AVAudioFile(forWriting: url, settings: [
            AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48000, AVNumberOfChannelsKey: 2,
        ])
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 48000))
        buffer.frameLength = 48000
        let data = try XCTUnwrap(buffer.floatChannelData)
        for i in 0..<48000 {
            data[0][i] = i < 24000 ? 0 : 0.8 * sin(Float(i) * 0.1)
            data[1][i] = 0
        }
        try file.write(from: buffer)
    }

    func testSeeksAndDownmixesAAC() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        try fixture(url)
        let samples = await Task.detached { LumenRecordingSampler().windows(file: url.path, count: 32) }.value
        XCTAssertEqual(samples.count, 32)
        XCTAssertTrue(samples.allSatisfy { (1...2048).contains($0.count) })
        XCTAssertTrue(samples.joined().allSatisfy { (-1...1).contains($0) })
        XCTAssertLessThan(try XCTUnwrap(samples.first?.max()), 0.05)
        let peak = try XCTUnwrap(samples.last?.max())
        XCTAssertGreaterThan(peak, 0.2)
        XCTAssertLessThan(peak, 0.6)
    }

    func testMissingAudioReturnsNoWindows() async {
        let samples = await Task.detached { LumenRecordingSampler().windows(file: UUID().uuidString, count: 32) }.value
        XCTAssertTrue(samples.isEmpty)
    }
}

#if canImport(InksteadCore)
import InksteadCore

extension LumenRecordingSamplerTests {
    func testPagesDeduplicateAndUseWholeLibrarySkipCounts() {
        let row = RecordingRow(path: "a.m4a", owner: "book.ink", id: "a", title: "A", startedMs: 1,
                               durationMs: 500, hasTranscript: false, local: false, waveform: nil)
        let page = RecordingPage(rows: [row], total: 21, skippedLocked: 2, skippedUnreadable: 3)
        var pages = LumenRecordingPages()
        pages.append(page)
        XCTAssertTrue(pages.more)
        XCTAssertEqual(pages.offset, 20)
        pages.append(page)
        XCTAssertFalse(pages.more)
        XCTAssertEqual(pages.rows.count, 1)
        XCTAssertEqual(pages.locked, 2)
        XCTAssertEqual(pages.unreadable, 3)
    }
}
#endif
