// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

// Flow 13: Picture in Picture for a video on the page (PAG-27). A button over the page while a video plays puts it
// in Picture in Picture; it plays on when the page or the notebook closes, until Picture in Picture ends.

/// The videos in Picture in Picture whose page has closed: kept playing here until Picture in Picture ends. Used
/// on the main thread only, as the editor is.
final class VideoPictureInPictureKeeper {
    static let shared = VideoPictureInPictureKeeper()

    private var kept: [VideoPlayback] = []

    /// Takes over `playback` from its page: no more ink is tied to its time, and it stops once Picture in Picture
    /// ends.
    func keep(_ playback: VideoPlayback) {
        playback.onTime = nil
        playback.isDetached = true
        playback.onPictureInPictureEnded = { [weak self, weak playback] in
            guard let self, let playback else { return }
            self.release(playback)
        }
        kept.append(playback)
    }

    /// Stops every kept video: a video that starts on a page plays alone.
    func stopAll() {
        let videos = kept
        kept = []
        for video in videos { video.stop() }
    }

    private func release(_ playback: VideoPlayback) {
        kept.removeAll { $0 === playback }
        playback.stop()
    }
}

/// Picture in Picture, over the page while its video plays.
struct VideoPictureInPictureButton: View {
    let model: NotebookEditorModel

    var body: some View {
        InkButton(variant: .secondary) {
            model.startVideoPictureInPicture()
        } label: {
            Label { Text(exportKept: "Picture in Picture") } icon: { Image(systemName: "pip.enter") }
        }
        .accessibilityIdentifier("video.pip")
    }
}

extension NotebookEditorModel {
    /// Flow 13: the playing video in Picture in Picture, or a toast saying why not.
    func startVideoPictureInPicture() {
        guard let videoPlayback else { return }
        switch videoPlayback.startPictureInPicture() {
        case .started:
            break
        case .unsupported:
            toast = EditorToast(message: XKL.tr("Picture in Picture isn't available on this device"))
        case .notReady:
            toast = EditorToast(message: XKL.tr("The video is still loading. Try again in a moment."))
        }
    }
}
