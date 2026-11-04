// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

/// The notebook editor's part of recording and playback (AUD-01 to AUD-06).
struct EditorAudioState: Equatable {
    /// The player under the title bar; while it is open, fingers tap ink to play it.
    var panelOpen = false
    /// Newest first.
    var recordings: [InkRecording] = []
    var replay = InkReplaySettings()
    var menu: AudioStrokeMenu?
    var showsRecordingCard = false
    var showsPermissionAlert = false
    var exportURL: URL?
    var isImporting = false
    /// Something stamped on this page.
    var pageHasStamps = false
    var tipShown = false
    /// The transcript next to the page (AUD-11).
    var showsTranscript = false
}

/// The long-press menu on stamped ink (AUD-02 point 7).
struct AudioStrokeMenu: Equatable {
    var hit: InkAudioHit
    /// In the canvas view.
    var point: CGPoint
    var recordingTitle: String
}

extension NotebookEditorModel {
    var audioLibrary: AudioLibraryBackend? { library as? AudioLibraryBackend }
    var audioNotebook: AudioNotebookBackend? { notebook as? AudioNotebookBackend }
    var audioPage: AudioPageBackend? { page as? AudioPageBackend }
    var hasAudio: Bool { audioLibrary != nil && audioNotebook != nil }

    private var player: AudioPlayer { .shared }
    private var recorder: RecordingController { .shared }

    var isRecordingHere: Bool { recorder.isRecording(in: notebookID) }

    /// The recording the player has, when it belongs to this notebook.
    var playerRecording: InkRecording? {
        guard player.notebookID == notebookID else { return nil }
        return player.recording
    }

    // MARK: Loading

    func reloadRecordings() {
        guard let audioNotebook else { return }
        audio.recordings = audioNotebook.recordings().reversed()
        audio.replay = audioNotebook.audioReplay()
        if let current = playerRecording {
            if let fresh = audio.recordings.first(where: { $0.id == current.id }) {
                player.refresh(fresh)
            } else {
                player.stop(save: false)
            }
        }
        audioMomentsRec = nil
    }

    func pageDidOpen() {
        if let id = currentPage?.id { recorder.pageShown(id, in: notebookID) }
        refreshAudioMarks()
        lastReplayKey = nil
        updateReplay(force: true)
    }

    /// Dotted underlines under ink that can be tapped, while the panel is open.
    func refreshAudioMarks() {
        let known = Set(audio.recordings.map(\.id))
        let items = (audioPage?.stampedItems() ?? []).filter { known.contains($0.rec) }
        audio.pageHasStamps = !items.isEmpty
        canvas?.pageView.setAudioMarks(audio.panelOpen ? items.map(\.id) : [])
    }

    // MARK: Panel

    func toggleAudioPanel() {
        audio.panelOpen ? closeAudioPanel() : openAudioPanel()
    }

    func openAudioPanel() {
        reloadRecordings()
        if playerRecording == nil, let latest = audio.recordings.first {
            select(latest)
        }
        audio.panelOpen = true
        audio.showsRecordingCard = false
        canvas?.updateFingerMode()
        refreshAudioMarks()
        startReplayLink()
    }

    func closeAudioPanel() {
        audio.panelOpen = false
        audio.menu = nil
        canvas?.updateFingerMode()
        stopReplayLink()
        canvas?.pageView.setReplay(nil)
        refreshAudioMarks()
    }

    /// Loads a recording into the player.
    func select(_ recording: InkRecording) {
        guard let audioNotebook, let path = try? audioNotebook.audioPath(rec: recording.id) else { return }
        player.load(
            recording, path: path, notebookID: notebookID, notebookTitle: title, notebookPath: notebookPath,
            library: audioLibrary
        )
        audioMomentsRec = nil
        lastReplayKey = nil
        updateReplay(force: true)
    }

    func play(_ recording: InkRecording, from ms: UInt64?) {
        if playerRecording?.id != recording.id { select(recording) }
        guard !player.missingFile else {
            toast = EditorToast(message: AudioL10n.tr("This recording is not on this device yet."))
            return
        }
        player.play(from: ms)
    }

    // MARK: Taps (AUD-02)

    /// While writing along, fingers draw as usual.
    var canvasAudioTaps: Bool { audio.panelOpen && !isRecordingHere && !player.isWritingAlong }

    func canvasAudioTap(at point: CGPoint) -> Bool {
        audio.menu = nil
        guard let hit = audioPage?.audioHit(x: Float(point.x), y: Float(point.y), leadMs: AudioSettings.shared.leadInMs),
              let recording = audio.recordings.first(where: { $0.id == hit.rec }) else { return false }
        if hit.atMs > recording.durationMs, recording.durationMs > 0 {
            toast = EditorToast(message: AudioL10n.tr("The recording ends before this moment. Playing from its last part."))
            play(recording, from: recording.durationMs > 5000 ? recording.durationMs - 5000 : 0)
            return true
        }
        play(recording, from: hit.playFromMs)
        if !audio.tipShown {
            audio.tipShown = true
            let lead = AudioSettings.shared.leadInSeconds
            toast = EditorToast(message: lead > 0
                ? AudioL10n.format(
                    "Playing from %@, %@. Long press for more.", AudioTime.clock(hit.playFromMs),
                    AudioL10n.format("%lld seconds before you wrote this", lead)
                )
                : AudioL10n.format("Playing from %@. Long press for more.", AudioTime.clock(hit.playFromMs)))
        }
        return true
    }

    func canvasAudioPress(at point: CGPoint, viewPoint: CGPoint) -> Bool {
        guard let hit = audioPage?.audioHit(x: Float(point.x), y: Float(point.y), leadMs: AudioSettings.shared.leadInMs),
              let recording = audio.recordings.first(where: { $0.id == hit.rec }) else { return false }
        audio.menu = AudioStrokeMenu(hit: hit, point: viewPoint, recordingTitle: recording.title)
        return true
    }

    func playFromMenu() {
        guard let menu = audio.menu, let recording = audio.recordings.first(where: { $0.id == menu.hit.rec }) else { return }
        audio.menu = nil
        play(recording, from: menu.hit.playFromMs)
    }

    /// "Copy time link": a wikilink to the moment, `[[Book.ink/audio/r_….m4a#t=754|12:34]]`.
    func copyTimeLink() {
        guard let menu = audio.menu, let recording = audio.recordings.first(where: { $0.id == menu.hit.rec }) else { return }
        audio.menu = nil
        do {
            let link = try audioLibrary?.audioTimeLink(
                notebookPath: notebookPath, rec: recording.id, ext: recording.fileExtension, atMs: menu.hit.playFromMs
            )
            UIPasteboard.general.string = link
            toast = EditorToast(message: AudioL10n.tr("Time link copied"))
        } catch {
            report(error)
        }
    }

    /// Plays a time link that opened this notebook.
    func playPendingLink() {
        guard let link = player.pendingLink, !notebookPath.isEmpty,
              link.notebook == notebookPath || notebookPath.hasSuffix("/" + link.notebook) else { return }
        player.pendingLink = nil
        reloadRecordings()
        guard let recording = audio.recordings.first(where: { $0.id == link.rec }) else {
            toast = EditorToast(message: AudioL10n.tr("This recording is no longer in the notebook."))
            return
        }
        if !audio.panelOpen { openAudioPanel() }
        play(recording, from: link.atMs)
    }

    // MARK: Replay (AUD-03)

    private func startReplayLink() {
        guard replayLink == nil else { return }
        let target = ReplayTarget(model: self)
        let link = CADisplayLink(target: target, selector: #selector(ReplayTarget.tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        link.add(to: .main, forMode: .common)
        replayLink = link
    }

    func stopReplayLink() {
        replayLink?.invalidate()
        replayLink = nil
        lastReplayKey = nil
    }

    /// Redraws the page for the playback time when it changed.
    func updateReplay(force: Bool = false) {
        guard audio.panelOpen, let recording = playerRecording, let audioPage else {
            if force { canvas?.pageView.setReplay(nil) }
            return
        }
        let t = player.positionMs
        let settings = audio.replay
        let key = "\(recording.id)|\(currentPage?.id ?? "")|\(t / 33)|\(settings.mode.rawValue)|\(player.isPlaying)"
        guard force || key != lastReplayKey else { return }
        lastReplayKey = key
        if settings.followPage, player.isPlaying, let pageID = followedPage(recording.id, at: t), pageID != currentPage?.id {
            go(toPage: pageID)
            return
        }
        guard settings.mode != .off else {
            canvas?.pageView.setReplay(nil)
            return
        }
        var looks = audioPage.audioReplay(rec: recording.id, atMs: t, settings: settings)
        // Follow lights up only while playing, as the prototype shows.
        if settings.mode == .follow, !player.isPlaying {
            looks = looks.map { var look = $0; look.highlight = 0; return look }
        }
        canvas?.pageView.setReplay(looks)
    }

    private func followedPage(_ rec: String, at t: UInt64) -> String? {
        if audioMomentsRec != rec {
            audioMoments = (try? audioNotebook?.recordingMoments(rec: rec)) ?? []
            audioMomentsRec = rec
        }
        guard !audioMoments.isEmpty else { return nil }
        return audioLibrary?.followPage(audioMoments, atMs: t)
    }

    func setReplayMode(_ mode: InkReplayMode) {
        var next = audio.replay
        next.mode = mode
        saveReplay(next)
    }

    func setFollowPage(_ on: Bool) {
        var next = audio.replay
        next.followPage = on
        saveReplay(next)
    }

    private func saveReplay(_ settings: InkReplaySettings) {
        audio.replay = settings
        do {
            try audioNotebook?.setAudioReplay(settings)
        } catch {
            report(error)
        }
        updateReplay(force: true)
    }

    // MARK: Recording (AUD-01)

    @MainActor
    func startRecording() async {
        guard let audioLibrary else { return }
        if RecordingController.freeSpace < RecordingController.warnBelow {
            toast = EditorToast(message: AudioL10n.tr("Less than 200 MB is free. A long recording may not fit."))
        }
        closeAudioPanel()
        let failure = await recorder.start(library: audioLibrary, notebookID: notebookID, pageID: currentPage?.id)
        switch failure {
        case nil:
            let settings = AudioSettings.shared
            if settings.showsNotice, !settings.noticeShown {
                settings.noticeShown = true
                toast = EditorToast(message: AudioL10n.tr("Recording. Let others know. Strokes you write now are linked to this moment."))
            } else {
                toast = EditorToast(message: AudioL10n.tr("Recording."))
            }
        case .denied:
            audio.showsPermissionAlert = true
        case .otherNotebook(let title):
            toast = EditorToast(message: AudioL10n.format("“%@” is still recording. Stop it first.", title))
        case .failed(let message):
            errorMessage = message
        }
    }

    @MainActor
    func stopRecording() async {
        audio.showsRecordingCard = false
        guard let result = await recorder.stop() else { return }
        switch result {
        case .success(let recording):
            reloadRecordings()
            if let saved = audio.recordings.first(where: { $0.id == recording.id }) { select(saved) }
            let transcribes = speechLibrary != nil && AudioSettings.shared.afterStop == .always
            toast = EditorToast(message: transcribes
                ? AudioL10n.format(
                    UIDevice.current.userInterfaceIdiom == .pad
                        ? "Recording saved (%@). Transcribing on this iPad, nothing leaves the device."
                        : "Recording saved (%@). Transcribing on this iPhone, nothing leaves the device.",
                    AudioTime.clock(recording.durationMs))
                : AudioL10n.format("Recording saved (%@).", AudioTime.clock(recording.durationMs)))
            // M5: transcribe it as "After stop" says (AUD-08).
            recordingStopped(recording)
        case .failure(let error):
            report(error)
        }
        refreshAudioMarks()
    }

    // MARK: Managing (AUD-06)

    func rename(_ recording: InkRecording, to title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != recording.title, let audioNotebook else { return }
        do {
            let renamed = try audioNotebook.renameRecording(recording.id, title: name)
            player.refresh(renamed)
            reloadRecordings()
        } catch {
            report(error)
        }
    }

    func delete(_ recording: InkRecording, removeTimestamps: Bool) {
        guard let audioLibrary else { return }
        do {
            if playerRecording?.id == recording.id { player.stop(save: true) }
            let entry = try audioLibrary.deleteRecording(notebookID: notebookID, rec: recording.id, removeTimestamps: removeTimestamps)
            if removeTimestamps { pullRemoteStrokes() }
            reloadRecordings()
            refreshAudioMarks()
            toast = EditorToast(message: AudioL10n.tr("Recording moved to the trash"), actionTitle: L10n.tr("Undo")) { [weak self] in
                guard let self else { return }
                _ = try? self.library.restoreTrash(id: entry.id)
                self.reloadRecordings()
                self.refreshAudioMarks()
            }
        } catch {
            report(error)
        }
    }

    func export(_ recording: InkRecording) {
        guard let audioNotebook else { return }
        do {
            let path = try audioNotebook.audioPath(rec: recording.id)
            guard FileManager.default.fileExists(atPath: path) else {
                toast = EditorToast(message: AudioL10n.tr("This recording is not on this device yet."))
                return
            }
            audio.exportURL = try AudioImport.exportCopy(of: path, title: recording.title)
        } catch {
            report(error)
        }
    }

    @MainActor
    func importAudio(from url: URL) async {
        guard let audioLibrary else { return }
        audio.isImporting = true
        let notebookID = notebookID
        let result = await Task.detached {
            do {
                return Result<InkRecording, Error>.success(try await AudioImport.run(url, notebookID: notebookID, library: audioLibrary))
            } catch {
                return .failure(error)
            }
        }.value
        audio.isImporting = false
        switch result {
        case .success(let recording):
            reloadRecordings()
            if let saved = audio.recordings.first(where: { $0.id == recording.id }) { select(saved) }
            toast = EditorToast(message: AudioL10n.format("Imported “%@”", recording.title))
        case .failure(let error):
            errorMessage = error.userMessage
        }
    }

    /// "Write along with import": new ink gets the playback position.
    func toggleWriteAlong() {
        if player.isWritingAlong {
            player.stopWriteAlong()
            toast = EditorToast(message: AudioL10n.tr("Writing along is off"))
        } else {
            player.startWriteAlong()
            if player.isWritingAlong {
                toast = EditorToast(message: AudioL10n.tr("Play and write: new ink gets the playback time"))
            }
        }
        canvas?.updateFingerMode()
    }

    /// The editor closes.
    func audioEditorClosed() {
        stopReplayLink()
        player.stopWriteAlong()
        if playerRecording != nil, !AudioSettings.shared.keepPlaying { player.stop(save: true) }
    }
}

/// Holds the model weakly for the display link, which retains its target.
private final class ReplayTarget: NSObject {
    weak var model: NotebookEditorModel?

    init(model: NotebookEditorModel) {
        self.model = model
    }

    @objc func tick(_ link: CADisplayLink) {
        guard let model else {
            link.invalidate()
            return
        }
        model.updateReplay()
    }
}
