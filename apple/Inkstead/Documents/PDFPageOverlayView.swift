// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import UIKit

/// Our layer over one PDF page: highlights (drawn by us, never as PDF
/// annotations), search hits, the page's ink from `File.pdf.ink/`, the
/// Excerpt Pen's rectangle and the form controls.
///
/// Everything inside works in the document space of the core: points from the
/// top left of the visible page, y down. One affine transform maps that space
/// into this view, which PDFKit places and zooms with the page.
final class PDFPageOverlayView: UIView, UITextFieldDelegate {
    let pageIndex: Int
    private let model: PDFReaderModel
    private weak var pdfView: PDFView?
    private weak var page: PDFPage?
    private let space: PageSpace

    /// Visible page space to this view, and back.
    private var toLocal = CGAffineTransform.identity
    private var toVisible = CGAffineTransform.identity

    // Layers, bottom to top; all in visible page space.
    private let content = CALayer()
    private let highlightLayer = CAShapeLayer()
    private let hitLayer = CAShapeLayer()
    private let focusLayer = CAShapeLayer()
    private let markerLayer = CALayer()
    private let inkLayer = CALayer()
    private let wetLayer = CAShapeLayer()
    private let trailLayer = CAShapeLayer()
    private let excerptLayer = CAShapeLayer()

    private var strokeLayers: [String: CAShapeLayer] = [:]
    private var highlights: [DocHighlight] = []
    private var fieldViews: [UIView] = []
    private var fields: [DocFormField] = []
    private var noteButtons: [UIButton] = []
    private var zoom: CGFloat = 1

    // Input.
    private var activeTouch: UITouch? {
        // Toasts wait while the pen writes (design/motion.md, rule 4).
        didSet { if InkPen.shared.isDown != (activeTouch != nil) { InkPen.shared.isDown = activeTouch != nil } }
    }
    private var startTime: TimeInterval = 0
    private var samples: [InkSample] = []
    private var strokeStyle = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4)
    private var excerptStart: CGPoint?

    init(model: PDFReaderModel, pdfView: PDFView, page: PDFPage) {
        self.model = model
        self.pdfView = pdfView
        self.page = page
        pageIndex = model.index(of: page)
        space = model.pageSpace(page)
        super.init(frame: .zero)
        setUp()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    private func setUp() {
        backgroundColor = .clear
        isOpaque = false
        isMultipleTouchEnabled = true
        clipsToBounds = false

        content.anchorPoint = .zero
        content.position = .zero
        layer.addSublayer(content)
        for sublayer in [highlightLayer, hitLayer, focusLayer, markerLayer, inkLayer, wetLayer, trailLayer, excerptLayer] as [CALayer] {
            sublayer.anchorPoint = .zero
            sublayer.position = .zero
            sublayer.actions = ["contents": NSNull(), "path": NSNull(), "sublayers": NSNull(), "hidden": NSNull()]
            content.addSublayer(sublayer)
        }
        // Highlights sit behind the text (multiply), like a marker on paper.
        highlightLayer.compositingFilter = "multiplyBlendMode"
        highlightLayer.fillRule = .nonZero
        hitLayer.fillColor = UIColor.systemOrange.withAlphaComponent(0.28).cgColor
        focusLayer.fillColor = nil
        focusLayer.strokeColor = UIColor.systemOrange.cgColor
        focusLayer.lineWidth = 1.5
        trailLayer.fillColor = nil
        trailLayer.strokeColor = UIColor.systemGray.withAlphaComponent(0.35).cgColor
        trailLayer.lineCap = .round
        trailLayer.lineJoin = .round
        excerptLayer.fillColor = UIColor.tintColor.withAlphaComponent(0.08).cgColor
        excerptLayer.strokeColor = UIColor.tintColor.cgColor
        excerptLayer.lineWidth = 1.5
        excerptLayer.lineDashPattern = [6, 5]
        wetLayer.fillRule = .nonZero

        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped(_:)))
        tap.cancelsTouchesInView = false
        addGestureRecognizer(tap)

        isAccessibilityElement = false
        accessibilityIdentifier = "pdf.overlay.\(pageIndex)"
    }

    // MARK: Layout

    override func layoutSubviews() {
        super.layoutSubviews()
        updateTransform()
    }

    /// Maps visible page space to this view through PDFKit's own conversions,
    /// so rotation, CropBox and the margin all come out right.
    private func updateTransform() {
        var t = CGAffineTransform.identity
        if let pdfView, let page, bounds.width > 0 {
            func local(_ v: CGPoint) -> CGPoint {
                convert(pdfView.convert(space.toPage(v), from: page), from: pdfView)
            }
            let o = local(.zero), x = local(CGPoint(x: 100, y: 0)), y = local(CGPoint(x: 0, y: 100))
            t = CGAffineTransform(
                a: (x.x - o.x) / 100, b: (x.y - o.y) / 100, c: (y.x - o.x) / 100, d: (y.y - o.y) / 100, tx: o.x, ty: o.y
            )
        }
        if !t.a.isFinite || !t.d.isFinite || (t.a == 0 && t.b == 0) {
            let size = space.visibleSize
            t = CGAffineTransform(scaleX: bounds.width / max(size.width, 1), y: bounds.height / max(size.height, 1))
        }
        guard t != toLocal else { return }
        toLocal = t
        toVisible = t.inverted()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        content.setAffineTransform(t)
        CATransaction.commit()
        layoutFields()
        layoutNoteButtons()
    }

    /// Keeps vector layers sharp up to 800 % (DOC-02).
    func zoomChanged(_ scale: CGFloat) {
        zoom = scale
        let screen = max(traitCollection.displayScale, 1)
        let contentsScale = min(max(screen, screen * scale * max(abs(toLocal.a), 0.01)), 24)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for sublayer in [highlightLayer, hitLayer, focusLayer, wetLayer, trailLayer, excerptLayer] {
            sublayer.contentsScale = contentsScale
        }
        for stroke in strokeLayers.values { stroke.contentsScale = contentsScale }
        CATransaction.commit()
    }

    // MARK: Content

    /// Reads highlights, hits, fields and (once) ink for this page.
    func reload() {
        updateTransform()
        highlights = model.highlights(onPage: pageIndex)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let highlightPath = CGMutablePath()
        highlightLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        for highlight in highlights {
            let shape = CAShapeLayer()
            let path = CGMutablePath()
            for rect in highlight.rects { path.addRect(rect) }
            shape.path = path
            shape.fillColor = HighlightPalette.fill(for: highlight.color)
            shape.compositingFilter = "multiplyBlendMode"
            highlightLayer.addSublayer(shape)
            highlightPath.addPath(path)
        }
        let hits = model.hits(onPage: pageIndex)
        let hitPath = CGMutablePath()
        for hit in hits { for rect in hit.rects { hitPath.addRect(rect.insetBy(dx: -1, dy: -1)) } }
        hitLayer.path = hitPath
        let focused = model.focusedHit.flatMap { $0.page == pageIndex ? $0 : nil }
        let focusPath = CGMutablePath()
        for rect in focused?.rects ?? [] { focusPath.addRect(rect.insetBy(dx: -2, dy: -2)) }
        focusLayer.path = focusPath
        if model.excerptArea?.page != pageIndex, activeTouch == nil { excerptLayer.path = nil }
        CATransaction.commit()

        loadInk()
        rebuildFields()
        rebuildNoteButtons()
        zoomChanged(zoom)
    }

    private func loadInk() {
        let strokes = model.strokes(onPage: pageIndex)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        inkLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        strokeLayers = [:]
        add(strokes)
        CATransaction.commit()
    }

    private func add(_ strokes: [InkStroke]) {
        // Highlighter strokes go under the pens (PEN-07).
        for stroke in strokes where stroke.outline.count >= 6 {
            let shape = CAShapeLayer()
            shape.path = InkGeometry.path(outline: stroke.outline)
            shape.fillRule = .nonZero
            shape.fillColor = fill(stroke.style, opacity: stroke.opacity)
            shape.contentsScale = wetLayer.contentsScale
            if stroke.style.tool == .highlighter {
                shape.compositingFilter = "multiplyBlendMode"
                inkLayer.insertSublayer(shape, at: 0)
            } else {
                inkLayer.addSublayer(shape)
            }
            strokeLayers[stroke.id] = shape
        }
    }

    private func apply(_ change: InkPageChange) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for id in change.removed {
            strokeLayers[id]?.removeFromSuperlayer()
            strokeLayers[id] = nil
        }
        add(change.added)
        CATransaction.commit()
    }

    private func fill(_ style: InkStyle, opacity: Float) -> CGColor {
        let color = InkColor(hex: style.color) ?? InkColor(red: 0, green: 0, blue: 0)
        return CGColor(srgbRed: color.red, green: color.green, blue: color.blue, alpha: color.alpha * Double(opacity))
    }

    func toolChanged() {
        if model.tool != .excerpt {
            excerptLayer.path = nil
        }
        if model.tool != .select {
            for view in fieldViews { view.endEditing(true) }
        }
    }

    // MARK: Notes on highlights

    private func rebuildNoteButtons() {
        noteButtons.forEach { $0.removeFromSuperview() }
        noteButtons = highlights.filter { !$0.note.isEmpty }.map { highlight in
            let button = UIButton(type: .system)
            button.setImage(UIImage(systemName: "text.bubble.fill"), for: .normal)
            button.tintColor = UIColor(cgColor: HighlightPalette.fill(for: highlight.color)).withAlphaComponent(1)
            button.accessibilityLabel = L10n.tr("Note")
            button.accessibilityValue = highlight.note
            button.addAction(UIAction { [weak self] _ in self?.model.activeHighlight = highlight }, for: .touchUpInside)
            addSubview(button)
            return button
        }
        layoutNoteButtons()
    }

    private func layoutNoteButtons() {
        let withNotes = highlights.filter { !$0.note.isEmpty }
        let width = space.visibleSize.width
        for (button, highlight) in zip(noteButtons, withNotes) {
            let b = highlight.bounds
            // In the page's right margin, next to the first line (DOC-03).
            let x = max(b.maxX + 4, width - 20)
            let rect = CGRect(x: x, y: b.minY - 2, width: 16, height: 16).applying(toLocal)
            button.frame = rect.insetBy(dx: min(0, (rect.width - 22) / 2), dy: min(0, (rect.height - 22) / 2))
        }
    }

    // MARK: Forms (DOC-15)

    private func rebuildFields() {
        fieldViews.forEach { $0.removeFromSuperview() }
        fieldViews = []
        fields = model.formFields(onPage: pageIndex)
        // PDFKit makes widgets editable on its own, above this layer, and keeps
        // what is typed there only in memory. Our controls replace them.
        if !fields.isEmpty, let page {
            for annotation in page.annotations where annotation.type == "Widget" {
                page.removeAnnotation(annotation)
            }
        }
        for field in fields {
            let view: UIView
            switch field.kind {
            case .text:
                let text = FieldTextField(field: field)
                text.text = field.value
                text.delegate = self
                text.borderStyle = .none
                text.isEnabled = !field.readOnly
                text.returnKeyType = .next
                text.autocorrectionType = .no
                text.textAlignment = .natural
                text.accessibilityLabel = field.name
                text.accessibilityIdentifier = "pdf.field.\(field.id)"
                text.addAction(UIAction { [weak self, weak text] _ in
                    guard let self, let text else { return }
                    self.model.setValue(text.text ?? "", for: text.field)
                }, for: .editingDidEnd)
                view = text
            case .checkbox, .radio:
                let button = UIButton(type: .custom)
                let on = field.kind == .checkbox ? "checkmark.square.fill" : "largecircle.fill.circle"
                let off = field.kind == .checkbox ? "square" : "circle"
                button.setImage(UIImage(systemName: field.isChecked ? on : off), for: .normal)
                button.imageView?.contentMode = .scaleAspectFit
                button.contentHorizontalAlignment = .fill
                button.contentVerticalAlignment = .fill
                button.isEnabled = !field.readOnly
                button.accessibilityLabel = field.name
                button.accessibilityTraits = field.isChecked ? [.button, .selected] : .button
                button.accessibilityIdentifier = "pdf.field.\(field.id)"
                button.addAction(UIAction { [weak self] _ in
                    guard let self else { return }
                    switch field.kind {
                    case .checkbox: self.model.setValue(field.isChecked ? "false" : "true", for: field)
                    case .radio: self.model.setValue(field.options.first ?? "", for: field)
                    case .text: break
                    }
                }, for: .touchUpInside)
                view = button
            }
            view.layer.cornerRadius = 2
            addSubview(view)
            fieldViews.append(view)
        }
        styleFields()
        layoutFields()
    }

    private func styleFields() {
        let tint = model.showsFormFields ? UIColor.tintColor.withAlphaComponent(0.12) : .clear
        for view in fieldViews {
            view.backgroundColor = tint
            view.layer.borderWidth = model.showsFormFields ? 0.5 : 0
            view.layer.borderColor = UIColor.tintColor.withAlphaComponent(0.5).cgColor
        }
    }

    private func layoutFields() {
        for (view, field) in zip(fieldViews, fields) {
            let frame = field.rect.applying(toLocal)
            view.frame = frame
            if let text = view as? FieldTextField {
                // DOC-15: the field's own size when it has one; fit the box otherwise.
                let scale = max(abs(toLocal.a), 0.01)
                let points = min(max(field.rect.height * 0.62, 6), 14)
                text.font = .systemFont(ofSize: points * scale)
            }
        }
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        // Next moves through the fields in order (DOC-15).
        let texts = fieldViews.compactMap { $0 as? FieldTextField }.filter(\.isEnabled)
        if let index = texts.firstIndex(where: { $0 === textField }), index + 1 < texts.count {
            texts[index + 1].becomeFirstResponder()
        } else {
            textField.resignFirstResponder()
        }
        return false
    }

    // MARK: Taps (select mode)

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard !isHidden, alpha > 0.01, bounds.insetBy(dx: -40, dy: -40).contains(point) else { return nil }
        // Pen tools: everything on the page is ink, fields included (DOC-15).
        if model.tool.capturesPencil { return self.point(inside: point, with: event) ? self : nil }
        for view in subviews.reversed() where !view.isHidden && view.isUserInteractionEnabled && view.alpha > 0.01 {
            if let hit = view.hitTest(convert(point, to: view), with: event) { return hit }
        }
        let v = point.applying(toVisible)
        if highlights.contains(where: { h in h.rects.contains { $0.insetBy(dx: -2, dy: -2).contains(v) } }) { return self }
        // Anything else goes to PDFKit: text selection, links, scrolling.
        return nil
    }

    @objc private func tapped(_ recognizer: UITapGestureRecognizer) {
        guard model.tool == .select else { return }
        let v = recognizer.location(in: self).applying(toVisible)
        if let highlight = highlights.last(where: { h in h.rects.contains { $0.insetBy(dx: -2, dy: -2).contains(v) } }) {
            model.activeHighlight = highlight
        }
    }

    // MARK: Pen input

    private func accepts(_ touch: UITouch) -> Bool {
        switch model.tool {
        case .select: return false
        case .excerpt: return true
        case .pen, .eraser: return touch.type == .pencil || (touch.type == .direct && model.fingerDraws)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first(where: accepts) else {
            super.touchesBegan(touches, with: event)
            return
        }
        activeTouch = touch
        startTime = touch.timestamp
        samples = []
        append(touch, event: event)
        switch model.tool {
        case .pen:
            strokeStyle = model.activeStyle
            wetLayer.fillColor = fill(strokeStyle, opacity: StubGeometry.opacity(for: strokeStyle.tool))
            wetLayer.compositingFilter = strokeStyle.tool == .highlighter ? "multiplyBlendMode" : nil
            updateWet(predicted: [])
        case .eraser:
            trailLayer.lineWidth = CGFloat(model.eraserRadius) * 2
            updateTrail()
        case .excerpt:
            excerptStart = visible(touch)
            model.excerptArea = nil
        case .select:
            break
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesMoved(touches, with: event)
            return
        }
        append(touch, event: event)
        switch model.tool {
        case .pen:
            let predicted = (event?.predictedTouches(for: touch) ?? []).map(sample)
            updateWet(predicted: predicted)
        case .eraser:
            updateTrail()
        case .excerpt:
            updateExcerpt(to: visible(touch))
        case .select:
            break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesEnded(touches, with: event)
            return
        }
        append(touch, event: event)
        finish(at: visible(touch))
        activeTouch = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesCancelled(touches, with: event)
            return
        }
        activeTouch = nil
        samples = []
        excerptStart = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = nil
        trailLayer.path = nil
        excerptLayer.path = nil
        CATransaction.commit()
    }

    private func finish(at point: CGPoint) {
        let points = samples
        samples = []
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        switch model.tool {
        case .pen:
            if let stroke = model.commitStroke(page: pageIndex, style: strokeStyle, points: points) {
                apply(InkPageChange(added: [stroke], removed: []))
            }
            wetLayer.path = nil
        case .eraser:
            apply(model.erase(page: pageIndex, path: points))
            trailLayer.path = nil
        case .excerpt:
            if let start = excerptStart {
                let rect = CGRect(x: min(start.x, point.x), y: min(start.y, point.y), width: abs(point.x - start.x), height: abs(point.y - start.y))
                if rect.width >= 8, rect.height >= 8 {
                    excerptLayer.path = CGPath(rect: rect, transform: nil)
                    model.excerptArea = ExcerptArea(page: pageIndex, rect: rect)
                } else {
                    excerptLayer.path = nil
                }
            }
            excerptStart = nil
        case .select:
            break
        }
        CATransaction.commit()
    }

    /// Clears the dashed rectangle once the excerpt is handled.
    func clearExcerpt() {
        excerptLayer.path = nil
    }

    private func visible(_ touch: UITouch) -> CGPoint {
        touch.preciseLocation(in: self).applying(toVisible)
    }

    private func sample(_ touch: UITouch) -> InkSample {
        let p = visible(touch)
        let isPencil = touch.type == .pencil
        let pressure: Float
        if isPencil, touch.maximumPossibleForce > 0 {
            pressure = Float(min(1, pow(touch.force / touch.maximumPossibleForce, 0.7)))
        } else if touch.force > 0, touch.maximumPossibleForce > 0 {
            pressure = Float(min(1, touch.force / touch.maximumPossibleForce))
        } else {
            pressure = -1
        }
        let elapsed = max(0, touch.timestamp - startTime)
        return InkSample(
            x: Float(p.x), y: Float(p.y), pressure: pressure,
            altitude: isPencil ? Float(touch.altitudeAngle) : -1,
            azimuth: isPencil ? Float(touch.azimuthAngle(in: self)) : .nan,
            tMs: UInt32(min(elapsed * 1000, Double(UInt32.max)))
        )
    }

    /// Every coalesced sample, not just the last one (PEN-01).
    private func append(_ touch: UITouch, event: UIEvent?) {
        let coalesced = event?.coalescedTouches(for: touch) ?? []
        for t in coalesced.isEmpty ? [touch] : coalesced {
            let s = sample(t)
            if let last = samples.last, last.x == s.x, last.y == s.y, last.tMs == s.tMs { continue }
            samples.append(s)
        }
    }

    private func updateWet(predicted: [InkSample]) {
        let outline = model.outline(style: strokeStyle, points: samples + predicted)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = outline.count >= 6 ? InkGeometry.path(outline: outline) : nil
        CATransaction.commit()
    }

    private func updateTrail() {
        let path = CGMutablePath()
        if let first = samples.first {
            path.move(to: first.point)
            for s in samples.dropFirst() { path.addLine(to: s.point) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trailLayer.path = path
        CATransaction.commit()
    }

    private func updateExcerpt(to point: CGPoint) {
        guard let start = excerptStart else { return }
        let rect = CGRect(x: min(start.x, point.x), y: min(start.y, point.y), width: abs(point.x - start.x), height: abs(point.y - start.y))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        excerptLayer.path = CGPath(rect: rect, transform: nil)
        CATransaction.commit()
    }
}

/// A text field that knows its form field.
final class FieldTextField: UITextField {
    var field: DocFormField

    init(field: DocFormField) {
        self.field = field
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }
}
