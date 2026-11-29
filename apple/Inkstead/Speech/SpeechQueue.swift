// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Foundation
import Observation
import UIKit

/// Runs the core's transcription queue on this device (AUD-08): one job at
/// a time, off the main thread, at utility priority. For each job it decodes
/// the recording to the 16 kHz PCM file the core names, then lets the core
/// run whisper.cpp (or the system recognizer for the `system` model) and
/// write the transcript. It pauses on a hot device or low battery and goes on
/// where it stopped, since the core keeps the progress.
@Observable
final class SpeechQueue {
    static let shared = SpeechQueue()

    /// Bumped when a job changed, so screens reload what they show.
    private(set) var revision = 0
    /// The job running now.
    private(set) var running: InkSpeechJob?
    /// Paused for heat or battery, not by the person.
    private(set) var heldBack = false
    /// A message for whichever screen shows transcription state.
    var notice: String?

    @ObservationIgnored private weak var library: SpeechLibraryBackend?
    @ObservationIgnored private var working = false
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private let systemEngine = SystemSpeechEngine()

    /// Starts working through the queue of `library`.
    func attach(_ library: SpeechLibraryBackend) {
        self.library = library
        // AUD-25: questions whose transcript was made while the app was away.
        if let backend = library as? LibraryBackend {
            PendingRecordingQuestions.flush(service: libraryAI(backend), library: backend)
        }
        if observers.isEmpty { observe() }
        kick()
    }

    /// Adds a recording and starts at once when the settings allow it.
    @discardableResult
    func queue(audioPath: String, options: InkSpeechJobOptions = SpeechSettings.shared.jobOptions(), user: Bool) -> InkSpeechJob? {
        guard let library else { return nil }
        do {
            let job = try library.queueTranscription(audioPath: audioPath, options: options, user: user)
            revision += 1
            if job.state == .waitingModel {
                notice = SpeechL10n.tr("Download a speech model in Settings to transcribe on this device.")
            }
            kick(force: user)
            return job
        } catch {
            notice = error.userMessage
            return nil
        }
    }

    func cancel(_ job: InkSpeechJob) {
        library?.cancelSpeechJob(id: job.id)
        revision += 1
    }

    /// A new model is there: jobs that waited for it can go.
    func modelsChanged() {
        guard let library else { return }
        for job in library.speechJobs() where job.state == .waitingModel {
            _ = try? library.queueTranscription(audioPath: job.audioPath, options: job.options, user: job.user)
        }
        revision += 1
        kick()
    }

    // MARK: Running

    /// Runs the next job when nothing runs. `force` ignores the "While
    /// charging" setting, for a job the person asked for.
    func kick(force: Bool = false) {
        guard let library, !working else { return }
        if !force, SpeechSettings.shared.when == .charging, !Self.isCharging { return }
        if Self.mustHoldBack {
            if !heldBack {
                heldBack = true
                library.pauseSpeechJobs()
            }
            return
        }
        if heldBack {
            heldBack = false
            library.resumeSpeechJobs()
        }
        guard let job = library.nextSpeechJob() else { return }
        if !force, SpeechSettings.shared.when == .manual, !job.user { return }
        working = true
        running = job
        let engine: InkSpeechEngine? = job.options.model == "system" ? systemEngine : nil
        Task.detached(priority: .utility) { [weak self] in
            let result = Result(catching: { () throws -> InkSpeechJob in
                let input = try library.speechJobInput(id: job.id)
                try SpeechQueue.decode(input)
                return try library.runSpeechJob(id: job.id, engine: engine)
            })
            await MainActor.run {
                guard let self else { return }
                self.working = false
                self.running = nil
                self.revision += 1
                switch result {
                case .success(let finished):
                    // AUD-25: questions asked during the recording go into its new transcript.
                    if finished.state == .done {
                        PendingRecordingQuestions.transcriptMade(audioPath: finished.audioPath, service: libraryAI(library))
                    }
                    if finished.state == .failed, !finished.message.isEmpty, finished.user {
                        self.notice = SpeechL10n.failed(finished.message)
                    }
                case .failure(let error):
                    library.cancelSpeechJob(id: job.id)
                    self.notice = SpeechL10n.failed(error.userMessage)
                }
                self.kick()
            }
        }
    }

    /// The device is hot or the battery is low and not charging.
    static var mustHoldBack: Bool {
        let thermal = ProcessInfo.processInfo.thermalState
        if thermal == .serious || thermal == .critical { return true }
        if ProcessInfo.processInfo.isLowPowerModeEnabled, !isCharging { return true }
        let level = UIDevice.current.batteryLevel
        return level >= 0 && level < 0.2 && !isCharging
    }

    static var isCharging: Bool {
        let state = UIDevice.current.batteryState
        return state == .charging || state == .full
    }

    private func observe() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let center = NotificationCenter.default
        for name in [
            ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange,
            UIDevice.batteryStateDidChangeNotification, UIDevice.batteryLevelDidChangeNotification,
        ] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.kick()
            })
        }
    }

    // MARK: Decoding

    /// Writes the recording from `fromMs` as 16 kHz mono signed 16-bit
    /// little-endian PCM to `pcmFile`, the form the core reads.
    static func decode(_ input: InkSpeechJobInput) throws {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: input.audioFile))
        let source = file.processingFormat
        guard let target = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: Double(input.sampleRate), channels: 1, interleaved: true),
              let converter = AVAudioConverter(from: source, to: target) else {
            throw DecodeError.unreadable
        }
        let start = AVAudioFramePosition(Double(input.fromMs) / 1000 * source.sampleRate)
        if start > 0 { file.framePosition = min(start, file.length) }
        FileManager.default.createFile(atPath: input.pcmFile, contents: nil)
        guard let handle = FileHandle(forWritingAtPath: input.pcmFile) else { throw DecodeError.unreadable }
        defer { try? handle.close() }

        let frames: AVAudioFrameCount = 16_384
        guard let inBuffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: frames),
              let outBuffer = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(Double(frames) * target.sampleRate / source.sampleRate) + 64)
        else { throw DecodeError.unreadable }
        var finished = false
        while !finished {
            outBuffer.frameLength = 0
            var error: NSError?
            let status = converter.convert(to: outBuffer, error: &error) { _, inputStatus in
                do {
                    try file.read(into: inBuffer, frameCount: frames)
                } catch {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                if inBuffer.frameLength == 0 {
                    inputStatus.pointee = .endOfStream
                    return nil
                }
                inputStatus.pointee = .haveData
                return inBuffer
            }
            if let error { throw error }
            if outBuffer.frameLength > 0, let samples = outBuffer.int16ChannelData?[0] {
                handle.write(Data(bytes: samples, count: Int(outBuffer.frameLength) * 2))
            }
            finished = status == .endOfStream || status == .error || (status == .inputRanDry && outBuffer.frameLength == 0)
        }
    }

    enum DecodeError: LocalizedError {
        case unreadable

        var errorDescription: String? {
            SpeechL10n.tr("The recording could not be read.")
        }
    }
}
