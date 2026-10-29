// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Observation

/// Bar heights for the player's timeline, read from the audio file once per
/// recording. Long files are sampled at evenly spaced points instead of
/// decoded whole, so a three-hour lecture takes as long as a short one.
@Observable
final class Waveform {
    static let shared = Waveform()
    static let barCount = 64

    private(set) var bars: [String: [Float]] = [:]
    @ObservationIgnored private var loading: Set<String> = []

    func bars(for rec: String, path: String) -> [Float]? {
        if let found = bars[rec] { return found }
        guard !loading.contains(rec), FileManager.default.fileExists(atPath: path) else { return nil }
        loading.insert(rec)
        Task.detached(priority: .utility) {
            let values = Self.read(path) ?? Array(repeating: 0.15, count: Self.barCount)
            await MainActor.run {
                self.bars[rec] = values
                self.loading.remove(rec)
            }
        }
        return nil
    }

    static func read(_ path: String) -> [Float]? {
        guard let file = try? AVAudioFile(forReading: URL(fileURLWithPath: path)) else { return nil }
        let length = file.length
        guard length > 0 else { return nil }
        let window: AVAudioFrameCount = 2048
        guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: window) else { return nil }
        var peaks: [Float] = []
        for i in 0..<barCount {
            file.framePosition = AVAudioFramePosition(Double(length) * Double(i) / Double(barCount))
            buffer.frameLength = 0
            guard (try? file.read(into: buffer, frameCount: window)) != nil, let data = buffer.floatChannelData else {
                peaks.append(0)
                continue
            }
            var sum: Float = 0
            let n = Int(buffer.frameLength)
            for j in 0..<n { sum += data[0][j] * data[0][j] }
            peaks.append(n > 0 ? sqrt(sum / Float(n)) : 0)
        }
        let top = max(peaks.max() ?? 0, 0.0001)
        return peaks.map { max(0.12, min(1, $0 / top)) }
    }
}
