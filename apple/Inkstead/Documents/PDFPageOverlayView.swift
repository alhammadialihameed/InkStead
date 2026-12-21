// SPDX-License-Identifier: GPL-3.0-or-later

import PDFKit
import SwiftUI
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
    /// The dashed box around the strokes the lasso holds.
    private let lassoBoxLayer = CAShapeLayer()

    private var strokeLayers: [String: CAShapeLayer] = [:]
    private var highlights: [DocHighlight] = []
    private var fieldViews: [UIView] = []
    private var fields: [DocFormField] = []
    /// Over each field Inkstead can't fill: it stays visible and read-only, and says so when touched.
    private var noFillViews: [(view: UIView, rect: CGRect)] = []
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
    /// The tool of the stroke in progress: the reader's, or the last pen for an Apple Pencil stroke while reading (P1).
    private var strokeTool: ReaderTool = .select
    /// The stroke in progress came through the reader's Pencil recognizer, not this view's own touches.
    private var strokeFromReader = false
    /// The loop the Excerpt Pen or the lasso is drawing, in visible page space.
    private var loop: [CGPoint] = []
    /// Where a drag of the lasso's strokes started, in visible page space.
    private var moveStart: CGPoint?
    private var moveOffset: CGSize = .zero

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
        for sublayer in [highlightLayer, hitLayer, focusLayer, markerLayer, inkLayer, wetLayer, trailLayer, excerptLayer, lassoBoxLayer] as [CALayer] {
            sublayer.anchorPoint = .zero
            sublayer.position = .zero
            sublayer.actions = ["contents": NSNull(), "path": NSNull(), "sublayers": NSNull(), "hidden": NSNull()]
            content.addSublayer(sublayer)
        }
        // Highlights sit behind the text (multiply), like a marker on paper.
        highlightLayer.compositingFilter = "multiplyBlendMode"
        highlightLayer.fillRule = .nonZero
        // Search hits on the highlighter's yellow, the one in view deeper and
        // outlined (flow 4, Nav A3).
        let yellow = UIColor(Tokens.Ink.hlYellow)
        hitLayer.fillColor = yellow.withAlphaComponent(0.45).cgColor
        hitLayer.compositingFilter = "multiplyBlendMode"
        focusLayer.fillColor = yellow.withAlphaComponent(0.9).cgColor
        focusLayer.compositingFilter = "multiplyBlendMode"
        focusLayer.strokeColor = UIColor(red: 0.85, green: 0.64, blue: 0.0, alpha: 1).cgColor // ink-content: the edge of the current search hit, drawn on the page with the highlighter yellow
        focusLayer.lineWidth = 1
        trailLayer.fillColor = nil
        trailLayer.strokeColor = UIColor.systemGray.withAlphaComponent(0.35).cgColor // ink-content: the faint trail of a selection stroke on the page
        trailLayer.lineCap = .round
        trailLayer.lineJoin = .round
        // The loop of Margin A3: a dashed line in the accent over a faint wash.
        let accent = PDFReaderContainer.accent
        excerptLayer.fillColor = accent.withAlphaComponent(0.06).cgColor
        excerptLayer.strokeColor = accent.cgColor
        excerptLayer.lineWidth = 2
        excerptLayer.lineDashPattern = [6, 5]
        excerptLayer.lineJoin = .round
        lassoBoxLayer.fillColor = accent.withAlphaComponent(0.06).cgColor
        lassoBoxLayer.strokeColor = accent.cgColor
        lassoBoxLayer.lineWidth = 1.5
        lassoBoxLayer.lineDashPattern = [6, 5]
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
        for sublayer in [highlightLayer, hitLayer, focusLayer, wetLayer, trailLayer, excerptLayer, lassoBoxLayer] {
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
            switch highlight.kind {
            case .underline, .strikethrough:
                // Mark A1: a line under or through each line of the words.
                for rect in highlight.rects { path.addRect(DocMarkStyle.line(for: rect, kind: highlight.kind)) }
                shape.fillColor = DocMarkStyle.stroke(for: highlight.color, kind: highlight.kind)
            case .highlight, .note:
                for rect in highlight.rects { path.addRect(rect) }
                shape.fillColor = HighlightPalette.fill(for: highlight.color)
                shape.compositingFilter = "multiplyBlendMode"
            }
            shape.path = path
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
        if activeTouch == nil {
            if let area = model.excerptArea, area.page == pageIndex, area.fromPen {
                excerptLayer.path = PenLoop.path(area.loop)
            } else if model.excerptArea?.page != pageIndex || model.excerptArea?.fromPen == false {
                excerptLayer.path = nil
            }
        }
        updateLassoBox()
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
        updateLassoBox()
        if model.tool != .select {
            for view in fieldViews { view.endEditing(true) }
        }
    }

    // MARK: Notes on highlights

    private func rebuildNoteButtons() {
        noteButtons.forEach { $0.removeFromSuperview() }
        noteButtons = highlights.filter { !$0.note.isEmpty }.map { highlight in
            let button = UIButton(type: .system) // ink-native: a note badge placed on the PDF page at its highlight (UIKit overlay)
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
        noFillViews.forEach { $0.view.removeFromSuperview() }
        noFillViews = []
        // PDFKit makes widgets editable on its own, above this layer, and keeps what is typed there only in memory. Only
        // a widget that one of our controls replaces goes; every other one stays visible and read-only, so nothing can
        // be typed where it isn't saved. This changes PDFKit's copy in memory only: the reader never writes it.
        let widgets = page?.annotations.filter { $0.type == "Widget" } ?? []
        // A failed read: the page shows the fields it read last, read-only, so none goes missing. Nothing can be edited.
        let fresh = model.readFormFields(onPage: pageIndex)
        let pageReadOnly = fresh == nil
        let read = fresh ?? model.lastFields(onPage: pageIndex)
        if pageReadOnly { for widget in widgets { widget.isReadOnly = true } }
        let plan = FormFieldMatch.plan(fields: read, widgets: widgets.map { FormWidget(name: $0.fieldName, rect: space.toVisible($0.bounds)) })
        for index in plan.replacedWidgets { page?.removeAnnotation(widgets[index]) }
        for index in plan.keptWidgets { widgets[index].isReadOnly = true }
        addNoFillNotes(plan.keptWidgets.map { space.toVisible(widgets[$0].bounds) }, names: plan.keptWidgets.map { widgets[$0].fieldName })
        fields = plan.controlled
        for field in fields {
            let view: UIView
            switch field.kind {
            case .text:
                let text = FieldTextField(field: field)
                // What was typed and not taken yet comes back after a rebuild.
                text.text = model.fieldDraft(field.id) ?? field.value
                text.delegate = self
                text.borderStyle = .none
                text.isEnabled = !field.readOnly && !pageReadOnly
                text.returnKeyType = .next
                text.autocorrectionType = .no
                text.textAlignment = .natural
                text.accessibilityLabel = field.name
                text.accessibilityIdentifier = "pdf.field.\(field.id)"
                text.addAction(UIAction { [weak self, weak text] _ in
                    guard let self, let text else { return }
                    self.model.draftChanged(text.text ?? "", for: text.field)
                }, for: .editingChanged)
                text.addAction(UIAction { [weak self, weak text] _ in
                    guard let self, let text else { return }
                    self.model.setValue(text.text ?? "", for: text.field)
                }, for: .editingDidEnd)
                view = text
            case .checkbox, .radio:
                let button = UIButton(type: .custom) // ink-native: a PDF form checkbox or radio in the form's own rectangle
                let on = field.kind == .checkbox ? "checkmark.square.fill" : "largecircle.fill.circle"
                let off = field.kind == .checkbox ? "square" : "circle"
                button.setImage(UIImage(systemName: field.isChecked ? on : off), for: .normal)
                button.imageView?.contentMode = .scaleAspectFit
                button.contentHorizontalAlignment = .fill
                button.contentVerticalAlignment = .fill
                button.isEnabled = !field.readOnly && !pageReadOnly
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

    /// A note over each field that can't be filled here: it says so when touched, and VoiceOver reads it.
    private func addNoFillNotes(_ rects: [CGRect], names: [String?]) {
        for (rect, name) in zip(rects, names) {
            let note = UIView()
            note.backgroundColor = .clear
            note.isAccessibilityElement = true
            let message = L10n.tr("This field can't be filled in here.")
            note.accessibilityLabel = [name, message].compactMap { $0 }.joined(separator: ", ")
            note.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(noFillTapped)))
            addSubview(note)
            noFillViews.append((note, rect))
        }
        layoutFields()
    }

    @objc private func noFillTapped() {
        model.toast = L10n.tr("This field can't be filled in here.")
    }

    private func layoutFields() {
        for (view, rect) in noFillViews {
            view.frame = rect.applying(toLocal)
        }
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
        // The loops take a finger too; the page holds still while they draw.
        case .excerpt, .lasso: return true
        case .pen, .eraser: return touch.type == .pencil || (touch.type == .direct && model.fingerDraws)
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first(where: accepts) else {
            super.touchesBegan(touches, with: event)
            return
        }
        strokeFromReader = false
        begin(touch, event: event, tool: model.tool)
    }

    // MARK: Pencil while reading (P1)

    /// The reader's Pencil recognizer starts a stroke with the last pen on this page while the reader is in reading
    /// mode. False when a stroke is already under way here.
    func beginReadingStroke(_ touch: UITouch, event: UIEvent?) -> Bool {
        guard activeTouch == nil else { return false }
        strokeFromReader = true
        begin(touch, event: event, tool: model.tool.pencilTool(lastPen: model.lastPen))
        return true
    }

    func moveReadingStroke(_ touch: UITouch, event: UIEvent?) {
        guard strokeFromReader, activeTouch === touch else { return }
        move(touch, event: event)
    }

    func endReadingStroke(_ touch: UITouch, event: UIEvent?) {
        guard strokeFromReader, activeTouch === touch else { return }
        append(touch, event: event)
        finish(at: visible(touch))
        activeTouch = nil
        strokeFromReader = false
    }

    var hasActivePencil: Bool { activeTouch?.type == .pencil }

    /// A tap of the Pencil, or the system took the touch: nothing is kept.
    func cancelReadingStroke() {
        guard strokeFromReader, activeTouch != nil else { return }
        cancelStroke()
        strokeFromReader = false
    }

    private func begin(_ touch: UITouch, event: UIEvent?, tool: ReaderTool) {
        activeTouch = touch
        strokeTool = tool
        startTime = touch.timestamp
        samples = []
        append(touch, event: event)
        switch tool {
        case .pen(let pen):
            strokeStyle = model.style(for: pen)
            wetLayer.fillColor = fill(strokeStyle, opacity: StubGeometry.opacity(for: strokeStyle.tool))
            wetLayer.compositingFilter = strokeStyle.tool == .highlighter ? "multiplyBlendMode" : nil
            updateWet(predicted: [])
        case .eraser:
            trailLayer.lineWidth = CGFloat(model.eraserRadius) * 2
            updateTrail()
        case .excerpt:
            loop = [visible(touch)]
            model.excerptArea = nil
        case .lasso:
            let point = visible(touch)
            if let selection = model.lassoSelection, selection.page == pageIndex,
               selection.bounds.insetBy(dx: -12, dy: -12).contains(point) {
                moveStart = point
                moveOffset = .zero
            } else {
                if model.lassoSelection != nil { model.lassoSelection = nil; updateLassoBox() }
                loop = [point]
            }
        case .select:
            break
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !strokeFromReader, let touch = activeTouch, touches.contains(touch) else {
            super.touchesMoved(touches, with: event)
            return
        }
        move(touch, event: event)
    }

    private func move(_ touch: UITouch, event: UIEvent?) {
        append(touch, event: event)
        switch strokeTool {
        case .pen:
            let predicted = PenInputSettings.strokePrediction ? (event?.predictedTouches(for: touch) ?? []).map(sample) : []
            updateWet(predicted: predicted)
        case .eraser:
            updateTrail()
        case .excerpt:
            loop.append(visible(touch))
            updateLoop()
        case .lasso:
            if let start = moveStart {
                let point = visible(touch)
                moveOffset = CGSize(width: point.x - start.x, height: point.y - start.y)
                previewMove()
            } else {
                loop.append(visible(touch))
                updateLoop()
            }
        case .select:
            break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !strokeFromReader, let touch = activeTouch, touches.contains(touch) else {
            super.touchesEnded(touches, with: event)
            return
        }
        append(touch, event: event)
        finish(at: visible(touch))
        activeTouch = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard !strokeFromReader, let touch = activeTouch, touches.contains(touch) else {
            super.touchesCancelled(touches, with: event)
            return
        }
        cancelStroke()
    }

    private func cancelStroke() {
        activeTouch = nil
        samples = []
        loop = []
        moveStart = nil
        moveOffset = .zero
        previewMove()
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
        switch strokeTool {
        case .pen:
            if let stroke = model.commitStroke(page: pageIndex, style: strokeStyle, points: points) {
                apply(InkPageChange(added: [stroke], removed: []))
            }
            wetLayer.path = nil
        case .eraser:
            apply(model.erase(page: pageIndex, path: points))
            trailLayer.path = nil
        case .excerpt:
            loop.append(point)
            if let rect = PenLoop.bounds(loop) {
                excerptLayer.path = PenLoop.path(loop)
                model.excerptFrame = screenFrame(of: rect)
                model.excerptArea = ExcerptArea(page: pageIndex, rect: rect, loop: loop)
            } else {
                excerptLayer.path = nil
                model.toast = L10n.tr("Draw a loop around what you want to clip")
            }
            loop = []
        case .lasso:
            if moveStart != nil {
                let offset = moveOffset
                moveStart = nil
                moveOffset = .zero
                previewMove()
                if let change = model.moveLasso(by: offset) { apply(change) }
                updateLassoBox()
            } else {
                loop.append(point)
                excerptLayer.path = nil
                if PenLoop.bounds(loop, minimum: 4) != nil {
                    model.lasso(page: pageIndex, loop: loop)
                } else {
                    model.lassoSelection = nil
                }
                loop = []
                updateLassoBox()
            }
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
            pressure = PenPressure.pencil(force: touch.force, maximum: touch.maximumPossibleForce)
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

    /// The loop so far, open until the pen lifts.
    private func updateLoop() {
        let path = CGMutablePath()
        if let first = loop.first {
            path.move(to: first)
            for point in loop.dropFirst() { path.addLine(to: point) }
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        excerptLayer.path = path
        CATransaction.commit()
    }

    /// The dashed box around the lasso's strokes on this page.
    private func updateLassoBox() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if model.tool == .lasso, let selection = model.lassoSelection, selection.page == pageIndex, !selection.bounds.isNull {
            let box = selection.bounds.insetBy(dx: -6, dy: -6).offsetBy(dx: moveOffset.width, dy: moveOffset.height)
            lassoBoxLayer.path = CGPath(roundedRect: box, cornerWidth: 4, cornerHeight: 4, transform: nil)
        } else {
            lassoBoxLayer.path = nil
        }
        CATransaction.commit()
    }

    /// The lasso's strokes follow the finger until it lifts.
    private func previewMove() {
        let ids = model.lassoSelection?.ids ?? []
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let shift = CGAffineTransform(translationX: moveOffset.width, y: moveOffset.height)
        for id in ids { strokeLayers[id]?.setAffineTransform(shift) }
        CATransaction.commit()
        updateLassoBox()
    }

    /// A rectangle in visible page space, in the coordinates of the view
    /// that holds the PDF view (where the reader's menus are placed).
    private func screenFrame(of rect: CGRect) -> CGRect? {
        guard let host = pdfView?.superview else { return nil }
        return convert(rect.applying(toLocal), to: host)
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

/// A PDFKit widget as the matching sees it: its field name and its rectangle on the visible page.
struct FormWidget: Equatable {
    var name: String?
    var rect: CGRect
}

/// Which of the page's fields get Inkstead's own control, and which PDFKit widgets that control replaces.
enum FormFieldMatch {
    /// How far a widget's edges may be from the field's, in points.
    static let tolerance: CGFloat = 2

    struct Plan: Equatable {
        /// The fields with Inkstead's own control.
        var controlled: [DocFormField]
        /// Widgets a control replaces.
        var replacedWidgets: [Int]
        /// Widgets that stay, read-only, because Inkstead can't fill them.
        var keptWidgets: [Int]
    }

    /// The core gives the full name ("parent.child"); a widget may carry only its own part.
    static func names(_ core: String, match widget: String?) -> Bool {
        guard let widget, !widget.isEmpty else { return false }
        return core == widget || core.hasSuffix("." + widget)
    }

    static func sameRect(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= tolerance && abs(a.minY - b.minY) <= tolerance
            && abs(a.maxX - b.maxX) <= tolerance && abs(a.maxY - b.maxY) <= tolerance
    }

    /// A widget is replaced only when its name and its rectangle match a field. A field that matches no widget gets a
    /// control only when no widget that stays is in its place, so an editable control never lies over a read-only one.
    static func plan(fields: [DocFormField], widgets: [FormWidget]) -> Plan {
        var replaced: [Int] = []
        var matched: Set<String> = []
        for field in fields {
            if let index = widgets.indices.first(where: { index in
                !replaced.contains(index) && sameRect(widgets[index].rect, field.rect) && names(field.name, match: widgets[index].name)
            }) {
                replaced.append(index)
                matched.insert(field.id)
            }
        }
        let kept = widgets.indices.filter { !replaced.contains($0) }
        let controlled = fields.filter { field in
            matched.contains(field.id) || !kept.contains { widgets[$0].rect.intersects(field.rect) }
        }
        return Plan(controlled: controlled, replacedWidgets: replaced, keptWidgets: kept)
    }
}
