// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// The layers' own animations, off: everything here follows the pen.
private let quiet: [String: CAAction] = [
    "path": NSNull(), "contents": NSNull(), "hidden": NSNull(), "opacity": NSNull(),
    "transform": NSNull(), "position": NSNull(), "bounds": NSNull(), "sublayers": NSNull(),
    "fillColor": NSNull(), "strokeColor": NSNull(), "lineWidth": NSNull(),
]

/// The stroke the pen is drawing (#190), in page points. The parts of it
/// that no longer change are pieces, each its own layer, drawn once; only
/// the live tail is replaced on each touch event. So the work per event
/// stays the same however long the stroke gets.
///
/// Pieces and tail overlap a little. They are filled in the stroke's color
/// without its alpha, and the alpha is the layer's opacity, applied to the
/// group, so the overlaps don't show.
///
/// The pencil (pencil T3) shows its grain while it is written: pieces and
/// tail are then the mask of the grain's blocks, each block made once as the
/// stroke reaches it, from the id the stroke keeps when it is committed.
final class WetInkLayer: CALayer {
    /// One copy of the stroke per transform: the stroke itself, or its
    /// mirror images.
    private var copies: [Copy] = []
    private var fill: CGColor = UIColor.black.cgColor // ink-content: black ink until the stroke hands its own color
    /// The pieces so far and the live tail, for the zoom window.
    private var piecePaths: [CGPath] = []
    private var livePath: CGPath?
    /// The pencil's grain seed; nil draws a plain fill.
    private var grainSeed: UInt32?
    /// The grain's blocks made so far, and the page rect (pt) they cover.
    private var grainBlocks = Set<GrainBlock>()
    private(set) var grainRect = CGRect.null
    /// The grain's blocks with their page rect (pt), in the order made, for the zoom window.
    private(set) var grainTiles: [(rect: CGRect, image: CGImage)] = []
    /// Counts the strokes begun, so the zoom window knows when its tiles are another stroke's.
    private(set) var generation = 0
    /// The box (pt) of the stroke so far, for the grain's size limit.
    private var strokeBox = CGRect.null

    private struct GrainBlock: Hashable {
        let x: Int
        let y: Int
    }

    private final class Copy {
        let layer = CALayer()
        /// The pieces and the live tail: drawn, or the grain's mask.
        let shapes = CALayer()
        let pieces = CALayer()
        let live = CAShapeLayer()
        /// The pencil's grain blocks, seen through `shapes`; nil for a plain fill.
        private(set) var grain: CALayer?

        init(transform: CGAffineTransform, fill: CGColor, grained: Bool) {
            grain = grained ? CALayer() : nil
            for sublayer in [layer, shapes, pieces, live] + (grain.map { [$0] } ?? []) {
                sublayer.anchorPoint = .zero
                sublayer.position = .zero
                sublayer.actions = quiet
            }
            layer.setAffineTransform(transform)
            live.fillColor = fill
            live.fillRule = .nonZero
            shapes.addSublayer(pieces)
            shapes.addSublayer(live)
            if let grain {
                grain.mask = shapes
                layer.addSublayer(grain)
            } else {
                layer.addSublayer(shapes)
            }
        }

        /// The stroke grew too wide for its grain: from now on a plain fill.
        func dropGrain() {
            guard let grain else { return }
            grain.mask = nil
            grain.removeFromSuperlayer()
            self.grain = nil
            layer.addSublayer(shapes)
        }

        /// The grain layer and its mask cover `rect` (pt), in page coordinates.
        func cover(_ rect: CGRect) {
            guard let grain else { return }
            for l in [grain, shapes] {
                l.bounds = rect
                l.position = rect.origin
            }
        }
    }

    override init() {
        super.init()
        anchorPoint = .zero
        position = .zero
        actions = quiet
        allowsGroupOpacity = true
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Starts a stroke in `color`, drawn once per transform; with `grainSeed`
    /// (the pencil) through the grain of the stroke with that seed.
    func begin(color: CGColor, transforms: [CGAffineTransform], grainSeed: UInt32? = nil) {
        clear()
        generation += 1
        fill = color.copy(alpha: 1) ?? color
        opacity = Float(color.alpha)
        self.grainSeed = grainSeed
        copies = transforms.map { Copy(transform: $0, fill: fill, grained: grainSeed != nil) }
        for copy in copies { addSublayer(copy.layer) }
    }

    /// Makes the grain's blocks that `rect` (pt) reaches and has not had yet.
    private func grow(to rect: CGRect) {
        guard let seed = grainSeed, !copies.isEmpty, !rect.isNull else { return }
        // Wider than the grain may get: a plain fill, as the kept stroke will be.
        strokeBox = strokeBox.union(rect)
        guard PencilGrain.grainFits(strokeBox) else {
            for copy in copies { copy.dropGrain() }
            grainSeed = nil
            grainTiles = []
            return
        }
        var grew = false
        for b in PencilGrain.blocks(covering: rect.insetBy(dx: -1, dy: -1)) {
            let key = GrainBlock(x: b.x, y: b.y)
            guard !grainBlocks.contains(key), let image = PencilGrain.block(seed: seed, x: b.x, y: b.y, color: fill)
            else { continue }
            grainBlocks.insert(key)
            let frame = PencilGrain.blockRect(x: b.x, y: b.y)
            grainTiles.append((frame, image))
            for copy in copies {
                let tile = CALayer()
                tile.actions = quiet
                tile.contents = image
                tile.magnificationFilter = .nearest
                tile.minificationFilter = .nearest
                tile.frame = frame
                copy.grain?.addSublayer(tile)
            }
            grainRect = grainRect.union(frame)
            grew = true
        }
        if grew {
            for copy in copies { copy.cover(grainRect) }
        }
    }

    /// The grain's blocks so far (for tests).
    var grainBlockCount: Int { grainBlocks.count }
    /// Whether the stroke is still drawn through its grain (for tests).
    var grained: Bool { grainSeed != nil }

    /// Takes what changed since the last touch event.
    func apply(_ update: WetInkUpdate) {
        guard !copies.isEmpty else { return }
        if update.restart { removePieces() }
        add(piece: update.piece)
        setLive(update.live)
    }

    /// Adds a piece that no longer changes.
    func add(piece outline: [Float]) {
        guard !copies.isEmpty, outline.count >= 6 else { return }
        let path = InkGeometry.path(outline: outline)
        piecePaths.append(path)
        grow(to: path.boundingBoxOfPath)
        for copy in copies {
            let piece = CAShapeLayer()
            piece.anchorPoint = .zero
            piece.position = .zero
            piece.actions = quiet
            piece.fillColor = fill
            piece.fillRule = .nonZero
            piece.path = path
            copy.pieces.addSublayer(piece)
        }
    }

    /// Replaces the live tail.
    func setLive(_ outline: [Float]) {
        setLive(path: outline.count >= 6 ? InkGeometry.path(outline: outline) : nil)
    }

    /// Replaces the live tail with a path of its own.
    func setLive(path: CGPath?) {
        livePath = path
        if let path { grow(to: path.boundingBoxOfPath) }
        for copy in copies { copy.live.path = path }
    }

    /// Hides the pieces, or shows them again: while the live tail is the
    /// whole stroke (straight to the ruler).
    var piecesHidden = false {
        didSet {
            guard piecesHidden != oldValue else { return }
            for copy in copies { copy.pieces.isHidden = piecesHidden }
        }
    }

    /// Drops the pieces, to draw them again.
    func removePieces() {
        piecePaths = []
        for copy in copies { copy.pieces.sublayers = nil }
    }

    /// Removes the stroke.
    func clear() {
        piecePaths = []
        livePath = nil
        grainSeed = nil
        grainBlocks = []
        grainTiles = []
        grainRect = .null
        strokeBox = .null
        piecesHidden = false
        for copy in copies { copy.layer.removeFromSuperlayer() }
        copies = []
    }

    var isEmpty: Bool { piecePaths.isEmpty && livePath == nil }

    /// The whole stroke as one path, for the zoom window.
    var path: CGPath? {
        guard !isEmpty else { return nil }
        let path = CGMutablePath()
        if !piecesHidden {
            for piece in piecePaths { path.addPath(piece) }
        }
        if let livePath { path.addPath(livePath) }
        return path
    }

    /// The stroke's color with its alpha, for the zoom window.
    var color: CGColor? {
        isEmpty ? nil : fill.copy(alpha: CGFloat(opacity))
    }
}

/// The precise eraser's trail (#190), in page points: finished runs keep
/// their layer and only the last run is redrawn on each touch event.
final class EraserTrailLayer: CALayer {
    /// Points per run.
    static let run = 64
    private var live = CAShapeLayer()
    private var points: [CGPoint] = []

    var lineWidth: CGFloat = 1 {
        didSet { sublayers?.forEach { ($0 as? CAShapeLayer)?.lineWidth = lineWidth } }
    }

    var strokeColor: CGColor? {
        didSet { sublayers?.forEach { ($0 as? CAShapeLayer)?.strokeColor = strokeColor } }
    }

    override init() {
        super.init()
        anchorPoint = .zero
        position = .zero
        actions = quiet
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    required init?(coder: NSCoder) { fatalError() }

    private func makeRun() -> CAShapeLayer {
        let run = CAShapeLayer()
        run.anchorPoint = .zero
        run.position = .zero
        run.actions = quiet
        run.fillColor = nil
        run.lineCap = .round
        run.lineJoin = .round
        run.lineWidth = lineWidth
        run.strokeColor = strokeColor
        addSublayer(run)
        return run
    }

    /// Adds the eraser's newest positions.
    func add(_ new: [CGPoint]) {
        guard !new.isEmpty else { return }
        if live.superlayer == nil { live = makeRun() }
        for point in new {
            if points.count >= Self.run, let last = points.last {
                // This run is finished: it keeps its layer.
                live = makeRun()
                points = [last]
            }
            points.append(point)
        }
        let path = CGMutablePath()
        if points.count == 1 {
            path.move(to: points[0])
            path.addLine(to: points[0])
        } else {
            path.addLines(between: points)
        }
        live.path = path
    }

    func clear() {
        sublayers = nil
        points = []
    }
}
