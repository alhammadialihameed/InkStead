// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Foundation

/// The microphone side of a recording (AUD-01, AUD-04): an `AVAudioEngine`
/// tap on the input, converted to 48 kHz mono, encoded to AAC-LC with
/// `AVAudioConverter` and written as ADTS frames to the chunk file the core
/// names. The core keeps the clock and the metadata; this class only turns
/// sound into frames.
///
/// The engine runs before the core's clock starts, and buffers are written
/// only while `isWriting` is set, so the audio and the stroke stamps start
/// together instead of the engine's start-up delay apart.
final class AudioRecorder {
    static let sampleRate: Double = 48_000

    /// The level of the last buffer, 0 to 1, on the main thread.
    var onLevel: ((Float) -> Void)?
    /// A chunk is full: return the path of the next one (called on the encoder queue).
    var nextChunk: (() -> String?)?
    /// The engine stopped on its own and could not restart.
    var onFailure: ((Error) -> Void)?
    /// The written audio as 48 kHz mono samples, on the encoder queue
    /// (the live transcript of a voice note).
    var onSamples: (([Float]) -> Void)?

    private let engine = AVAudioEngine()
    private let queue = DispatchQueue(label: "org.inkstead.audio.encode", qos: .userInitiated)
    private let pcmFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)!
    private var resampler: AVAudioConverter?
    /// Lives on `queue`.
    private var encoder: AACEncoder?
    private var tapInstalled = false
    private var configObserver: NSObjectProtocol?
    private var lastLevel: CFTimeInterval = 0
    /// Read on the audio thread, set on the main thread.
    private let writing = Atomic(false)

    var isRunning: Bool { engine.isRunning }

    deinit {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
    }

    // MARK: Session

    static func configureSession() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try session.setPreferredSampleRate(sampleRate)
        try session.setActive(true)
    }

    /// `built-in`, `bluetooth`, `usb`, `headset` or `other`, as the core logs it.
    static var currentRoute: String {
        guard let port = AVAudioSession.sharedInstance().currentRoute.inputs.first?.portType else { return "built-in" }
        switch port {
        case .builtInMic: return "built-in"
        case .bluetoothHFP, .bluetoothLE, .bluetoothA2DP: return "bluetooth"
        case .usbAudio: return "usb"
        case .headsetMic: return "headset"
        case .carAudio: return "car"
        default: return "other"
        }
    }

    // MARK: Engine

    /// Starts the microphone without writing.
    func prepare() throws {
        try Self.configureSession()
        try installTap()
        engine.prepare()
        try engine.start()
        if configObserver == nil {
            // A new microphone (route change) stops the engine; start it again
            // with the new input format.
            configObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
            ) { [weak self] _ in self?.restartAfterChange() }
        }
    }

    /// Writes from now on into `chunkPath`.
    func beginWriting(chunkPath: String, chunkMs: UInt64, bitrate: UInt32) throws {
        let writer = try ADTSWriter(path: chunkPath, sampleRate: Int(Self.sampleRate), channels: 1)
        let encoder = try AACEncoder(input: pcmFormat, bitrate: bitrate, writer: writer, chunkMs: max(60_000, chunkMs))
        encoder.nextChunk = { [weak self] in self?.nextChunk?() }
        queue.sync { self.encoder = encoder }
        writing.value = true
    }

    /// Stops writing; the engine keeps the microphone until `pauseEngine`.
    func pauseWriting() {
        writing.value = false
    }

    func resumeWriting() throws {
        if !engine.isRunning {
            try Self.configureSession()
            try installTap()
            try engine.start()
        }
        writing.value = true
    }

    /// Lets go of the microphone while paused, so the system's orange dot goes off.
    func pauseEngine() {
        writing.value = false
        engine.pause()
    }

    /// Stops and closes the chunk file. Waits for the encoder.
    func finish() {
        writing.value = false
        engine.stop()
        removeTap()
        queue.sync {
            self.encoder?.finish()
            self.encoder = nil
        }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func installTap() throws {
        removeTap()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw RecorderError.noMicrophone }
        resampler = AVAudioConverter(from: format, to: pcmFormat)
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
            self?.received(buffer)
        }
        tapInstalled = true
    }

    private func removeTap() {
        guard tapInstalled else { return }
        engine.inputNode.removeTap(onBus: 0)
        tapInstalled = false
    }

    private func restartAfterChange() {
        guard writing.value, !engine.isRunning else { return }
        do {
            try installTap()
            try engine.start()
        } catch {
            onFailure?(error)
        }
    }

    // MARK: Audio thread

    private func received(_ buffer: AVAudioPCMBuffer) {
        reportLevel(buffer)
        guard writing.value, let resampler else { return }
        let ratio = Self.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio + 64)
        guard let out = AVAudioPCMBuffer(pcmFormat: pcmFormat, frameCapacity: capacity) else { return }
        var given = false
        var error: NSError?
        resampler.convert(to: out, error: &error) { _, status in
            if given {
                status.pointee = .noDataNow
                return nil
            }
            given = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, out.frameLength > 0 else { return }
        queue.async { [weak self] in
            self?.encoder?.append(out)
            if let onSamples = self?.onSamples, let data = out.floatChannelData {
                onSamples(Array(UnsafeBufferPointer(start: data[0], count: Int(out.frameLength))))
            }
        }
    }

    private func reportLevel(_ buffer: AVAudioPCMBuffer) {
        let now = CACurrentMediaTime()
        guard now - lastLevel > 0.08, let data = buffer.floatChannelData else { return }
        lastLevel = now
        let n = Int(buffer.frameLength)
        guard n > 0 else { return }
        var sum: Float = 0
        for i in 0..<n { sum += data[0][i] * data[0][i] }
        let rms = sqrt(sum / Float(n))
        // -50 dB to 0 dB onto 0 to 1.
        let db = 20 * log10(max(rms, 1e-6))
        let level = min(1, max(0, (db + 50) / 50))
        DispatchQueue.main.async { [weak self] in self?.onLevel?(level) }
    }

    enum RecorderError: LocalizedError {
        case noMicrophone

        var errorDescription: String? {
            switch self {
            case .noMicrophone: AudioL10n.tr("No microphone is available.")
            }
        }
    }
}

/// A flag shared between the main thread and the audio thread.
final class Atomic<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Value

    init(_ value: Value) { stored = value }

    var value: Value {
        get { lock.lock(); defer { lock.unlock() }; return stored }
        set { lock.lock(); stored = newValue; lock.unlock() }
    }
}
