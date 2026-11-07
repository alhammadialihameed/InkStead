// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Observation

/// "Skip silence" in the player's options (flow 5, the prototype's player):
/// the stretches of a recording that are quiet long enough to jump over,
/// found from the recording's level, as the waveform reads it, in short
/// windows.
enum SilenceSpans {
    /// The level is read in windows this long.
    static let windowMs: UInt64 = 100
    /// Shorter pauses are part of speaking and stay.
    static let minimumMs: UInt64 = 1_200
    /// Kept at both ends of a skipped stretch, so words are not cut.
    static let marginMs: UInt64 = 250
    /// Quieter than this (RMS, 0 to 1) is silence whatever the recording.
    static let floor: Float = 0.003
    /// A window quieter than this share of the recording's loud level is silent.
    static let relative: Float = 0.06

    /// The silent stretches, in milliseconds, in order. A recording that is
    /// silent all through, or has no loud part at all, gets none: then there
    /// is nothing to tell speech from.
    static func find(
        levels: [Float], windowMs: UInt64 = windowMs, minimumMs: UInt64 = minimumMs, marginMs: UInt64 = marginMs
    ) -> [Range<UInt64>] {
        guard !levels.isEmpty else { return [] }
        let sorted = levels.sorted()
        let loud = sorted[min(sorted.count - 1, Int(Double(sorted.count) * 0.9))]
        guard loud > floor * 2 else { return [] }
        let threshold = max(floor, loud * relative)
        var spans: [Range<UInt64>] = []
        var start: Int?
        func close(_ end: Int) {
            guard let s = start else { return }
            start = nil
            guard UInt64(end - s) * windowMs >= minimumMs else { return }
            // No margin where the recording starts or ends: nothing is said there to keep.
            let from = UInt64(s) * windowMs + (s == 0 ? 0 : marginMs)
            let to = UInt64(end) * windowMs - (end == levels.count ? 0 : marginMs)
            if to > from { spans.append(from..<to) }
        }
        for (i, level) in levels.enumerated() {
            if level < threshold {
                if start == nil { start = i }
            } else {
                close(i)
            }
        }
        close(levels.count)
        return spans
    }

    /// Where playback at `ms` goes on: the end of the silent stretch it is
    /// in, or nil to keep playing. A stretch about to end is left alone.
    static func skipTarget(_ ms: UInt64, in spans: [Range<UInt64>], slackMs: UInt64 = 200) -> UInt64? {
        guard let span = spans.first(where: { $0.contains(ms) }), span.upperBound > ms + slackMs else { return nil }
        return span.upperBound
    }

    /// RMS levels of the whole file, one per window, read in blocks so a long
    /// recording does not need its decoded audio in memory at once.
    static func readLevels(_ path: String, windowMs: UInt64 = windowMs) -> [Float]? {
        guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)) else { return nil }
        let rate = file.processingFormat.sampleRate
        let window = AVAudioFrameCount(max(1, (rate * Double(windowMs) / 1000).rounded()))
        let block = window * 50
        guard file.length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: block) else { return nil }
        var levels: [Float] = []
        levels.reserveCapacity(Int(file.length / AVAudioFramePosition(window)) + 1)
        var sum: Float = 0
        var count: AVAudioFrameCount = 0
        while file.framePosition < file.length {
            buffer.frameLength = 0
            guard (try? file.read(into: buffer, frameCount: block)) != nil, buffer.frameLength > 0,
                  let data = buffer.floatChannelData else { break }
            let samples = data[0]
            for j in 0..<Int(buffer.frameLength) {
                sum += samples[j] * samples[j]
                count += 1
                if count == window {
                    levels.append(sqrt(sum / Float(count)))
                    sum = 0
                    count = 0
                }
            }
        }
        if count > 0 { levels.append(sqrt(sum / Float(count))) }
        return levels
    }
}

/// The silent stretches per recording, read once in the background.
@Observable
final class SilenceMap {
    static let shared = SilenceMap()

    private(set) var spans: [String: [Range<UInt64>]] = [:]
    @ObservationIgnored private var loading: Set<String> = []

    /// The stretches of `rec`, or nil while they are read.
    func spans(for rec: String, path: String) -> [Range<UInt64>]? {
        if let found = spans[rec] { return found }
        guard !loading.contains(rec), FileManager.default.fileExists(atPath: path) else { return nil }
        loading.insert(rec)
        Task.detached(priority: .utility) {
            let found = SilenceSpans.readLevels(path).map { SilenceSpans.find(levels: $0) } ?? []
            await MainActor.run {
                self.spans[rec] = found
                self.loading.remove(rec)
            }
        }
        return nil
    }
}
