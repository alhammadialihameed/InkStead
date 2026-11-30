// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import MediaPlayer
import Observation
import UIKit

/// Plays a notebook's recordings (AUD-02, AUD-05): `AVPlayer` with the
/// time-domain pitch algorithm, so voices keep their pitch at every speed;
/// the lock screen and headphone controls; the last position per recording
/// through the core, so another device can continue there. One player for
/// the app, so playback can go on after the notebook closes.
@Observable
final class AudioPlayer {
    static let shared = AudioPlayer()

    private(set) var recording: InkRecording?
    private(set) var notebookID: String?
    private(set) var notebookTitle = ""
    /// The notebook's library path, for time links.
    private(set) var notebookPath = ""
    private(set) var isPlaying = false
    private(set) var positionMs: UInt64 = 0
    private(set) var rate: Float = AudioSettings.shared.defaultSpeed
    /// Set when the file is not on this device.
    private(set) var missingFile = false
    /// A playback request from a time link, for the notebook to pick up.
    var pendingLink: InkTimeLink?

    @ObservationIgnored private var player: AVPlayer?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var endObserver: NSObjectProtocol?
    @ObservationIgnored private weak var library: AudioLibraryBackend?
    @ObservationIgnored private var lastSaved: UInt64 = 0
    @ObservationIgnored private var commandsInstalled = false
    @ObservationIgnored private var writeAlong = false
    /// The file of the loaded recording, for Skip silence.
    @ObservationIgnored private var path: String?

    var durationMs: UInt64 { recording?.durationMs ?? 0 }
    var hasRecording: Bool { recording != nil }

    func isLoaded(_ rec: String) -> Bool { recording?.id == rec }

    // MARK: Loading

    /// Loads a recording, at its saved position. Nothing changes when it is already loaded.
    func load(
        _ recording: InkRecording, path: String, notebookID: String, notebookTitle: String, notebookPath: String,
        library: AudioLibraryBackend?
    ) {
        if self.recording?.id == recording.id, player != nil {
            self.recording = recording
            return
        }
        stop(save: true)
        self.recording = recording
        self.notebookID = notebookID
        self.notebookTitle = notebookTitle
        self.notebookPath = notebookPath
        self.library = library
        self.path = path
        let url = URL(fileURLWithPath: path)
        missingFile = !FileManager.default.fileExists(atPath: path)
        let item = AVPlayerItem(url: url)
        item.audioTimePitchAlgorithm = .timeDomain
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = false
        self.player = player
        let saved = (try? library?.playbackPosition(rec: recording.id)) ?? nil
        positionMs = min(saved ?? 0, recording.durationMs)
        lastSaved = positionMs
        if positionMs > 0 { seekPlayer(to: positionMs) }
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 20), queue: .main) { [weak self] time in
            self?.timeChanged(time)
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            self?.finished()
        }
        installRemoteCommands()
        updateNowPlaying()
        prepareSkipSilence()
    }

    /// Reads the silent stretches of the loaded recording when Skip silence is on.
    func prepareSkipSilence() {
        guard AudioSettings.shared.skipSilence, let recording, let path else { return }
        _ = SilenceMap.shared.spans(for: recording.id, path: path)
    }

    /// Takes the recording's new title or marks.
    func refresh(_ recording: InkRecording) {
        guard self.recording?.id == recording.id else { return }
        self.recording = recording
        updateNowPlaying()
    }

    /// Stops and forgets the recording.
    func stop(save: Bool = true) {
        if save { savePosition() }
        stopWriteAlong()
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        player = nil
        recording = nil
        path = nil
        notebookID = nil
        isPlaying = false
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: Controls

    func play(from ms: UInt64? = nil) {
        guard let player, let recording else { return }
        if missingFile {
            missingFile = !FileManager.default.fileExists(atPath: (player.currentItem?.asset as? AVURLAsset)?.url.path ?? "")
            if missingFile { return }
        }
        if RecordingController.shared.isRecording { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        if let ms {
            let at = min(ms, recording.durationMs)
            positionMs = at
            seekPlayer(to: at)
        } else if positionMs >= recording.durationMs, recording.durationMs > 0 {
            positionMs = 0
            seekPlayer(to: 0)
        }
        player.playImmediately(atRate: rate)
        isPlaying = true
        syncWriteAlong()
        updateNowPlaying()
    }

    func pause() {
        guard isPlaying else { return }
        player?.pause()
        isPlaying = false
        savePosition()
        syncWriteAlong()
        updateNowPlaying()
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    func seek(to ms: UInt64) {
        let at = min(ms, durationMs)
        positionMs = at
        seekPlayer(to: at)
        syncWriteAlong()
        updateNowPlaying()
    }

    func skip(by seconds: Int) {
        let delta = Int64(seconds) * 1000
        seek(to: UInt64(max(0, min(Int64(durationMs), Int64(positionMs) + delta))))
    }

    func setRate(_ next: Float) {
        rate = next
        player?.defaultRate = next
        if isPlaying { player?.rate = next }
        syncWriteAlong()
        updateNowPlaying()
    }

    func cycleRate() {
        setRate(AudioSettings.nextSpeed(after: rate))
    }

    private func seekPlayer(to ms: UInt64) {
        player?.seek(
            to: CMTime(value: CMTimeValue(ms), timescale: 1000), toleranceBefore: .zero, toleranceAfter: .zero
        )
    }

    private func timeChanged(_ time: CMTime) {
        guard isPlaying, time.isNumeric else { return }
        positionMs = UInt64(max(0, time.seconds * 1000))
        // Skip silence: on over a quiet stretch to where speaking starts again.
        if AudioSettings.shared.skipSilence, let recording, let spans = SilenceMap.shared.spans[recording.id],
           let target = SilenceSpans.skipTarget(positionMs, in: spans) {
            positionMs = min(target, recording.durationMs)
            seekPlayer(to: positionMs)
        }
        if writeAlong { try? library?.updateWriteAlong(positionMs: positionMs, playing: true, rate: rate) }
        if positionMs > lastSaved + 5000 || positionMs + 5000 < lastSaved { savePosition() }
    }

    private func finished() {
        isPlaying = false
        positionMs = durationMs
        savePosition()
        syncWriteAlong()
        updateNowPlaying()
    }

    private func savePosition() {
        guard let recording, let library else { return }
        lastSaved = positionMs
        try? library.setPlaybackPosition(rec: recording.id, atMs: positionMs)
    }

    // MARK: Write along (AUD-06)

    var isWritingAlong: Bool { writeAlong }

    /// New ink gets the playback position of this recording.
    func startWriteAlong() {
        guard let recording, let notebookID, let library else { return }
        do {
            try library.startWriteAlong(notebookID: notebookID, rec: recording.id, positionMs: positionMs)
            writeAlong = true
            syncWriteAlong()
        } catch {
            writeAlong = false
        }
    }

    func stopWriteAlong() {
        guard writeAlong else { return }
        writeAlong = false
        library?.stopWriteAlong()
    }

    private func syncWriteAlong() {
        guard writeAlong else { return }
        try? library?.updateWriteAlong(positionMs: positionMs, playing: isPlaying, rate: rate)
    }

    // MARK: Lock screen and headphones

    private func installRemoteCommands() {
        guard !commandsInstalled else { return }
        commandsInstalled = true
        NotificationCenter.default.addObserver(forName: AppLockNames.changed, object: nil, queue: .main) { [weak self] _ in
            self?.updateNowPlaying()
        }
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.addTarget { [weak self] _ in
            self?.play()
            return .success
        }
        center.pauseCommand.addTarget { [weak self] _ in
            self?.pause()
            return .success
        }
        center.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.toggle()
            return .success
        }
        let step = NSNumber(value: AudioSettings.shared.skipSeconds)
        center.skipBackwardCommand.preferredIntervals = [step]
        center.skipForwardCommand.preferredIntervals = [step]
        center.skipBackwardCommand.addTarget { [weak self] _ in
            self?.skip(by: -AudioSettings.shared.skipSeconds)
            return .success
        }
        center.skipForwardCommand.addTarget { [weak self] _ in
            self?.skip(by: AudioSettings.shared.skipSeconds)
            return .success
        }
        center.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
            self?.seek(to: AudioTime.ms(event.positionTime))
            return .success
        }
        center.changePlaybackRateCommand.supportedPlaybackRates = AudioSettings.speeds.map { NSNumber(value: $0) }
        center.changePlaybackRateCommand.addTarget { [weak self] event in
            guard let event = event as? MPChangePlaybackRateCommandEvent else { return .commandFailed }
            let wanted = AudioSettings.speeds.min { abs($0 - event.playbackRate) < abs($1 - event.playbackRate) } ?? 1
            self?.setRate(wanted)
            return .success
        }
    }

    private func updateNowPlaying() {
        guard let recording else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        var info = Self.nowPlayingNames(recording: recording.title, notebook: notebookTitle, hidden: AppLockNames.hidden)
        info[MPMediaItemPropertyPlaybackDuration] = AudioTime.seconds(recording.durationMs)
        info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = AudioTime.seconds(positionMs)
        info[MPNowPlayingInfoPropertyPlaybackRate] = isPlaying ? Double(rate) : 0
        info[MPNowPlayingInfoPropertyDefaultPlaybackRate] = Double(rate)
        info[MPNowPlayingInfoPropertyMediaType] = MPNowPlayingInfoMediaType.audio.rawValue
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
    }

    /// The names the device's lock screen and Control Center show: none of them while the app lock is on (UI-26).
    static func nowPlayingNames(recording: String, notebook: String, hidden: Bool) -> [String: Any] {
        if hidden { return [MPMediaItemPropertyTitle: AudioL10n.tr("Audio")] }
        return [MPMediaItemPropertyTitle: recording, MPMediaItemPropertyAlbumTitle: notebook]
    }
}
