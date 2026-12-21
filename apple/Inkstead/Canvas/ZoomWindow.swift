// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// The zoom window (PEN-26): a strip at the bottom that shows a box of the page
/// magnified. Writing in the strip writes in the box; the box moves on when the
/// pen nears its end, and to the next line at the end of the page.
final class ZoomWindowView: UIView {
    private weak var pageView: InkPageView?

    /// The page rect shown, in page points.
    private(set) var sourceRect: CGRect = .zero
    private var boxOrigin: CGPoint = .zero

    private let imageLayer = CALayer()
    private let wetLayer = CAShapeLayer()
    /// The wet pencil's grain (pencil T3): the stroke's blocks, seen through `grainMask`.
    private let grainLayer = CALayer()
    private let grainMask = CAShapeLayer()
    private var grainTiles: [CALayer] = []
    private var grainStroke = -1
    private let guideLayer = CAShapeLayer()
    private var link: CADisplayLink?
    private var activeTouch: UITouch?
    private var startTime: TimeInterval = 0
    private let buttons = UIStackView()

    var onClose: (() -> Void)?

    private var magnification: CGFloat { CGFloat(max(2, CanvasSettings.shared.zoomMagnification)) }

    init(pageView: InkPageView) {
        self.pageView = pageView
        super.init(frame: .zero)
        isMultipleTouchEnabled = false
        backgroundColor = UIColor.secondarySystemBackground
        layer.borderColor = UIColor.separator.cgColor
        layer.borderWidth = 1
        imageLayer.contentsGravity = .resize
        imageLayer.backgroundColor = UIColor.white.cgColor // ink-content: the zoomed page is white paper under the ink
        imageLayer.actions = ["contents": NSNull(), "contentsRect": NSNull(), "frame": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer.addSublayer(imageLayer)
        wetLayer.actions = ["path": NSNull(), "transform": NSNull()]
        layer.addSublayer(wetLayer)
        grainLayer.actions = ["opacity": NSNull(), "sublayers": NSNull(), "frame": NSNull(), "bounds": NSNull(), "position": NSNull()]
        grainMask.actions = ["path": NSNull(), "frame": NSNull(), "bounds": NSNull(), "position": NSNull()]
        grainLayer.mask = grainMask
        layer.addSublayer(grainLayer)
        guideLayer.strokeColor = UIColor.systemTeal.withAlphaComponent(0.6).cgColor // ink-content: the writing guide drawn over the zoomed page
        guideLayer.lineWidth = 1
        guideLayer.lineDashPattern = [4, 4]
        guideLayer.fillColor = nil
        layer.addSublayer(guideLayer)

        buttons.axis = .vertical
        buttons.spacing = 4
        buttons.distribution = .fillEqually
        for (symbol, label, action) in [
            ("arrow.backward", CanvasL10n.tr("Move the box back"), #selector(back)),
            ("arrow.forward", CanvasL10n.tr("Move the box on"), #selector(forward)),
            // The next line starts on the right in Arabic, the side the box goes back to (Arabic audit).
            (AppSettings.shared.isRightToLeft ? "arrow.turn.down.right" : "arrow.turn.down.left", CanvasL10n.tr("Next line"), #selector(newLine)),
            ("xmark", CanvasL10n.tr("Close the zoom window"), #selector(close)),
        ] {
            let button = UIButton(type: .system) // ink-native: a UIKit button in the zoom window, which is UIKit with no SwiftUI there
            button.setImage(UIImage(systemName: symbol), for: .normal)
            button.accessibilityLabel = label
            button.addTarget(self, action: action, for: .touchUpInside)
            buttons.addArrangedSubview(button)
        }
        addSubview(buttons)
        accessibilityIdentifier = "canvas.zoomWindow"

        let link = CADisplayLink(target: self, selector: #selector(refresh))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func removeFromSuperview() {
        link?.invalidate()
        link = nil
        super.removeFromSuperview()
    }

    private var writingArea: CGRect {
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let side: CGFloat = 52
        return CGRect(x: rtl ? side : 0, y: 0, width: bounds.width - side, height: bounds.height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let area = writingArea
        let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
        buttons.frame = CGRect(x: rtl ? 4 : bounds.width - 48, y: 8, width: 44, height: bounds.height - 16)
        imageLayer.frame = area
        wetLayer.frame = area
        grainLayer.frame = area
        grainMask.frame = grainLayer.bounds
        guideLayer.frame = area
        let m = magnification
        sourceRect = CGRect(origin: boxOrigin, size: CGSize(width: area.width / m, height: area.height / m))
        // A line where the writing sits, a third from the bottom.
        let guide = CGMutablePath()
        guide.move(to: CGPoint(x: 0, y: area.height * 0.7))
        guide.addLine(to: CGPoint(x: area.width, y: area.height * 0.7))
        guideLayer.path = guide
        pageView?.zoomWindowChanged()
    }

    /// Puts the box's top left at a page point.
    func place(at point: CGPoint) {
        boxOrigin = point
        setNeedsLayout()
    }

    @objc private func refresh() {
        guard let pageView else { return }
        let (image, rect) = pageView.dryImage
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contents = image
        if rect.width > 0, rect.height > 0 {
            imageLayer.contentsRect = CGRect(
                x: (sourceRect.minX - rect.minX) / rect.width, y: (sourceRect.minY - rect.minY) / rect.height,
                width: sourceRect.width / rect.width, height: sourceRect.height / rect.height
            )
        }
        let wet = pageView.wetPath
        let m = magnification
        var t = CGAffineTransform(scaleX: m, y: m).translatedBy(x: -sourceRect.minX, y: -sourceRect.minY)
        let path = wet.path?.copy(using: &t)
        showGrain(wet.grain, stroke: wet.stroke, transform: t)
        if wet.grain.isEmpty {
            wetLayer.path = path
            wetLayer.fillColor = wet.color
            grainMask.path = nil
        } else {
            // The pencil: its grain through the stroke, as on the page.
            wetLayer.path = nil
            grainMask.path = path
            grainLayer.opacity = Float(wet.color?.alpha ?? 1)
        }
        CATransaction.commit()
    }

    /// Shows `tiles` (page rects and their grain) placed by `transform`, reusing the layers of the
    /// blocks this stroke already showed.
    private func showGrain(_ tiles: [(rect: CGRect, image: CGImage)], stroke: Int, transform: CGAffineTransform) {
        if stroke != grainStroke || tiles.count < grainTiles.count {
            for tile in grainTiles { tile.removeFromSuperlayer() }
            grainTiles = []
            grainStroke = stroke
        }
        for tile in tiles.dropFirst(grainTiles.count) {
            let l = CALayer()
            l.actions = ["frame": NSNull(), "bounds": NSNull(), "position": NSNull(), "contents": NSNull()]
            l.contents = tile.image
            l.magnificationFilter = .nearest
            l.minificationFilter = .nearest
            grainLayer.addSublayer(l)
            grainTiles.append(l)
        }
        for (l, tile) in zip(grainTiles, tiles) {
            l.frame = Self.tileFrame(tile.rect, transform: transform)
        }
    }

    /// Where a grain block's page rect sits in the window.
    static func tileFrame(_ rect: CGRect, transform: CGAffineTransform) -> CGRect {
        rect.applying(transform)
    }

    // MARK: Writing

    private func pagePoint(_ touch: UITouch) -> CGPoint {
        let p = touch.preciseLocation(in: self)
        let area = writingArea
        let m = magnification
        return CGPoint(x: sourceRect.minX + (p.x - area.minX) / m, y: sourceRect.minY + (p.y - area.minY) / m)
    }

    private func sample(_ touch: UITouch) -> InkSample {
        let p = pagePoint(touch)
        let isPencil = touch.type == .pencil
        let pressure: Float
        if isPencil {
            pressure = PenPressure.pencil(force: touch.force, maximum: touch.maximumPossibleForce)
        } else {
            pressure = touch.maximumPossibleForce > 0 ? Float(min(1, touch.force / touch.maximumPossibleForce)) : -1
        }
        return InkSample(
            x: Float(p.x), y: Float(p.y), pressure: pressure,
            altitude: isPencil ? Float(touch.altitudeAngle) : -1,
            azimuth: isPencil ? Float(touch.azimuthAngle(in: self)) : .nan,
            tMs: UInt32(min(max(0, touch.timestamp - startTime) * 1000, Double(UInt32.max)))
        )
    }

    private func accepts(_ touch: UITouch) -> Bool {
        guard writingArea.contains(touch.location(in: self)) else { return false }
        return touch.type == .pencil || (touch.type == .direct && PenInputSettings.fingerDraws)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first(where: accepts) else {
            super.touchesBegan(touches, with: event)
            return
        }
        activeTouch = touch
        startTime = touch.timestamp
        pageView?.externalBegin(sample(touch), pencil: touch.type == .pencil, glass: touch.location(in: nil))
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        let all = event?.coalescedTouches(for: touch) ?? [touch]
        pageView?.externalMove(all.map(sample), glass: touch.location(in: nil))
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        activeTouch = nil
        let last = pagePoint(touch)
        pageView?.externalMove([sample(touch)], glass: touch.location(in: nil))
        pageView?.externalEnd()
        advanceIfNeeded(after: last)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        activeTouch = nil
        pageView?.externalCancel()
    }

    /// Moves the box on once the pen has written past four fifths of it.
    private func advanceIfNeeded(after point: CGPoint) {
        guard CanvasSettings.shared.zoomAutoAdvance else { return }
        let rtl = AppSettings.shared.isRightToLeft
        let reached = rtl ? point.x < sourceRect.minX + sourceRect.width * 0.2 : point.x > sourceRect.minX + sourceRect.width * 0.8
        if reached { forward() }
    }

    @objc private func forward() {
        let rtl = AppSettings.shared.isRightToLeft
        var next = boxOrigin
        next.x += (rtl ? -1 : 1) * sourceRect.width * 0.6
        if let page = pageWidth, rtl ? next.x < 0 : next.x + sourceRect.width > page {
            newLine()
            return
        }
        place(at: next)
    }

    @objc private func back() {
        let rtl = AppSettings.shared.isRightToLeft
        place(at: CGPoint(x: boxOrigin.x - (rtl ? -1 : 1) * sourceRect.width * 0.6, y: boxOrigin.y))
    }

    @objc private func newLine() {
        let rtl = AppSettings.shared.isRightToLeft
        let margin: CGFloat = 40
        let x: CGFloat
        if let page = pageWidth {
            x = rtl ? page - margin - sourceRect.width : margin
        } else {
            x = boxOrigin.x
        }
        place(at: CGPoint(x: x, y: boxOrigin.y + sourceRect.height * 0.75))
    }

    @objc private func close() {
        onClose?()
    }

    /// The page width on paper; nil on a whiteboard.
    private var pageWidth: CGFloat? {
        guard let canvas = pageView?.canvas, !canvas.isWhiteboard else { return nil }
        return pageView?.bounds.width
    }
}
