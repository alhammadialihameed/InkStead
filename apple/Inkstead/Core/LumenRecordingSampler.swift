// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
#if canImport(InksteadCore)
import InksteadCore
#endif

final class LumenRecordingSampler: Sendable {
    func windows(file: String, count: UInt32) -> [[Float]] {
        guard !Thread.isMainThread, count > 0, count <= 32 else { return [] }
        do {
            let audio = try AVAudioFile(forReading: URL(fileURLWithPath: file),
                                        commonFormat: .pcmFormatFloat32, interleaved: false)
            let format = audio.processingFormat
            let length = audio.length
            let channels = Int(format.channelCount)
            guard length > 0, length <= Int64.max / Int64(count), channels > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 2048) else { return [] }
            var result: [[Float]] = []
            for index in 0..<count {
                let start = length * Int64(index) / Int64(count)
                audio.framePosition = start
                guard audio.framePosition == start else { return [] }
                try audio.read(into: buffer, frameCount: UInt32(min(2048, length - start)))
                guard buffer.frameLength > 0, let data = buffer.floatChannelData else { return [] }
                var mono = [Float](repeating: 0, count: Int(buffer.frameLength))
                for frame in mono.indices {
                    var sum: Float = 0
                    for channel in 0..<channels { sum += data[channel][frame] }
                    guard sum.isFinite else { return [] }
                    mono[frame] = min(1, max(-1, sum / Float(channels)))
                }
                result.append(mono)
            }
            return result
        } catch {
            return []
        }
    }
}

#if canImport(InksteadCore)
extension LumenRecordingSampler: RecordingSampler {}
#endif
