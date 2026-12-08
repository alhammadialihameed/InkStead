// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import UIKit

/// A video playing in place on the page (PAG-27): its player layer sits in the page view over the
/// frame, so it scrolls, zooms and turns with the page. While it plays, the core ties new ink to its
/// time (the editor tells the core where the video is); a tap pauses it. Never starts by itself (UI-23).
/// Used on the main thread only, as the editor is.
final class VideoPlayback {
    let objectID: String
    let player: AVPlayer
    let layer: AVPlayerLayer
    let pip: VideoPiPController
    /// The video's position changed or it paused: (seconds, playing).
    var onTime: ((Double, Bool) -> Void)?
    private var observer: Any?
    private var endObserver: NSObjectProtocol?

    init(objectID: String, url: URL, frame: CGRect, rotation: CGFloat = 0, in view: UIView,
         pipSupportedOverride: Bool? = nil) {
        self.objectID = objectID
        player = AVPlayer(url: url)
        layer = AVPlayerLayer(player: player)
        pip = VideoPiPController(isSupportedOverride: pipSupportedOverride)
        layer.videoGravity = .resizeAspect
        layer.frame = frame
        if rotation != 0 { layer.setAffineTransform(CGAffineTransform(rotationAngle: rotation * .pi / 180)) }
        layer.cornerRadius = 6
        layer.masksToBounds = true
        view.layer.addSublayer(layer)
        pip.attach(to: layer)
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
        if let seconds { player.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero) }
        player.play()
        onTime?(player.currentTime().seconds, true)
    }

    func pause() {
        player.pause()
        onTime?(player.currentTime().seconds, false)
    }

    func stop() {
        pip.detach()
        player.pause()
        if let observer { player.removeTimeObserver(observer) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        observer = nil
        endObserver = nil
        layer.removeFromSuperlayer()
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
