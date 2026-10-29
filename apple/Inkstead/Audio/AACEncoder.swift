// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation

/// Encodes 48 kHz mono PCM to AAC-LC with `AVAudioConverter` and hands
/// each frame to an `ADTSWriter`, moving on to the next chunk file after
/// `chunkMs` of audio (AUD-04). Not thread safe: use it from one queue.
final class AACEncoder {
    /// A chunk is full: the path of the next one, or nil to stay in this one.
    var nextChunk: (() -> String?)?

    let writer: ADTSWriter
    private let converter: AVAudioConverter
    private let chunkMs: UInt64
    private var pending: [AVAudioPCMBuffer] = []
    private var finished = false

    init(input: AVAudioFormat, bitrate: UInt32, writer: ADTSWriter, chunkMs: UInt64) throws {
        var description = AudioStreamBasicDescription(
            mSampleRate: input.sampleRate, mFormatID: kAudioFormatMPEG4AAC, mFormatFlags: 0, mBytesPerPacket: 0,
            mFramesPerPacket: 1024, mBytesPerFrame: 0, mChannelsPerFrame: input.channelCount, mBitsPerChannel: 0, mReserved: 0
        )
        guard let output = AVAudioFormat(streamDescription: &description),
              let converter = AVAudioConverter(from: input, to: output) else { throw EncoderError.unavailable }
        converter.bitRate = Int(bitrate)
        self.converter = converter
        self.writer = writer
        self.chunkMs = chunkMs
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard !finished else { return }
        pending.append(buffer)
        drain(flush: false)
    }

    /// Writes the encoder's last samples and closes the file.
    func finish() {
        guard !finished else { return }
        drain(flush: true)
        finished = true
        writer.close()
    }

    private func drain(flush: Bool) {
        let packetSize = max(converter.maximumOutputPacketSize, 1536)
        while true {
            let available = pending.reduce(0) { $0 + Int($1.frameLength) }
            if !flush, available < 1024 { return }
            let out = AVAudioCompressedBuffer(format: converter.outputFormat, packetCapacity: 8, maximumPacketSize: packetSize)
            var error: NSError?
            let status = converter.convert(to: out, error: &error) { [weak self] _, inputStatus in
                guard let self, !self.pending.isEmpty else {
                    inputStatus.pointee = flush ? .endOfStream : .noDataNow
                    return nil
                }
                inputStatus.pointee = .haveData
                return self.pending.removeFirst()
            }
            if error != nil { return }
            write(out)
            if status == .endOfStream || status == .error || (out.packetCount == 0 && pending.isEmpty) { return }
        }
    }

    private func write(_ buffer: AVAudioCompressedBuffer) {
        guard let descriptions = buffer.packetDescriptions else { return }
        for i in 0..<Int(buffer.packetCount) {
            let d = descriptions[i]
            guard d.mDataByteSize > 0 else { continue }
            writer.write(frame: Data(bytes: buffer.data.advanced(by: Int(d.mStartOffset)), count: Int(d.mDataByteSize)))
            if writer.durationMs >= chunkMs, let next = nextChunk?() {
                try? writer.rotate(to: next)
            }
        }
    }

    enum EncoderError: LocalizedError {
        case unavailable

        var errorDescription: String? { AudioL10n.tr("This device can't encode AAC audio.") }
    }
}
