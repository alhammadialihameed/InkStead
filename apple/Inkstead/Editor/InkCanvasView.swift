// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

/// What the canvas asks of the editor. The editor model implements it and
/// talks to the core; the canvas only captures input and draws.
protocol InkCanvasDelegate: AnyObject {
    var activeTool: EditorTool { get }
    var activeStyle: InkStyle { get }
    var eraserRadius: Float { get }
    var eraserMode: EraserMode { get }
    var fingerDraws: Bool { get }

    func canvasOutline(style: InkStyle, points: [InkSample]) -> [Float]
    func canvasCommitStroke(style: InkStyle, points: [InkSample]) -> InkStroke?
    func canvasErase(path: [InkSample], radius: Float, partial: Bool) -> InkPageChange
    func canvasLasso(polygon: [Float]) -> [String]
    func canvasTransform(ids: [String], by transform: CGAffineTransform) -> InkPageChange
    func canvasSelectionChanged(_ ids: [String], bounds: CGRect?)
    func canvasDidSeePencil()
    func canvasUndo()
    func canvasRedo()
    func canvasPencilTap()
    func canvasPencilSqueeze()
}

/// Colors the canvas draws with, from the tokens of the current theme.
struct CanvasAppearance: Equatable {
    var page: UIColor
    var templateLine: UIColor
    var lasso: UIColor
    var surface: UIColor

    /// By color value: UIColor's own equality is false for equal colors made
    /// from SwiftUI colors.
    static func == (a: CanvasAppearance, b: CanvasAppearance) -> Bool {
        a.page.inkHex == b.page.inkHex && a.templateLine.inkHex == b.templateLine.inkHex
            && a.lasso.inkHex == b.lasso.inkHex && a.surface.inkHex == b.surface.inkHex
    }
}

/// The notebook page: a zoomable scroll view with the page in it. Apple Pencil
/// draws; fingers scroll, zoom, and tap with two or three fingers for undo and
/// redo (PEN-04, PEN-05). Until a pencil has been seen, one finger draws too.
///
/// Rendering uses Core Graphics and Core Animation: committed strokes live in
/// one bitmap ("dry" layer) that is extended stroke by stroke, and the stroke in
/// progress is a shape layer above it ("wet" layer), rebuilt from the core's
/// outline on every input event.
final class InkCanvasView: UIView, UIScrollViewDelegate, UIPencilInteractionDelegate {
    weak var delegate: InkCanvasDelegate?

    let scrollView = InkScrollView()
    let pageView = InkPageView()

    private var pageSize = Units.a4
    private var didFitInitially = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        scrollView.delegate = self
        scrollView.delaysContentTouches = false
        scrollView.canCancelContentTouches = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.bouncesZoom = true
        let directOnly = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        scrollView.panGestureRecognizer.allowedTouchTypes = directOnly
        scrollView.pinchGestureRecognizer?.allowedTouchTypes = directOnly
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(scrollView)

        pageView.canvas = self
        scrollView.pageView = pageView
        pageView.frame = CGRect(origin: .zero, size: pageSize)
        scrollView.addSubview(pageView)
        scrollView.contentSize = pageSize

        let undoTap = UITapGestureRecognizer(target: self, action: #selector(twoFingerTap))
        undoTap.numberOfTouchesRequired = 2
        undoTap.allowedTouchTypes = directOnly
        scrollView.addGestureRecognizer(undoTap)
        let redoTap = UITapGestureRecognizer(target: self, action: #selector(threeFingerTap))
        redoTap.numberOfTouchesRequired = 3
        redoTap.allowedTouchTypes = directOnly
        scrollView.addGestureRecognizer(redoTap)
        let resetZoom = UITapGestureRecognizer(target: self, action: #selector(twoFingerDoubleTap))
        resetZoom.numberOfTouchesRequired = 2
        resetZoom.numberOfTapsRequired = 2
        resetZoom.allowedTouchTypes = directOnly
        scrollView.addGestureRecognizer(resetZoom)
        undoTap.require(toFail: resetZoom)

        let pencil = UIPencilInteraction()
        pencil.delegate = self
        addInteraction(pencil)

        updateFingerMode()
    }

    // MARK: - Content

    func show(page: InkPageInfo, strokes: [InkStroke], appearance: CanvasAppearance) {
        let sizeChanged = page.size != pageSize
        pageSize = page.size.width > 0 && page.size.height > 0 ? page.size : Units.a4
        backgroundColor = appearance.surface
        scrollView.backgroundColor = appearance.surface
        if sizeChanged {
            // Bounds, not frame: the page view carries the zoom transform.
            pageView.bounds = CGRect(origin: .zero, size: pageSize)
            scrollView.contentSize = pageView.frame.size
            didFitInitially = false
        }
        pageView.load(template: page.template, size: pageSize, strokes: strokes, appearance: appearance)
        setNeedsLayout()
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: -scrollView.contentInset.top), animated: false)
    }

    func apply(_ change: InkPageChange) {
        pageView.apply(change)
    }

    func clearSelection() {
        pageView.clearSelection(notify: true)
    }

    func updateAppearance(_ appearance: CanvasAppearance) {
        backgroundColor = appearance.surface
        scrollView.backgroundColor = appearance.surface
        pageView.updateAppearance(appearance)
    }

    /// Pen-only versus finger drawing: in finger drawing one finger draws, so
    /// scrolling takes two.
    func updateFingerMode() {
        scrollView.panGestureRecognizer.minimumNumberOfTouches = (delegate?.fingerDraws ?? false) ? 2 : 1
    }

    var strokeCount: Int { pageView.strokeCount }

    // MARK: - Layout and zoom

    private var fitWidthScale: CGFloat {
        let margin = bounds.width > 700 ? Tokens.Spacing.s8 : Tokens.Spacing.s3
        return max(0.1, (bounds.width - 2 * margin) / pageSize.width)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        let fit = fitWidthScale
        let wasAtFit = abs(scrollView.zoomScale - scrollView.minimumZoomScale * 2) < 0.001 || !didFitInitially
        scrollView.minimumZoomScale = fit * 0.5
        scrollView.maximumZoomScale = fit * 6
        let firstFit = !didFitInitially
        if wasAtFit {
            scrollView.zoomScale = fit
            didFitInitially = true
            pageView.updateResolution(zoom: fit)
        }
        centerPage()
        if firstFit {
            scrollView.contentOffset = CGPoint(x: -scrollView.contentInset.left, y: -scrollView.contentInset.top)
        }
    }

    private func centerPage() {
        let content = CGSize(width: pageSize.width * scrollView.zoomScale, height: pageSize.height * scrollView.zoomScale)
        let horizontal = max(0, (scrollView.bounds.width - content.width) / 2)
        let vertical = max(Tokens.Spacing.s4, (scrollView.bounds.height - content.height) / 2)
        // Room at the bottom so the last lines can be scrolled above the tool tray.
        scrollView.contentInset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical + 120, right: horizontal)
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        pageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerPage()
        pageView.zoomDidChange(scrollView.zoomScale)
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        pageView.updateResolution(zoom: scale)
    }

    func zoomToFitWidth() {
        scrollView.setZoomScale(fitWidthScale, animated: true)
    }

    // MARK: - Gestures

    @objc private func twoFingerTap() {
        delegate?.canvasUndo()
    }

    @objc private func threeFingerTap() {
        delegate?.canvasRedo()
    }

    @objc private func twoFingerDoubleTap() {
        zoomToFitWidth()
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        // A double tap while the pen is touching the screen is an accident (PEN-06).
        guard !pageView.isPenDown else { return }
        delegate?.canvasPencilTap()
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        guard squeeze.phase == .ended, !pageView.isPenDown else { return }
        delegate?.canvasPencilSqueeze()
    }
}

/// The page itself, in page points. Its bounds are the page size, so touch
/// locations are page coordinates whatever the zoom.
final class InkPageView: UIView {
    weak var canvas: InkCanvasView?

    private var delegate: InkCanvasDelegate? { canvas?.delegate }

    // Layers, bottom to top.
    private let dryLayer = CALayer()
    private let selectionContentLayer = CALayer()
    private let trailLayer = CAShapeLayer()
    private let wetLayer = CAShapeLayer()
    private let lassoLayer = CAShapeLayer()
    private let selectionBoxLayer = CAShapeLayer()
    private let cursorLayer = CAShapeLayer()

    // Content.
    private var template = "blank"
    private var appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)
    private var order: [String] = []
    private var strokes: [String: InkStroke] = [:]
    private var hiddenIDs: Set<String> = []

    // The dry bitmap.
    private var dryContext: CGContext?
    private var renderScale: CGFloat = 2
    private var zoom: CGFloat = 1

    // Input.
    private var activeTouch: UITouch?
    private var startTime: TimeInterval = 0
    private var samples: [InkSample] = []
    private var strokeStyle = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4)
    private var gesture: Gesture = .none
    private var erasedPreview: Set<String> = []
    private var lastPencilUp: TimeInterval = 0
    private var palmTouches: Set<ObjectIdentifier> = []

    // Selection.
    private var selection: [String] = []
    private var selectionBounds: CGRect = .null
    private var selectionTransform: CGAffineTransform = .identity
    private var dragStart: CGPoint = .zero
    private var scaleAnchor: CGPoint = .zero

    private enum Gesture {
        case none, ink, erase, lasso, move, scale
    }

    var isPenDown: Bool { activeTouch != nil }
    var strokeCount: Int { order.count }

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        // Multiple touches, so a resting palm never blocks the pencil (PEN-04).
        isMultipleTouchEnabled = true
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.08
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 4)

        for sublayer in [dryLayer, selectionContentLayer, trailLayer, wetLayer, lassoLayer, selectionBoxLayer, cursorLayer] {
            sublayer.anchorPoint = .zero
            sublayer.position = .zero
            sublayer.actions = ["contents": NSNull(), "path": NSNull(), "transform": NSNull(),
                                "position": NSNull(), "bounds": NSNull(), "hidden": NSNull()]
            layer.addSublayer(sublayer)
        }
        dryLayer.contentsGravity = .resize
        wetLayer.fillRule = .nonZero
        trailLayer.fillColor = nil
        trailLayer.lineCap = .round
        trailLayer.lineJoin = .round
        lassoLayer.fillColor = nil
        lassoLayer.lineWidth = 1.5
        lassoLayer.lineDashPattern = [6, 5]
        selectionBoxLayer.lineWidth = 1.5
        cursorLayer.fillColor = nil
        cursorLayer.lineWidth = 1

        isAccessibilityElement = true
        accessibilityIdentifier = "editor.canvas"
        accessibilityLabel = L10n.tr("Page")
        accessibilityTraits = .allowsDirectInteraction
        updateAccessibility()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutLayers()
    }

    private func layoutLayers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sublayer in [dryLayer, trailLayer, wetLayer, lassoLayer, selectionBoxLayer, cursorLayer] {
            sublayer.bounds = bounds
        }
        layer.shadowPath = UIBezierPath(rect: bounds).cgPath
        CATransaction.commit()
    }

    // MARK: Content

    func load(template: String, size: CGSize, strokes list: [InkStroke], appearance: CanvasAppearance) {
        cancelInput()
        clearSelection(notify: true)
        self.template = template
        self.appearance = appearance
        backgroundColor = appearance.page
        order = list.map(\.id)
        strokes = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        hiddenIDs = []
        applyLayerColors()
        layoutLayers()
        renderAll()
        updateAccessibility()
    }

    func updateAppearance(_ appearance: CanvasAppearance) {
        guard appearance != self.appearance else { return }
        self.appearance = appearance
        backgroundColor = appearance.page
        applyLayerColors()
        renderAll()
    }

    private func applyLayerColors() {
        lassoLayer.strokeColor = appearance.lasso.cgColor
        selectionBoxLayer.strokeColor = appearance.lasso.cgColor
        selectionBoxLayer.fillColor = appearance.lasso.withAlphaComponent(0.06).cgColor
        cursorLayer.strokeColor = appearance.lasso.cgColor
        trailLayer.strokeColor = appearance.page.cgColor
    }

    func apply(_ change: InkPageChange) {
        guard !change.isEmpty else { return }
        let removed = Set(change.removed)
        let onlyAdds = removed.isEmpty
        if !removed.isEmpty {
            order.removeAll { removed.contains($0) }
            for id in removed { strokes[id] = nil }
        }
        for stroke in change.added {
            if strokes[stroke.id] == nil { order.append(stroke.id) }
            strokes[stroke.id] = stroke
        }
        // A selection whose strokes changed no longer matches; the editor
        // reselects after its own transforms.
        if !selection.isEmpty, selection.contains(where: { removed.contains($0) }) {
            clearSelection(notify: true)
        }
        if onlyAdds, change.added.allSatisfy({ $0.style.tool != .highlighter }), dryContext != nil {
            for stroke in change.added { drawStroke(stroke, in: dryContext!) }
            commitDryImage()
        } else {
            renderAll()
        }
        updateAccessibility()
    }

    private func updateAccessibility() {
        accessibilityValue = order.count == 1 ? "1 stroke" : "\(order.count) strokes"
    }

    // MARK: Rendering

    /// The bitmap scale for a zoom level, capped so the bitmap stays under
    /// about 4096 pixels on its long side.
    private func scale(forZoom zoom: CGFloat) -> CGFloat {
        let screen = max(traitCollection.displayScale, 1)
        let longSide = max(bounds.width, bounds.height, 1)
        return min(screen * max(zoom, 0.25), 4096 / longSide)
    }

    func zoomDidChange(_ zoom: CGFloat) {
        self.zoom = zoom
        let lineWidth = 1.5 / max(zoom, 0.01)
        lassoLayer.lineWidth = lineWidth
        selectionBoxLayer.lineWidth = lineWidth
        cursorLayer.lineWidth = 1 / max(zoom, 0.01)
    }

    func updateResolution(zoom: CGFloat) {
        zoomDidChange(zoom)
        let wanted = scale(forZoom: zoom)
        if dryContext == nil || abs(wanted - renderScale) / renderScale > 0.1 {
            renderScale = wanted
            renderAll()
        }
        if !selection.isEmpty { renderSelectionContent() }
        updateSelectionBox()
    }

    private func makeContext(size: CGSize, scale: CGFloat, opaque: Bool) -> CGContext? {
        let width = max(1, Int((size.width * scale).rounded(.up)))
        let height = max(1, Int((size.height * scale).rounded(.up)))
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        // Page coordinates have y down, like UIKit.
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: scale, y: -scale)
        ctx.setShouldAntialias(true)
        ctx.interpolationQuality = .high
        return ctx
    }

    /// Redraws page, template and every visible stroke: highlighters first, so
    /// they sit under the ink (PEN-07).
    private func renderAll() {
        let size = bounds.size
        guard size.width > 0, size.height > 0, let ctx = makeContext(size: size, scale: renderScale, opaque: true) else { return }
        ctx.setFillColor(appearance.page.cgColor)
        ctx.fill(CGRect(origin: .zero, size: size))
        PaperTemplate.draw(template, in: ctx, size: size, line: appearance.templateLine.cgColor)
        let visible = order.compactMap { id in hiddenIDs.contains(id) ? nil : strokes[id] }
        for stroke in visible where stroke.style.tool == .highlighter { drawStroke(stroke, in: ctx) }
        for stroke in visible where stroke.style.tool != .highlighter { drawStroke(stroke, in: ctx) }
        dryContext = ctx
        commitDryImage()
    }

    private func commitDryImage() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dryLayer.contents = dryContext?.makeImage()
        CATransaction.commit()
    }

    private func drawStroke(_ stroke: InkStroke, in ctx: CGContext) {
        guard stroke.outline.count >= 6 else { return }
        ctx.addPath(InkGeometry.path(outline: stroke.outline))
        ctx.setFillColor(fillColor(stroke.style, opacity: stroke.opacity))
        ctx.fillPath(using: .winding)
    }

    private func fillColor(_ style: InkStyle, opacity: Float) -> CGColor {
        let color = InkColor(hex: style.color) ?? InkColor(red: 0, green: 0, blue: 0)
        return CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha * Double(opacity))
    }

    private func setHidden(_ ids: Set<String>) {
        guard ids != hiddenIDs else { return }
        hiddenIDs = ids
        renderAll()
    }

    // MARK: Touches

    /// Touches at least this wide (major radius, points) are a palm. Fingertips
    /// are usually 10 to 25 pt; the simulator's synthesized touches are about 32.
    private static let palmRadius: CGFloat = 40

    private func accepts(_ touch: UITouch) -> Bool {
        switch touch.type {
        case .pencil:
            return true
        case .direct:
            // Palm: large touches never draw (PEN-04). Fingers also wait out the
            // 300 ms after the pencil lifts.
            guard delegate?.fingerDraws == true, touch.majorRadius < Self.palmRadius else { return false }
            return touch.timestamp - lastPencilUp > 0.3
        default:
            return false
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for touch in touches where touch.type == .direct && touch.majorRadius >= Self.palmRadius {
            palmTouches.insert(ObjectIdentifier(touch))
        }
        guard activeTouch == nil, let touch = touches.first(where: { self.accepts($0) }), let delegate else {
            super.touchesBegan(touches, with: event)
            return
        }
        if touch.type == .pencil {
            delegate.canvasDidSeePencil()
            // The pen wins over a scroll that just started (PEN-04).
            if let pan = canvas?.scrollView.panGestureRecognizer, pan.state == .began || pan.state == .changed {
                pan.isEnabled = false
                pan.isEnabled = true
            }
        }
        activeTouch = touch
        startTime = touch.timestamp
        samples = []
        appendSamples(for: touch, event: event)
        let location = touch.preciseLocation(in: self)

        switch delegate.activeTool {
        case .pen:
            gesture = .ink
            strokeStyle = delegate.activeStyle
            let opacity = StubGeometry.opacity(for: strokeStyle.tool)
            wetLayer.fillColor = fillColor(strokeStyle, opacity: opacity)
            updateWet(predicted: [])
        case .eraser:
            gesture = .erase
            erasedPreview = []
            trailLayer.lineWidth = CGFloat(delegate.eraserRadius) * 2
            updateErase(at: location)
        case .lasso:
            if !selection.isEmpty, let handle = cornerHandle(at: location) {
                gesture = .scale
                scaleAnchor = handle
                dragStart = location
            } else if !selection.isEmpty, selectionBounds.applying(selectionTransform).insetBy(dx: -8, dy: -8).contains(location) {
                gesture = .move
                dragStart = location
            } else {
                clearSelection(notify: true)
                gesture = .lasso
                updateLasso()
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesMoved(touches, with: event)
            return
        }
        appendSamples(for: touch, event: event)
        let location = touch.preciseLocation(in: self)
        switch gesture {
        case .ink:
            let predicted = (event?.predictedTouches(for: touch) ?? []).map { self.sample($0) }
            updateWet(predicted: predicted)
        case .erase:
            updateErase(at: location)
        case .lasso:
            updateLasso()
        case .move:
            let dx = location.x - dragStart.x, dy = location.y - dragStart.y
            setSelectionTransform(CGAffineTransform(translationX: dx, y: dy))
        case .scale:
            let start = hypot(dragStart.x - scaleAnchor.x, dragStart.y - scaleAnchor.y)
            let now = hypot(location.x - scaleAnchor.x, location.y - scaleAnchor.y)
            let s = max(0.1, min(10, now / max(start, 1)))
            let t = CGAffineTransform(translationX: -scaleAnchor.x, y: -scaleAnchor.y)
                .concatenating(CGAffineTransform(scaleX: s, y: s))
                .concatenating(CGAffineTransform(translationX: scaleAnchor.x, y: scaleAnchor.y))
            setSelectionTransform(t)
        case .none:
            break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        forgetPalms(touches)
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesEnded(touches, with: event)
            return
        }
        appendSamples(for: touch, event: event)
        if touch.type == .pencil { lastPencilUp = touch.timestamp }
        finishGesture()
        activeTouch = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        forgetPalms(touches)
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesCancelled(touches, with: event)
            return
        }
        cancelInput()
    }

    private func forgetPalms(_ touches: Set<UITouch>) {
        for touch in touches { palmTouches.remove(ObjectIdentifier(touch)) }
    }

    /// Whether finger scrolling should wait: the pen is down or just lifted, or
    /// a palm rests on the page.
    var blocksFingerScrolling: Bool {
        activeTouch?.type == .pencil || CACurrentMediaTime() - lastPencilUp < 0.3 || !palmTouches.isEmpty
    }

    private func cancelInput() {
        activeTouch = nil
        samples = []
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = nil
        trailLayer.path = nil
        lassoLayer.path = nil
        cursorLayer.path = nil
        CATransaction.commit()
        if gesture == .erase, !erasedPreview.isEmpty {
            erasedPreview = []
            setHidden(Set(selection))
        }
        if gesture == .move || gesture == .scale {
            setSelectionTransform(.identity)
        }
        gesture = .none
    }

    private func sample(_ touch: UITouch) -> InkSample {
        let p = touch.preciseLocation(in: self)
        // Values a touch can't measure go to the core as unknown: pressure and
        // altitude -1, azimuth NaN.
        let pressure: Float
        if touch.type == .pencil, touch.maximumPossibleForce > 0 {
            // A gentle curve: light writing still gives a visible line.
            pressure = Float(min(1, pow(touch.force / touch.maximumPossibleForce, 0.7)))
        } else if touch.force > 0, touch.maximumPossibleForce > 0 {
            pressure = Float(min(1, touch.force / touch.maximumPossibleForce))
        } else {
            pressure = -1
        }
        let isPencil = touch.type == .pencil
        let elapsed = max(0, touch.timestamp - startTime)
        return InkSample(
            x: Float(p.x), y: Float(p.y),
            pressure: pressure,
            altitude: isPencil ? Float(touch.altitudeAngle) : -1,
            azimuth: isPencil ? Float(touch.azimuthAngle(in: self)) : .nan,
            tMs: UInt32(min(elapsed * 1000, Double(UInt32.max)))
        )
    }

    /// Every sample the system collected since the last event, not just the last one (PEN-01).
    private func appendSamples(for touch: UITouch, event: UIEvent?) {
        let coalesced = event?.coalescedTouches(for: touch) ?? [touch]
        for t in coalesced.isEmpty ? [touch] : coalesced {
            let s = sample(t)
            if let last = samples.last, last.x == s.x, last.y == s.y, last.tMs == s.tMs { continue }
            samples.append(s)
        }
    }

    // MARK: Ink

    private func updateWet(predicted: [InkSample]) {
        guard let delegate else { return }
        let outline = delegate.canvasOutline(style: strokeStyle, points: samples + predicted)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = outline.count >= 6 ? InkGeometry.path(outline: outline) : nil
        CATransaction.commit()
    }

    private func finishGesture() {
        guard let delegate else { return cancelInput() }
        let points = samples
        switch gesture {
        case .ink:
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let stroke = delegate.canvasCommitStroke(style: strokeStyle, points: points) {
                apply(InkPageChange(added: [stroke], removed: []))
            }
            // Cleared in the same transaction as the dry image update, so the
            // stroke never blinks.
            wetLayer.path = nil
            CATransaction.commit()
        case .erase:
            let partial = delegate.eraserMode == .precise
            let change = delegate.canvasErase(path: points, radius: delegate.eraserRadius, partial: partial)
            erasedPreview = []
            hiddenIDs = Set(selection)
            apply(change)
            if change.isEmpty { renderAll() }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            trailLayer.path = nil
            cursorLayer.path = nil
            CATransaction.commit()
        case .lasso:
            let polygon = InkGeometry.flatten(points.map(\.point))
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            lassoLayer.path = nil
            CATransaction.commit()
            if points.count >= 3 {
                let ids = delegate.canvasLasso(polygon: polygon)
                if !ids.isEmpty { select(ids) }
            }
        case .move, .scale:
            let t = selectionTransform
            let ids = selection
            if !t.isIdentity, !ids.isEmpty {
                let change = delegate.canvasTransform(ids: ids, by: t)
                selection = []  // keep apply() from clearing and notifying
                apply(change)
                let kept = Set(change.added.map(\.id))
                let next = kept.isEmpty ? ids : change.added.map(\.id).filter { kept.contains($0) }
                selectionTransform = .identity
                select(next)
            } else {
                setSelectionTransform(.identity)
            }
        case .none:
            break
        }
        samples = []
        gesture = .none
    }

    // MARK: Eraser

    private func updateErase(at location: CGPoint) {
        guard let delegate else { return }
        let radius = CGFloat(delegate.eraserRadius)
        let path = CGMutablePath()
        if let first = samples.first {
            path.move(to: first.point)
            for s in samples.dropFirst() { path.addLine(to: s.point) }
            if samples.count == 1 { path.addLine(to: first.point) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cursorLayer.path = CGPath(ellipseIn: CGRect(x: location.x - radius, y: location.y - radius,
                                                    width: 2 * radius, height: 2 * radius), transform: nil)
        if delegate.eraserMode == .precise {
            trailLayer.path = path
        }
        CATransaction.commit()

        if delegate.eraserMode == .wholeStroke {
            // Preview: strokes the eraser touched disappear right away; the core
            // erases them all in one step when the pen lifts.
            var newlyHit = false
            for id in order where !erasedPreview.contains(id) && !hiddenIDs.contains(id) {
                guard let stroke = strokes[id] else { continue }
                if InkGeometry.outline(stroke.outline, isWithin: radius, of: location) {
                    erasedPreview.insert(id)
                    newlyHit = true
                }
            }
            if newlyHit { setHidden(erasedPreview.union(selection)) }
        }
    }

    // MARK: Lasso and selection

    private func updateLasso() {
        let path = CGMutablePath()
        if let first = samples.first {
            path.move(to: first.point)
            for s in samples.dropFirst() { path.addLine(to: s.point) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lassoLayer.path = path
        CATransaction.commit()
    }

    private func select(_ ids: [String]) {
        let present = ids.filter { strokes[$0] != nil }
        guard !present.isEmpty else {
            clearSelection(notify: true)
            return
        }
        selection = present
        selectionTransform = .identity
        selectionBounds = InkGeometry.union(present.compactMap { strokes[$0]?.bbox })
        setHidden(Set(present))
        renderSelectionContent()
        updateSelectionBox()
        delegate?.canvasSelectionChanged(present, bounds: selectionBounds)
    }

    func clearSelection(notify: Bool) {
        let had = !selection.isEmpty
        selection = []
        selectionBounds = .null
        selectionTransform = .identity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionContentLayer.contents = nil
        selectionContentLayer.setAffineTransform(.identity)
        selectionBoxLayer.path = nil
        CATransaction.commit()
        if had {
            setHidden(erasedPreview)
            if notify { delegate?.canvasSelectionChanged([], bounds: nil) }
        }
    }

    /// The selected strokes as one image, moved and scaled as a unit while dragging.
    private func renderSelectionContent() {
        guard !selectionBounds.isNull else { return }
        let box = selectionBounds.insetBy(dx: -2, dy: -2).integral
        guard let ctx = makeContext(size: box.size, scale: renderScale, opaque: false) else { return }
        ctx.translateBy(x: -box.minX, y: -box.minY)
        let chosen = selection.compactMap { strokes[$0] }
        for stroke in chosen where stroke.style.tool == .highlighter { drawStroke(stroke, in: ctx) }
        for stroke in chosen where stroke.style.tool != .highlighter { drawStroke(stroke, in: ctx) }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionContentLayer.setAffineTransform(.identity)
        selectionContentLayer.bounds = CGRect(origin: .zero, size: box.size)
        selectionContentLayer.position = box.origin
        selectionContentLayer.contents = ctx.makeImage()
        CATransaction.commit()
        setSelectionTransform(selectionTransform)
    }

    private func setSelectionTransform(_ t: CGAffineTransform) {
        selectionTransform = t
        let origin = selectionContentLayer.position
        // The layer transforms around its position; express the page transform there.
        let local = CGAffineTransform(translationX: origin.x, y: origin.y)
            .concatenating(t)
            .concatenating(CGAffineTransform(translationX: -origin.x, y: -origin.y))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionContentLayer.setAffineTransform(local)
        CATransaction.commit()
        updateSelectionBox()
    }

    private var handleRadius: CGFloat { 7 / max(zoom, 0.01) }

    private var selectionCorners: [CGPoint] {
        let r = selectionBounds.applying(selectionTransform)
        return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)]
    }

    private func updateSelectionBox() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard !selection.isEmpty, !selectionBounds.isNull else {
            selectionBoxLayer.path = nil
            return
        }
        let path = CGMutablePath()
        path.addRect(selectionBounds.applying(selectionTransform))
        let r = handleRadius
        for corner in selectionCorners {
            path.addEllipse(in: CGRect(x: corner.x - r, y: corner.y - r, width: 2 * r, height: 2 * r))
        }
        selectionBoxLayer.path = path
    }

    /// The corner opposite the handle under `point`, which stays put while scaling.
    private func cornerHandle(at point: CGPoint) -> CGPoint? {
        let corners = selectionCorners
        let reach = max(handleRadius * 3, 22 / max(zoom, 0.01))
        for (i, corner) in corners.enumerated() where hypot(point.x - corner.x, point.y - corner.y) <= reach {
            return corners[(i + 2) % 4]
        }
        return nil
    }
}

/// The canvas scroll view. Finger scrolling and zooming wait while the pen is
/// down, for 300 ms after it lifts and while a palm rests on the page (PEN-04).
final class InkScrollView: UIScrollView {
    weak var pageView: InkPageView?

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGestureRecognizer || gestureRecognizer === pinchGestureRecognizer,
           pageView?.blocksFingerScrolling == true {
            return false
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
}
