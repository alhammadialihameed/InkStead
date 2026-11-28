// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit

// A small writing area that keeps its strokes in memory only: the scratch
// area under a card (LRN-05), "Write answer" in the card panel (LRN-06)
// and written quiz answers (LRN-08). Strokes get their outline from the
// core, so they look exactly like ink in a notebook.

@MainActor
@Observable
final class ScratchModel {
    private(set) var strokes: [WrittenStroke] = []
    private(set) var outlines: [[Float]] = []
    private(set) var revision = 0
    let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.6)

    func add(_ points: [InkSample], outline: [Float]) {
        guard !points.isEmpty, outline.count >= 6 else { return }
        strokes.append(WrittenStroke(style: style, points: points))
        outlines.append(outline)
        revision += 1
    }

    func clear() {
        strokes = []
        outlines = []
        revision += 1
    }

    var isEmpty: Bool { strokes.isEmpty }
}

struct ScratchPad: UIViewRepresentable {
    let model: ScratchModel
    let library: LibraryBackend
    /// Passed so SwiftUI updates the view when strokes change.
    let revision: Int
    var lined = true
    let ink: UIColor
    let line: UIColor
    /// What VoiceOver calls the area; the scratch area's name when nil.
    var spokenName: String?

    func makeUIView(context: Context) -> ScratchPadView {
        let view = ScratchPadView()
        view.model = model
        view.library = library
        return view
    }

    func updateUIView(_ view: ScratchPadView, context: Context) {
        view.model = model
        view.library = library
        view.lined = lined
        view.ink = ink
        view.line = line
        view.accessibilityLabel = spokenName ?? SL.tr("Scratch area, not saved")
        view.setNeedsDisplay()
    }
}

final class ScratchPadView: UIView {
    weak var model: ScratchModel?
    var library: LibraryBackend?
    var lined = true
    var ink = UIColor.label
    var line = UIColor.separator

    private var samples: [InkSample] = []
    private var start: TimeInterval = 0
    private let wet = CAShapeLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        isOpaque = false
        backgroundColor = .clear
        contentMode = .redraw
        isMultipleTouchEnabled = false
        wet.fillColor = nil
        wet.lineWidth = 1.8
        wet.lineCap = .round
        wet.lineJoin = .round
        layer.addSublayer(wet)
        isAccessibilityElement = true
        accessibilityLabel = SL.tr("Scratch area, not saved")
        accessibilityTraits = .allowsDirectInteraction
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        wet.frame = bounds
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        if lined {
            ctx.setStrokeColor(line.cgColor)
            ctx.setLineWidth(0.5)
            var y: CGFloat = 36
            while y < bounds.height {
                ctx.move(to: CGPoint(x: 0, y: y))
                ctx.addLine(to: CGPoint(x: bounds.width, y: y))
                y += 36
            }
            ctx.strokePath()
        }
        guard let model else { return }
        ctx.setFillColor(ink.cgColor)
        for outline in model.outlines {
            ctx.addPath(InkGeometry.path(outline: outline))
            ctx.fillPath(using: .winding)
        }
    }

    private func sample(_ touch: UITouch) -> InkSample {
        let p = touch.preciseLocation(in: self)
        let isPencil = touch.type == .pencil
        var pressure: Float = -1
        if touch.maximumPossibleForce > 0, touch.force > 0 {
            let ratio = touch.force / touch.maximumPossibleForce
            pressure = isPencil
                ? PenPressure.pencil(force: touch.force, maximum: touch.maximumPossibleForce)
                : Float(min(1, ratio))
        }
        let elapsed = max(0, touch.timestamp - start)
        return InkSample(
            x: Float(p.x), y: Float(p.y), pressure: pressure,
            altitude: isPencil ? Float(touch.altitudeAngle) : -1,
            azimuth: isPencil ? Float(touch.azimuthAngle(in: self)) : .nan,
            tMs: UInt32(min(elapsed * 1000, Double(UInt32.max)))
        )
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        start = touch.timestamp
        samples = [sample(touch)]
        wet.strokeColor = ink.cgColor
        updateWet()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        for t in event?.coalescedTouches(for: touch) ?? [touch] {
            samples.append(sample(t))
        }
        updateWet()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = touches.first { samples.append(sample(touch)) }
        commit()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        samples = []
        wet.path = nil
    }

    private func updateWet() {
        let path = UIBezierPath()
        for (i, s) in samples.enumerated() {
            if i == 0 { path.move(to: s.point) } else { path.addLine(to: s.point) }
        }
        wet.path = path.cgPath
    }

    private func commit() {
        defer {
            samples = []
            wet.path = nil
        }
        guard let model, let library, !samples.isEmpty else { return }
        let outline = library.strokeOutline(style: model.style, points: samples)
        MainActor.assumeIsolated { model.add(samples, outline: outline) }
        setNeedsDisplay()
    }
}
