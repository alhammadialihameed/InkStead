// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Writes raw AAC-LC frames as an ADTS stream: a 7-byte header (no CRC) per
/// frame, so the file stays readable up to the last whole frame after a
/// crash (AUD-01). The core joins the chunks into an `.m4a` on stop.
final class ADTSWriter {
    static let sampleRates: [Int] = [96_000, 88_200, 64_000, 48_000, 44_100, 32_000, 24_000, 22_050, 16_000, 12_000, 11_025, 8_000, 7_350]

    let sampleRate: Int
    let channels: Int
    private var handle: FileHandle?
    private(set) var path: String
    /// Frames written to the current file.
    private(set) var frames = 0

    init(path: String, sampleRate: Int = 48_000, channels: Int = 1) throws {
        self.path = path
        self.sampleRate = sampleRate
        self.channels = channels
        try open(path)
    }

    /// Audio in the current file, in milliseconds.
    var durationMs: UInt64 {
        UInt64(frames) * 1024 * 1000 / UInt64(max(1, sampleRate))
    }

    /// The ADTS header for one frame of `payload` bytes.
    static func header(payload: Int, sampleRate: Int, channels: Int) -> [UInt8] {
        let length = payload + 7
        let rateIndex = UInt8(sampleRates.firstIndex(of: sampleRate) ?? 3)
        let profile: UInt8 = 1  // AAC-LC: object type 2, written as type minus one
        let channel = UInt8(channels & 0x7)
        return [
            0xFF,
            0xF1,  // MPEG-4, layer 0, no CRC
            (profile << 6) | (rateIndex << 2) | (channel >> 2),
            ((channel & 0x3) << 6) | UInt8((length >> 11) & 0x3),
            UInt8((length >> 3) & 0xFF),
            UInt8((length & 0x7) << 5) | 0x1F,
            0xFC,  // buffer fullness 0x7FF (variable), one raw data block
        ]
    }

    func write(frame: Data) {
        guard let handle, !frame.isEmpty else { return }
        var data = Data(Self.header(payload: frame.count, sampleRate: sampleRate, channels: channels))
        data.append(frame)
        handle.write(data)
        frames += 1
    }

    /// Closes this file and goes on in the next chunk.
    func rotate(to next: String) throws {
        close()
        try open(next)
    }

    func close() {
        guard let handle else { return }
        try? handle.synchronize()
        try? handle.close()
        self.handle = nil
    }

    private func open(_ path: String) throws {
        self.path = path
        frames = 0
        let fm = FileManager.default
        if !fm.fileExists(atPath: path) {
            try fm.createDirectory(atPath: (path as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
            fm.createFile(atPath: path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: URL(fileURLWithPath: path))
        try handle.seekToEnd()
        self.handle = handle
    }

    deinit {
        close()
    }
}
