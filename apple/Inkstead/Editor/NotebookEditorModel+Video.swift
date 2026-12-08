// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

// Videos on the page (PAG-27, docs/spec/tools/videos.md): Insert › Video copies a file of up to 500 MB
// into the notebook with its first image; a tap on the frame plays it in place and a tap pauses it;
// ink written meanwhile is tied to the playing time, and a tap on that ink plays from there.

extension NotebookEditorModel {
    /// Insert › Video from Files: copies the video into the notebook and puts its frame in the middle of
    /// the view. A file over 500 MB is not copied (a file link keeps it instead). On the main actor:
    /// after reading the video the frame goes on the page, which lays out views.
    @MainActor
    func insertVideo(at url: URL) async {
        guard let notebookCanvas else { return }
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
        guard bytes <= PageVideo.maxBytes else {
            toast = EditorToast(message: CanvasL10n.tr("This video is over 500 MB. Link to it instead."))
            return
        }
        // Reading and copying up to 500 MB happens off the main thread; only the frame goes on the
        // page on it.
        let ext = url.pathExtension.isEmpty ? "mp4" : url.pathExtension.lowercased()
        let stored: Result<String, Error>? = await Task.detached(priority: .userInitiated) {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
            do {
                return .success(try notebookCanvas.addAsset(data, ext: ext))
            } catch {
                return .failure(error)
            }
        }.value
        guard let stored else {
            toast = EditorToast(message: CanvasL10n.tr("This video can't be read"))
            return
        }
        let info = await VideoPlayback.describe(url)
        dispatchPrecondition(condition: .onQueue(.main))
        do {
            let src = try stored.get()
            let poster = try info.poster.map { try notebookCanvas.addAsset($0, ext: "jpg") }
            let size = PageVideo.frameSize(for: info.size)
            let at = CGPoint(x: defaultInsertPoint.x - size.width / 2 + 60, y: defaultInsertPoint.y)
            var extra: [String: Any] = ["src": src, "duration": (info.duration * 10).rounded() / 10,
                                        "title": url.deletingPathExtension().lastPathComponent]
            if let poster { extra["poster"] = poster }
            addObject(InkObject.json(type: "video", rect: CGRect(origin: at, size: size), extra: extra))
        } catch {
            report(error)
        }
    }

    /// A tap on a video frame: plays it in place from where it was, or pauses it.
    func toggleVideo(_ object: InkObject, from seconds: Double? = nil) {
        guard let video = PageVideo(object), let canvas, let notebookCanvas else { return }
        if let playing = videoPlayback, playing.objectID == object.id {
            if let seconds {
                playing.play(from: seconds)
            } else if playing.isPlaying {
                playing.pause()
            } else {
                playing.play()
            }
            return
        }
        stopVideo()
        let url = URL(fileURLWithPath: notebookCanvas.assetPath(video.src))
        let origin = canvas.pageView.origin
        let playback = VideoPlayback(objectID: object.id, url: url, frame: object.rect.offsetBy(dx: -origin.x, dy: -origin.y),
                                     rotation: CGFloat(object.rot), in: canvas.pageView)
        playback.onTime = { [weak self] seconds, playing in
            self?.videoTimeChanged(object.id, seconds: seconds, playing: playing)
        }
        videoPlayback = playback
        playback.play(from: seconds)
    }

    /// Stops the video playing on the page, when leaving the page or the notebook.
    /// Keeps floating Picture in Picture alive unless `force` is true (`13:pip-window`).
    func stopVideo(force: Bool = false) {
        if !force, videoPlayback?.pip.isActive == true { return }
        videoPlayback?.stop()
        videoPlayback = nil
        try? board?.setVideoPlaying(nil, atMs: 0)
    }

    /// Toggles Picture in Picture for the active video, showing a fallback notice when unavailable (`13:pip`, `13:pip-unsupported`).
    @discardableResult
    func toggleVideoPictureInPicture() -> Bool {
        guard let playback = videoPlayback else { return false }
        let started = playback.pip.togglePictureInPicture()
        if !started, let message = playback.pip.unavailableMessage {
            toast = EditorToast(message: message)
        }
        return started
    }

    /// Where the playing video is: the core ties ink written meanwhile to that time.
    private func videoTimeChanged(_ id: String, seconds: Double, playing: Bool) {
        let ms = UInt64(max(0, seconds.isFinite ? seconds : 0) * 1000)
        try? board?.setVideoPlaying(playing ? id : nil, atMs: ms)
    }

    /// Whether the ink at a page point was written while a video that is still on the page played: the
    /// touch model treats a finger there as a tap (#401).
    func canvasHasVideoTime(at point: CGPoint) -> Bool {
        guard let board, let hit = board.videoTime(at: point, radius: 8) else { return false }
        return canvas?.pageView.object(hit.media) != nil
    }

    /// A tap on ink written while a video played: plays the video from there. False when the ink
    /// there has no video time.
    func videoTimeTap(at point: CGPoint) -> Bool {
        guard let board, let hit = board.videoTime(at: point, radius: 8),
              let object = canvas?.pageView.object(hit.media) else { return false }
        toggleVideo(object, from: Double(hit.atMs) / 1000)
        return true
    }
}
