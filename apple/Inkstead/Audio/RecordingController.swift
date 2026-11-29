// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import Observation
import UIKit

/// The one recording this device runs (AUD-01, AUD-04). It outlives the
/// notebook editor, so a recording keeps going in the library, in another
/// app and with the screen off. The core keeps the clock, the events and the
/// stamps; this drives the microphone and the controls.
@Observable
final class RecordingController {
    static let shared = RecordingController()

    struct Mark: Identifiable, Equatable {
        var atMs: UInt64
        var label: String
        var id: UInt64 { atMs }
    }

    enum StartFailure: Equatable {
        case denied
        case otherNotebook(String)
        case failed(String)
    }

    private(set) var status: InkRecordingStatus?
    private(set) var marks: [Mark] = []
    /// The last levels, oldest first, 0 to 1.
    private(set) var levels: [Float] = Array(repeating: 0, count: 34)
    private(set) var route = "built-in"
    private(set) var quality = AudioSettings.shared.quality
    /// Set when the recording ran for the "Ask after" time (AUD-04).
    var asksToContinue = false
    /// Set when a call ended and Resume after a call is Ask.
    var asksToResume = false
    /// A message for whichever screen shows recording state.
    var notice: String?
    /// The notice is "storage is almost full": its toast offers Free up space (A5-2).
    var noticeOffersTrash = false
    private(set) var isStopping = false
    /// Paused by a call or another app, not by the person.
    private(set) var interrupted = false

    @ObservationIgnored private var library: AudioLibraryBackend?
    @ObservationIgnored private var recorder: AudioRecorder?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var askedAt: UInt64 = 0
    @ObservationIgnored private var observers: [NSObjectProtocol] = []
    @ObservationIgnored private var lastSpaceCheck: CFTimeInterval = 0
    /// AUD-25: the live transcript this recording feeds, for Ask during the recording.
    @ObservationIgnored private var liveSpeech: SpeechLibraryBackend?
    @ObservationIgnored private var liveTask: Task<Void, Never>?

    /// True while this recording feeds the core's live transcript.
    var feedsLiveTranscript: Bool { liveSpeech != nil }

    var isRecording: Bool { status != nil }
    var isPaused: Bool { status?.paused ?? false }
    var elapsedMs: UInt64 { status?.elapsedMs ?? 0 }
    var notebookID: String? { status?.notebookID }

    func isRecording(in notebookID: String) -> Bool { status?.notebookID == notebookID }

    // MARK: Permission

    static var permission: AVAudioApplication.recordPermission { AVAudioApplication.shared.recordPermission }

    static func requestPermission() async -> Bool {
        if SNTestState.isOn(.micOff) { return false }
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return true
        case .denied: return false
        default: return await AVAudioApplication.requestRecordPermission()
        }
    }

    /// Free space on the library's volume, in bytes.
    static var freeSpace: Int64 {
        let values = try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? .max
    }

    static let warnBelow: Int64 = 200 * 1_000_000
    static let stopBelow: Int64 = 50 * 1_000_000

    // MARK: Start and stop

    /// Starts recording into a notebook, within about 300 ms of the tap once
    /// permission is there.
    @MainActor
    func start(library: AudioLibraryBackend, notebookID: String, pageID: String?) async -> StartFailure? {
        if let status {
            return status.notebookID == notebookID ? nil : .otherNotebook(status.title)
        }
        guard await Self.requestPermission() else { return .denied }
        AudioPlayer.shared.pause()
        let quality = AudioSettings.shared.quality
        let recorder = AudioRecorder()
        do {
            try recorder.prepare()
            let start = try library.startRecording(
                notebookID: notebookID, title: AudioSettings.defaultTitle(), bitrate: quality.bitrate, pageID: pageID
            )
            do {
                try recorder.beginWriting(chunkPath: start.chunkPath, chunkMs: start.chunkMs, bitrate: quality.bitrate)
            } catch {
                try? library.cancelRecording()
                recorder.finish()
                throw error
            }
        } catch {
            recorder.finish()
            return .failed(error.userMessage)
        }
        recorder.nextChunk = { [weak library] in try? library?.nextRecordingChunk() }
        recorder.onLevel = { [weak self] level in self?.push(level) }
        recorder.onFailure = { [weak self] error in self?.notice = error.userMessage }
        self.library = library
        self.recorder = recorder
        self.quality = quality
        marks = []
        levels = Array(repeating: 0, count: levels.count)
        route = AudioRecorder.currentRoute
        askedAt = 0
        interrupted = false
        status = library.recordingStatus()
        observe()
        startTimer()
        UIApplication.shared.isIdleTimerDisabled = true
        // StatesNotesUITests: a call takes the microphone once the recording runs.
        if SNTestState.isOn(.recordingInterrupted) {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(2))
                self?.interruptedBySystem(reason: "test")
            }
        }
        return nil
    }

    func pause() {
        guard let library, let recorder, status?.paused == false else { return }
        recorder.pauseWriting()
        do {
            status = try library.pauseRecording()
            recorder.pauseEngine()
        } catch {
            notice = error.userMessage
        }
    }

    func resume() {
        asksToResume = false
        guard let library, let recorder, status?.paused == true else { return }
        do {
            try AudioRecorder.configureSession()
            status = try library.resumeRecording()
            try recorder.resumeWriting()
            interrupted = false
        } catch {
            notice = error.userMessage
        }
    }

    /// "Mark moment". A label names it at once (long press).
    @discardableResult
    func mark(label: String = "") -> Mark? {
        guard let library else { return nil }
        do {
            let at = try library.markRecording(label: label)
            let mark = Mark(atMs: at, label: label)
            marks.append(mark)
            return mark
        } catch {
            notice = error.userMessage
            return nil
        }
    }

    func rename(_ mark: Mark, to label: String) {
        guard let library, let index = marks.firstIndex(of: mark) else { return }
        do {
            try library.labelRecordingMark(atMs: mark.atMs, label: label)
            marks[index].label = label
        } catch {
            notice = error.userMessage
        }
    }

    /// The editor shows another page.
    func pageShown(_ pageID: String, in notebookID: String) {
        guard let library, status?.notebookID == notebookID else { return }
        _ = try? library.recordingPage(pageID)
    }

    /// Stops and writes the `.m4a`. The core's join runs off the main thread.
    @MainActor
    func stop() async -> Result<InkRecording, Error>? {
        guard let library, let recorder, !isStopping else { return nil }
        isStopping = true
        timer?.invalidate()
        stopLiveTranscript()
        recorder.finish()
        let result = await Task.detached { Result(catching: { try library.stopRecording() }) }.value
        endSession()
        isStopping = false
        return result
    }

    private func endSession() {
        stopLiveTranscript()
        for observer in observers { NotificationCenter.default.removeObserver(observer) }
        observers = []
        timer?.invalidate()
        timer = nil
        recorder = nil
        library = nil
        status = nil
        interrupted = false
        asksToContinue = false
        asksToResume = false
        UIApplication.shared.isIdleTimerDisabled = false
    }

    // MARK: Live transcript (AUD-25)

    /// Whether a notebook recording feeds the live transcript: while it records, Ask during the recording can be
    /// shown (AI and its switch on), and Settings › Speech › Live transcript is on. A voice note holds the core's one
    /// live transcript, so not while one records. Pure, for the tests.
    static func wantsLiveTranscript(recording: Bool, askShown: Bool, liveSetting: Bool, voiceNoteRecording: Bool) -> Bool {
        recording && askShown && liveSetting && !voiceNoteRecording
    }

    /// Starts or stops feeding the live transcript, as `wanted` says. Without a speech model the core refuses and
    /// nothing is fed; Ask then says the live transcript is off.
    @MainActor
    func updateLiveTranscript(_ wanted: Bool, speech: SpeechLibraryBackend?) {
        if wanted, let speech {
            startLiveTranscript(speech)
        } else {
            stopLiveTranscript()
        }
    }

    /// Hands the microphone's samples to the core and runs a live pass about once a second on a worker, as voice
    /// notes do (VoiceNoteRecorder.startLive).
    @MainActor
    private func startLiveTranscript(_ speech: SpeechLibraryBackend) {
        guard liveSpeech == nil, let recorder else { return }
        let rate = UInt32(AudioRecorder.sampleRate)
        guard (try? speech.startLiveTranscript(lang: SpeechSettings.shared.language, rate: rate)) != nil else { return }
        liveSpeech = speech
        recorder.onSamples = { samples in speech.pushLiveAudio(samples, rate: rate) }
        UIDevice.current.isBatteryMonitoringEnabled = true
        liveTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                let low = VoiceNoteRecorder.lowPower
                let step = await Task.detached(priority: .utility) {
                    speech.setLiveLowPower(low)
                    return Result(catching: { try speech.stepLiveTranscript() })
                }.value
                guard let self, self.liveTask != nil, !Task.isCancelled else { return }
                if case .failure = step {
                    // The model did not load: no live transcript for this recording.
                    self.stopLiveTranscript()
                    return
                }
            }
        }
    }

    private func stopLiveTranscript() {
        liveTask?.cancel()
        liveTask = nil
        recorder?.onSamples = nil
        if let speech = liveSpeech {
            liveSpeech = nil
            speech.stopLiveTranscript()
        }
    }

    // MARK: Clock

    private func startTimer() {
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let library else { return }
        status = library.recordingStatus()
        guard let status, !status.paused else { return }
        let hours = AudioSettings.shared.askAfterHours
        if hours > 0, askedAt == 0, status.elapsedMs >= UInt64(hours) * 3_600_000 {
            askedAt = status.elapsedMs
            asksToContinue = true
        }
        if status.elapsedMs >= AudioSettings.maximumMs {
            notice = AudioL10n.tr("The recording reached 8 hours and stopped.")
            Task { @MainActor in _ = await self.stopAndKeep() }
        }
        let now = CACurrentMediaTime()
        if now - lastSpaceCheck > 30 {
            lastSpaceCheck = now
            if Self.freeSpace < Self.stopBelow {
                noticeOffersTrash = true
                notice = AudioL10n.format(
                    "Storage is almost full, so the recording stopped. Everything up to now is saved (%@).", AudioTime.clock(status.elapsedMs)
                )
                Task { @MainActor in _ = await self.stopAndKeep() }
            }
        }
    }

    /// Stops without a screen to report to; the result goes to `notice`.
    @MainActor
    func stopAndKeep() async -> InkRecording? {
        guard let result = await stop() else { return nil }
        switch result {
        case .success(let recording): return recording
        case .failure(let error):
            notice = error.userMessage
            return nil
        }
    }

    private func push(_ level: Float) {
        guard status?.paused == false else { return }
        levels.removeFirst()
        levels.append(level)
    }

    // MARK: Interruptions and routes (AUD-04)

    private func observe() {
        let center = NotificationCenter.default
        let session = AVAudioSession.sharedInstance()
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: session, queue: .main) { [weak self] note in
            self?.interruption(note)
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: session, queue: .main) { [weak self] note in
            self?.routeChanged(note)
        })
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: session, queue: .main) { [weak self] _ in
            self?.notice = AudioL10n.tr("The audio system restarted. Tap Resume to go on recording.")
            self?.interruptedBySystem(reason: "media-reset")
        })
        // Long recordings off: the recording pauses when Inkstead leaves the screen.
        observers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, !AudioSettings.shared.longRecordings, self.status?.paused == false else { return }
            self.pause()
            self.notice = AudioL10n.tr("Recording paused when Inkstead left the screen. Long recordings is off in Settings › Audio and AI.")
        })
    }

    private func interruption(_ note: Notification) {
        guard let info = note.userInfo, let raw = info[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            let reason: String
            if let r = info[AVAudioSessionInterruptionReasonKey] as? UInt,
               AVAudioSession.InterruptionReason(rawValue: r) == .routeDisconnected {
                reason = "route"
            } else {
                reason = "call"
            }
            interruptedBySystem(reason: reason)
        case .ended:
            let options = (info[AVAudioSessionInterruptionOptionKey] as? UInt).map(AVAudioSession.InterruptionOptions.init) ?? []
            guard interrupted else { return }
            switch AudioSettings.shared.resumeAfterCall {
            case .always: if options.contains(.shouldResume) { resume() }
            case .ask: asksToResume = true
            case .never: break
            }
        @unknown default:
            break
        }
    }

    private func interruptedBySystem(reason: String) {
        guard let library, status?.paused == false else { return }
        recorder?.pauseWriting()
        do {
            status = try library.interruptRecording(reason: reason)
            interrupted = true
        } catch {
            notice = error.userMessage
        }
    }

    private func routeChanged(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        switch reason {
        case .newDeviceAvailable, .oldDeviceUnavailable, .override:
            let next = AudioRecorder.currentRoute
            guard next != route else { return }
            route = next
            _ = try? library?.recordingRouteChange(to: next)
        default:
            break
        }
    }

    var routeTitle: String {
        switch route {
        case "bluetooth": AudioL10n.tr("Bluetooth microphone")
        case "usb": AudioL10n.tr("USB microphone")
        case "headset": AudioL10n.tr("Headset microphone")
        default: AudioL10n.tr("Built-in microphone")
        }
    }
}
