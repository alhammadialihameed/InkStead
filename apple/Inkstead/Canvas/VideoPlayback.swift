// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import AVKit
import UIKit

/// A video playing in place on the page (PAG-27): its player layer sits in the page view over the
/// frame, so it scrolls, zooms and turns with the page. While it plays, the core ties new ink to its
/// time (the editor tells the core where the video is); a tap pauses it. Never starts by itself (UI-23).
/// Used on the main thread only, as the editor is.
///
/// Flow 13: Picture in Picture from the same player layer. While it is in Picture in Picture the video plays on
/// when its page or notebook closes (VideoPictureInPictureKeeper), until Picture in Picture ends.
final class VideoPlayback: NSObject, AVPictureInPictureControllerDelegate {
    let objectID: String
    let player: AVPlayer
    let layer: AVPlayerLayer
    /// The video's position changed or it paused: (seconds, playing).
    var onTime: ((Double, Bool) -> Void)?
    /// Picture in Picture ended (closed, or back in the app).
    var onPictureInPictureEnded: (() -> Void)?
    /// The page it plays on has closed: Back to the app from Picture in Picture has nothing to return to.
    var isDetached = false
    private var observer: Any?
    private var endObserver: NSObjectProtocol?
    private var pictureInPicture: AVPictureInPictureController?

    init(objectID: String, url: URL, frame: CGRect, rotation: CGFloat = 0, in view: UIView) {
        self.objectID = objectID
        player = AVPlayer(url: url)
        layer = AVPlayerLayer(player: player)
        super.init()
        layer.videoGravity = .resizeAspect
        layer.frame = frame
        if rotation != 0 { layer.setAffineTransform(CGAffineTransform(rotationAngle: rotation * .pi / 180)) }
        layer.cornerRadius = 6
        layer.masksToBounds = true
        view.layer.addSublayer(layer)
        if AVPictureInPictureController.isPictureInPictureSupported() {
            pictureInPicture = AVPictureInPictureController(playerLayer: layer)
            pictureInPicture?.delegate = self
        }
        observer = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 4), queue: .main) { [weak self] time in
            guard let self else { return }
            self.onTime?(time.seconds, self.player.timeControlStatus != .paused)
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: player.currentItem, queue: .main) { [weak self] _ in
            self?.onTime?(self?.player.currentTime().seconds ?? 0, false)
        }
    }

    var isPlaying: Bool { player.timeControlStatus != .paused }

    func play(from seconds: Double? = nil) {
        Self.usePlaybackAudio()
        if let seconds { player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
        player.play()
        onTime?(player.currentTime().seconds, true)
    }

    func pause() {
        player.pause()
        onTime?(player.currentTime().seconds, false)
    }

    func stop() {
        pictureInPicture?.delegate = nil
        if pictureInPicture?.isPictureInPictureActive == true { pictureInPicture?.stopPictureInPicture() }
        pictureInPicture = nil
        onPictureInPictureEnded = nil
        player.pause()
        if let observer { player.removeTimeObserver(observer) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        observer = nil
        endObserver = nil
        layer.removeFromSuperlayer()
    }

    // MARK: Picture in Picture (flow 13)

    enum PictureInPictureStart {
        case started
        /// The device has no Picture in Picture.
        case unsupported
        /// Not yet: the video is still loading.
        case notReady
    }

    var isInPictureInPicture: Bool { pictureInPicture?.isPictureInPictureActive == true }

    func startPictureInPicture() -> PictureInPictureStart {
        guard let pictureInPicture else { return .unsupported }
        guard pictureInPicture.isPictureInPicturePossible else { return .notReady }
        Self.usePlaybackAudio()
        if !isPlaying { play() }
        pictureInPicture.startPictureInPicture()
        return .started
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ controller: AVPictureInPictureController) {
        onPictureInPictureEnded?()
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: Error) {
        onPictureInPictureEnded?()
    }

    func pictureInPictureController(_ controller: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        // On its page the layer is still there to go back to; after the page closed there is none.
        completionHandler(!isDetached)
    }

    /// The playback audio category, which Picture in Picture needs and which keeps the sound on in silent mode.
    /// Left alone while something records (the recorder's play-and-record), so a recording never stops for a video.
    static func usePlaybackAudio() {
        let session = AVAudioSession.sharedInstance()
        guard session.category != .playAndRecord, session.category != .record else { return }
        try? session.setCategory(.playback, mode: .moviePlayback)
        try? session.setActive(true)
    }

    /// The first image and the size and length of a video file, for a new frame.
    static func describe(_ url: URL) async -> (poster: Data?, size: CGSize, duration: Double) {
        let asset = AVURLAsset(url: url)
        let duration = (try? await asset.load(.duration).seconds) ?? 0
        var size = CGSize.zero
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let natural = try? await track.load(.naturalSize), let transform = try? await track.load(.preferredTransform) {
            let turned = natural.applying(transform)
            size = CGSize(width: abs(turned.width), height: abs(turned.height))
        }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 960, height: 960)
        var poster: Data?
        if let image = try? await generator.image(at: .zero).image {
            poster = UIImage(cgImage: image).jpegData(compressionQuality: 0.8)
        }
        return (poster, size, duration.isFinite ? duration : 0)
    }
}
