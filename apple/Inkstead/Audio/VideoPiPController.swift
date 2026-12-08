// SPDX-License-Identifier: GPL-3.0-or-later

import AVFoundation
import AVKit
import Observation
import SwiftUI

/// Manages system `AVPictureInPictureController` playback for study videos so they can float
/// above notes (`13:pip`, `13:pip-window`, `13:pip-unsupported`).
@Observable
final class VideoPiPController: NSObject, AVPictureInPictureControllerDelegate {
    private let supportedOverride: Bool?
    private var controller: AVPictureInPictureController?
    private var possibleObservation: NSKeyValueObservation?

    private(set) var isActive = false
    private(set) var isPossible = false
    private(set) var unavailableMessage: String?

    /// Whether Picture in Picture is supported on this device.
    var isSupported: Bool {
        supportedOverride ?? AVPictureInPictureController.isPictureInPictureSupported()
    }

    init(isSupportedOverride: Bool? = nil) {
        self.supportedOverride = isSupportedOverride
        super.init()
    }

    /// Attaches Picture in Picture to a playing `AVPlayerLayer`.
    func attach(to playerLayer: AVPlayerLayer) {
        detach()
        guard isSupported else {
            isPossible = false
            return
        }
        guard let pip = AVPictureInPictureController(playerLayer: playerLayer) else {
            isPossible = false
            return
        }
        pip.delegate = self
        pip.canStartPictureInPictureAutomaticallyFromInline = true
        controller = pip
        isPossible = pip.isPictureInPicturePossible
        possibleObservation = pip.observe(\.isPictureInPicturePossible, options: [.initial, .new]) { [weak self] pip, _ in
            let possible = pip.isPictureInPicturePossible
            DispatchQueue.main.async { [weak self] in
                self?.isPossible = possible
            }
        }
    }

    /// Detaches and releases the PiP controller.
    func detach() {
        possibleObservation?.invalidate()
        possibleObservation = nil
        if isActive {
            controller?.stopPictureInPicture()
        }
        controller?.delegate = nil
        controller = nil
        isActive = false
        isPossible = false
    }

    /// Starts Picture in Picture, or records a clear fallback message when unsupported (`13:pip-unsupported`).
    @discardableResult
    func startPictureInPicture() -> Bool {
        guard isSupported else {
            unavailableMessage = Self.unsupportedFallbackMessage
            return false
        }
        guard let controller else {
            unavailableMessage = Self.unsupportedFallbackMessage
            return false
        }
        configureAudioSession()
        unavailableMessage = nil
        controller.startPictureInPicture()
        return true
    }

    func stopPictureInPicture() {
        controller?.stopPictureInPicture()
        isActive = false
    }

    @discardableResult
    func togglePictureInPicture() -> Bool {
        if isActive {
            stopPictureInPicture()
            return true
        }
        return startPictureInPicture()
    }

    func clearUnavailableMessage() {
        unavailableMessage = nil
    }

    static var unsupportedFallbackMessage: String {
        L10n.tr("Picture in Picture isn't available on this device.")
    }

    private func configureAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .moviePlayback, options: [])
        try? session.setActive(true)
    }

    // MARK: - AVPictureInPictureControllerDelegate

    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.unavailableMessage = nil
            self.isActive = true
        }
    }

    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isActive = true
        }
    }

    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        DispatchQueue.main.async {
            self.isActive = false
        }
    }

    func pictureInPictureController(
        _ pictureInPictureController: AVPictureInPictureController,
        failedToStartPictureInPictureWithError error: any Error
    ) {
        DispatchQueue.main.async {
            self.isActive = false
            self.unavailableMessage = Self.unsupportedFallbackMessage
        }
    }
}

/// Compact floating bar for a playing study video with Picture in Picture controls (`13:pip`).
struct VideoPiPBar: View {
    let playback: VideoPlayback
    let onTogglePlay: () -> Void
    let onTogglePiP: () -> Void
    let onStop: () -> Void
    @Environment(\.inkColors) private var colors

    var body: some View {
        VStack(spacing: Tokens.Spacing.s2) {
            HStack(spacing: Tokens.Spacing.s3) {
                InkIconButton(
                    playback.isPlaying ? Text("Pause video") : Text("Play video"),
                    systemImage: playback.isPlaying ? "pause.fill" : "play.fill",
                    action: onTogglePlay
                )
                .accessibilityIdentifier("video.playback.toggle")

                InkButton(variant: .secondary, action: onTogglePiP) {
                    Label(
                        playback.pip.isActive ? "Exit Picture in Picture" : "Picture in Picture",
                        systemImage: playback.pip.isActive ? "pip.exit" : "pip.enter"
                    )
                }
                .accessibilityIdentifier("video.pip.toggle")

                InkIconButton(Text("Close video"), systemImage: "xmark", action: onStop)
                    .accessibilityIdentifier("video.playback.stop")
            }
            .padding(.horizontal, Tokens.Spacing.s3)
            .padding(.vertical, Tokens.Spacing.s2)
            .background(
                Capsule(style: .continuous)
                    .fill(colors.surface)
                    .shadow(radius: 10, y: 3)
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(colors.outline, lineWidth: 1)
            )

            if let message = playback.pip.unavailableMessage {
                Text(verbatim: message)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .padding(.horizontal, Tokens.Spacing.s3)
                    .padding(.vertical, Tokens.Spacing.s1)
                    .background(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .fill(colors.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .stroke(colors.outline, lineWidth: 1)
                    )
                    .accessibilityIdentifier("video.pip.unsupported")
            }
        }
        .accessibilityIdentifier("video.pip.bar")
    }
}
