// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import UIKit

// Videos on the page (PAG-27, flow 2 `Video on the page`, `Video playing, ink linked`). The canvas API
// hands them over as objects of an unknown kind with their JSON: the file and its first image in the
// notebook's assets, and the length. The frame shows the first image, a play button and the length;
// a tap plays it in place (VideoPlayback.swift). Videos never play by themselves (UI-23).

/// What the app needs to know about a video, read from its JSON.
struct PageVideo: Equatable {
    /// The largest video copied into a notebook: 500 MB (the core's `objects::video::MAX_BYTES`).
    static let maxBytes: Int64 = 500 * 1024 * 1024
    /// The width of a new frame, pt (the core's).
    static let width: CGFloat = 320

    var src: String
    var poster: String?
    var duration: Double
    var title: String

    init?(_ object: InkObject) {
        guard object.kind == .unknown, object.string("type") == "video" else { return nil }
        src = object.string("src") ?? ""
        poster = object.string("poster").flatMap { $0.isEmpty ? nil : $0 }
        duration = max(0, object.number("duration") ?? 0)
        title = object.string("title") ?? ""
    }

    /// `0:07`, `12:14`, `1:02:03`: the core's `duration_label`.
    static func label(_ seconds: Double) -> String {
        let total = seconds.isFinite ? Int(max(0, seconds).rounded()) : 0
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// A new frame for a video of `size` pixels: 320 pt wide, the video's shape (16:9 when unknown).
    static func frameSize(for size: CGSize) -> CGSize {
        let ratio = size.width > 0 && size.height > 0 ? size.height / size.width : 9.0 / 16.0
        return CGSize(width: width, height: min(max(width * ratio, 40), 4 * width))
    }

    /// "Video, 12:14, Lecture 4" for VoiceOver.
    var accessibilityLabel: String {
        let length = Self.label(duration)
        return title.isEmpty ? CanvasL10n.format("Video, %@", length) : CanvasL10n.format("Video, %@, %@", length, title)
    }
}

extension InkObject {
    var isVideo: Bool { kind == .unknown && string("type") == "video" }
}

extension CanvasRenderer {
    /// Draws a video frame; false for other unknown objects. The context is already turned with
    /// the object. A video playing in place is drawn by its player over this.
    static func drawVideoObject(_ object: InkObject, in ctx: CGContext, context: CanvasRenderContext) -> Bool {
        guard let video = PageVideo(object) else { return false }
        let rect = object.rect
        ctx.saveGState()
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 6, cornerHeight: 6, transform: nil))
        ctx.clip()
        ctx.setFillColor(cgColor("#1A1A1AFF"))
        ctx.fill(rect)
        if let poster = video.poster, let image = ObjectImageCache.shared.image(atPath: context.assetPath(poster)) {
            drawImage(image, crop: nil, in: rect, ctx: ctx)
        }
        ctx.restoreGState()
        // The play button in the middle.
        let side = min(56, min(rect.width, rect.height) * 0.4)
        let circle = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        ctx.setFillColor(cgColor("#000000A0"))
        ctx.fillEllipse(in: circle)
        let play = CGMutablePath()
        play.move(to: CGPoint(x: circle.minX + side * 0.4, y: circle.minY + side * 0.3))
        play.addLine(to: CGPoint(x: circle.minX + side * 0.72, y: circle.midY))
        play.addLine(to: CGPoint(x: circle.minX + side * 0.4, y: circle.maxY - side * 0.3))
        play.closeSubpath()
        ctx.addPath(play)
        ctx.setFillColor(cgColor("#FFFFFFFF"))
        ctx.fillPath()
        // The length, bottom right.
        let label = PageVideo.label(video.duration) as NSString
        let attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: UIColor(cgColor: cgColor("#FFFFFFFF")),
        ]
        let size = label.size(withAttributes: attributes)
        let chip = CGRect(x: rect.maxX - size.width - 14, y: rect.maxY - size.height - 10, width: size.width + 8, height: size.height + 4)
        ctx.addPath(CGPath(roundedRect: chip, cornerWidth: 4, cornerHeight: 4, transform: nil))
        ctx.setFillColor(cgColor("#000000A0"))
        ctx.fillPath()
        UIGraphicsPushContext(ctx)
        label.draw(at: CGPoint(x: chip.minX + 4, y: chip.minY + 2), withAttributes: attributes)
        UIGraphicsPopContext()
        return true
    }
}
