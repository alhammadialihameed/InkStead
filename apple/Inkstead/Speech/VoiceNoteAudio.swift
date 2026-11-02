// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Observation
import UIKit

/// The microphone side of a voice note (AUD-07): the same encoder as a
/// notebook recording (AUD-01), writing to the chunk the core names. The core
/// keeps the journal, so a crash leaves a note it can repair.
@Observable
final class VoiceNoteRecorder {
    static let shared = VoiceNoteRecorder()

    enum StartFailure: Equatable {
        case denied
        case busy
        case failed(String)
    }

    private(set) var isRecording = false
    /// Hands-free: the finger may let go.
    var isLocked = false
    private(set) var conversation: String?
    private(set) var elapsedMs: UInt64 = 0
    /// The last levels, oldest first, 0 to 1.
    private(set) var levels: [Float] = Array(repeating: 0, count: 28)
    /// The live transcript while recording (AUD-08 step 8); nil when it is
    /// off or could not start (no speech model).
    private(set) var live: InkLiveTranscript?

    @ObservationIgnored private var library: SpeechLibraryBackend?
    @ObservationIgnored private var recorder: AudioRecorder?
    @ObservationIgnored private var started = Date()
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var liveTask: Task<Void, Never>?

    /// Starts within the tap; the message shows once it stops.
    @MainActor
    func start(library: SpeechLibraryBackend, conversation: String, locked: Bool) async -> StartFailure? {
        guard !isRecording else { return nil }
        guard !RecordingController.shared.isRecording else { return .busy }
        guard await RecordingController.requestPermission() else { return .denied }
        AudioPlayer.shared.pause()
        VoicePlayer.shared.stop()
        let recorder = AudioRecorder()
        let bitrate = AudioQuality.speech.bitrate
        do {
            try recorder.prepare()
            let start = try library.startVoiceNote(conversation: conversation)
            do {
                // One chunk: a voice note stays well under the rotation size.
                try recorder.beginWriting(chunkPath: start.chunkPath, chunkMs: AudioSettings.maximumMs, bitrate: bitrate)
            } catch {
                try? library.cancelVoiceNote()
                throw error
            }
        } catch {
            recorder.finish()
            return .failed(error.userMessage)
        }
        recorder.onLevel = { [weak self] level in self?.push(level) }
        self.library = library
        self.recorder = recorder
        self.conversation = conversation
        isLocked = locked
        isRecording = true
        started = Date()
        elapsedMs = 0
        levels = Array(repeating: 0, count: levels.count)
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        UIApplication.shared.isIdleTimerDisabled = true
        if SpeechSettings.shared.liveTranscript { startLive(library: library, recorder: recorder) }
        return nil
    }

    /// Hands the audio to the core and runs a live pass about once a second
    /// on a worker. Quietly does nothing without a speech model.
    @MainActor
    private func startLive(library: SpeechLibraryBackend, recorder: AudioRecorder) {
        let rate = UInt32(AudioRecorder.sampleRate)
        guard (try? library.startLiveTranscript(lang: SpeechSettings.shared.language, rate: rate)) != nil else { return }
        live = InkLiveTranscript(stable: "", tentative: "", heardMs: 0, paused: false)
        recorder.onSamples = { samples in library.pushLiveAudio(samples, rate: rate) }
        UIDevice.current.isBatteryMonitoringEnabled = true
        liveTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let low = Self.lowPower
                let step = await Task.detached(priority: .utility) {
                    library.setLiveLowPower(low)
                    return Result(catching: { try library.stepLiveTranscript() })
                }.value
                guard let self, self.liveTask != nil, !Task.isCancelled else { return }
                switch step {
                case .success(let text?): self.live = text
                case .success(nil): break
                case .failure:
                    // The model did not load: no live text this time.
                    self.live = nil
                    return
                }
            }
        }
    }

    /// Under 20% and not charging, Low Power Mode, or a hot device (AUD-08).
    @MainActor
    static var lowPower: Bool {
        let device = UIDevice.current
        let battery = device.batteryLevel >= 0 && device.batteryLevel < 0.2 && device.batteryState == .unplugged
        let thermal = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
        return battery || thermal || ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    /// Stops and sends. Nil for a note under half a second, which is dropped.
    @MainActor
    func finish() async -> Result<InkVoiceMessage?, Error>? {
        guard isRecording, let library, let recorder else { return nil }
        end()
        recorder.finish()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let result = await Task.detached { Result(catching: { try library.finishVoiceNote() }) }.value
        if case .success(let message?) = result, let audio = message.audioPath, SpeechSettings.shared.when != .manual {
            SpeechQueue.shared.queue(audioPath: audio, user: false)
        }
        return result
    }

    func cancel() {
        guard isRecording, let library, let recorder else { return }
        end()
        recorder.finish()
        try? library.cancelVoiceNote()
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    private func end() {
        timer?.invalidate()
        timer = nil
        liveTask?.cancel()
        liveTask = nil
        recorder?.onSamples = nil
        if live != nil {
            library?.stopLiveTranscript()
            live = nil
        }
        isRecording = false
        isLocked = false
        conversation = nil
        self.recorder = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func tick() {
        elapsedMs = UInt64(max(0, Date().timeIntervalSince(started)) * 1000)
        if elapsedMs >= AudioSettings.maximumMs {
            Task { @MainActor in _ = await self.finish() }
        }
    }

    private func push(_ level: Float) {
        levels.removeFirst()
        levels.append(level)
    }
}

/// Plays one voice note at a time, with the position for the word highlight
/// (AUD-07 point 5).
@Observable
final class VoicePlayer {
    static let shared = VoicePlayer()

    /// The message playing or paused.
    private(set) var messageID: String?
    private(set) var isPlaying = false
    private(set) var positionMs: UInt64 = 0
    private(set) var durationMs: UInt64 = 0

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var timer: Timer?

    /// Plays `url` from `ms`, or goes on where it was.
    func play(_ id: String, url: URL, from ms: UInt64? = nil) {
        if messageID != id || player == nil {
            stop()
            do {
                try AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
                try AVAudioSession.sharedInstance().setActive(true)
                let player = try AVAudioPlayer(contentsOf: url)
                player.prepareToPlay()
                self.player = player
                messageID = id
                durationMs = UInt64(player.duration * 1000)
            } catch {
                return
            }
        }
        guard let player else { return }
        if let ms { player.currentTime = Double(ms) / 1000 }
        AudioPlayer.shared.pause()
        player.play()
        isPlaying = true
        startTimer()
    }

    func toggle(_ id: String, url: URL) {
        if messageID == id, isPlaying { pause() } else { play(id, url: url) }
    }

    func seek(_ id: String, url: URL, to ms: UInt64) {
        play(id, url: url, from: ms)
    }

    func pause() {
        player?.pause()
        isPlaying = false
        timer?.invalidate()
        timer = nil
    }

    func stop() {
        pause()
        player?.stop()
        player = nil
        messageID = nil
        positionMs = 0
    }

    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let player else { return }
        positionMs = UInt64(player.currentTime * 1000)
        if !player.isPlaying {
            isPlaying = false
            timer?.invalidate()
            timer = nil
            if positionMs + 100 >= durationMs { positionMs = 0 }
        }
    }
}
