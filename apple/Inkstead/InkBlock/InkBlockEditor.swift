// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

// A handwriting block inside a Markdown note (MD-18), ink side. The note shows
// the block's SVG; this editor opens the `.inkj` next to it as an ordinary page.
// The pen draws, a finger keeps scrolling the note. Near the bottom edge the
// block grows by itself, and the handle under it sets its height by hand. The
// core rewrites the SVG on save, one second after the last stroke.
//
// The parameters are fixed by the contract between the ink side and the
// Markdown side: library handle, note path, SVG path, `.inkj` path and width.

struct InkBlockEditor: View {
    let library: LibraryBackend
    let notePath: String
    let svgPath: String
    let inkjPath: String
    /// The width the note gives the block, in points.
    let width: CGFloat

    @State private var model: InkBlockModel?
    @Environment(\.inkColors) private var colors

    init(library: LibraryBackend, notePath: String, svgPath: String, inkjPath: String, width: CGFloat) {
        self.library = library
        self.notePath = notePath
        self.svgPath = svgPath
        self.inkjPath = inkjPath
        self.width = width
    }

    var body: some View {
        Group {
            if let model {
                InkBlockContent(model: model, width: width)
            } else {
                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                    .fill(colors.surfaceSunken)
                    .frame(width: width, height: 160)
            }
        }
        .onAppear {
            if model == nil || model?.inkjPath != inkjPath {
                let created = InkBlockModel(library: library, inkjPath: inkjPath)
                created.load(fallbackWidth: width)
                model = created
            }
        }
        .onDisappear { model?.saveNow() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
            model?.saveNow()
        }
    }
}

// MARK: - Model

/// The open block: its page, strokes and size, and the pending save.
@Observable
final class InkBlockModel {
    let library: LibraryBackend
    let inkjPath: String

    /// The block's size in page points. The note scales it to its width.
    private(set) var pageSize = CGSize(width: 600, height: 200)
    private(set) var template = "blank"
    private(set) var strokes: [InkStroke] = []
    /// Bumped on every change, so the canvas redraws.
    private(set) var revision = 0
    private(set) var canUndo = false
    private(set) var canRedo = false
    var erasing = false
    var fingerDraws = false
    var message: String?

    @ObservationIgnored private var page: PageBackend?
    @ObservationIgnored private var saveTimer: Timer?
    @ObservationIgnored private(set) var hasUnsavedChanges = false

    static let minimumHeight: CGFloat = 96
    static let maximumHeight: CGFloat = 4000
    /// How close to the bottom a stroke must end for the block to grow.
    static let growMargin: CGFloat = 48
    static let growStep: CGFloat = 160
    static let saveDelay: TimeInterval = 1

    let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.6)
    let eraserRadius: Float = 8

    init(library: LibraryBackend, inkjPath: String) {
        self.library = library
        self.inkjPath = inkjPath
    }

    deinit {
        saveTimer?.invalidate()
    }

    private var canvas: CanvasLibraryBackend? { library as? CanvasLibraryBackend }

    func load(fallbackWidth: CGFloat) {
        guard let canvas else {
            message = CanvasL10n.tr("This handwriting block can't be edited here.")
            return
        }
        do {
            let page = try canvas.openInkBlock(inkjPath: inkjPath)
            let info = try page.summary()
            self.page = page
            template = info.template
            let w = info.width > 0 ? info.width : max(fallbackWidth, 200)
            let h = info.height > 0 ? info.height : 200
            pageSize = CGSize(width: w, height: min(Self.maximumHeight, max(Self.minimumHeight, h)))
            strokes = try page.strokes()
            refreshUndo()
            revision += 1
        } catch {
            message = error.userMessage
        }
    }

    var isEditable: Bool { page != nil }

    // MARK: Ink

    func outline(_ points: [InkSample]) -> [Float] {
        library.strokeOutline(style: style, points: points)
    }

    func commit(_ points: [InkSample]) {
        guard let page, !points.isEmpty else { return }
        do {
            let stroke = try page.addStroke(style: style, points: points)
            strokes.append(stroke)
            edited()
            growIfNeeded(below: stroke.bbox.maxY)
        } catch {
            message = error.userMessage
        }
    }

    func erase(_ points: [InkSample]) {
        guard let page, !points.isEmpty else { return }
        do {
            let change = try page.eraseStrokes(along: points, radius: eraserRadius)
            guard !change.isEmpty else { return }
            apply(change)
            edited()
        } catch {
            message = error.userMessage
        }
    }

    func undo() {
        guard let page, page.canUndo() else { return }
        do {
            apply(try page.undo())
            edited()
        } catch {
            message = error.userMessage
        }
    }

    func redo() {
        guard let page, page.canRedo() else { return }
        do {
            apply(try page.redo())
            edited()
        } catch {
            message = error.userMessage
        }
    }

    private func apply(_ change: InkPageChange) {
        if !change.removed.isEmpty {
            let removed = Set(change.removed)
            strokes.removeAll { removed.contains($0.id) }
        }
        strokes.append(contentsOf: change.added)
    }

    private func edited() {
        refreshUndo()
        revision += 1
        scheduleSave()
    }

    private func refreshUndo() {
        canUndo = page?.canUndo() ?? false
        canRedo = page?.canRedo() ?? false
    }

    // MARK: Size

    /// The lowest point with ink, so the handle can't cut strokes off.
    var contentBottom: CGFloat {
        strokes.reduce(0) { max($0, $1.bbox.maxY) }
    }

    private func growIfNeeded(below y: CGFloat) {
        guard y > pageSize.height - Self.growMargin else { return }
        setHeight(pageSize.height + Self.growStep, commit: true)
    }

    /// While the handle moves only the view changes; on release the core stores it.
    func setHeight(_ height: CGFloat, commit: Bool) {
        let lowest = max(Self.minimumHeight, contentBottom + Tokens.Spacing.s4)
        let h = min(Self.maximumHeight, max(lowest, height.rounded()))
        if h != pageSize.height {
            pageSize.height = h
            revision += 1
        }
        guard commit else { return }
        do {
            try canvas?.setInkBlockSize(inkjPath: inkjPath, width: Float(pageSize.width), height: Float(h))
            scheduleSave()
        } catch {
            message = error.userMessage
        }
    }

    // MARK: Saving

    /// Saves one second after the last change; save() also rewrites the SVG.
    private func scheduleSave() {
        hasUnsavedChanges = true
        saveTimer?.invalidate()
        let timer = Timer(timeInterval: Self.saveDelay, repeats: false) { [weak self] _ in
            self?.saveNow()
        }
        RunLoop.main.add(timer, forMode: .common)
        saveTimer = timer
    }

    func saveNow() {
        saveTimer?.invalidate()
        saveTimer = nil
        guard hasUnsavedChanges, let page else { return }
        do {
            try page.save()
            hasUnsavedChanges = false
        } catch {
            message = error.userMessage
        }
    }
}

// MARK: - View

struct InkBlockContent: View {
    @Bindable var model: InkBlockModel
    let width: CGFloat

    @State private var dragStart: CGFloat?
    @Environment(\.inkColors) private var colors

    private var scale: CGFloat { width / max(1, model.pageSize.width) }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                InkBlockCanvas(model: model, revision: model.revision, scale: scale, appearance: appearance)
                    .frame(width: width, height: model.pageSize.height * scale)
                    .accessibilityElement()
                    .accessibilityLabel(CanvasL10n.tr("Handwriting block"))
                    .accessibilityIdentifier("inkBlock.canvas")
                if model.isEditable {
                    toolbar
                        .padding(Tokens.Spacing.s1)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                    .strokeBorder(colors.outline, lineWidth: 1)
            )
            if model.isEditable {
                handle
            }
            if let message = model.message {
                Text(verbatim: message)
                    .font(.footnote)
                    .foregroundStyle(colors.onSurfaceMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, Tokens.Spacing.s1)
            }
        }
        .frame(width: width)
    }

    private var appearance: CanvasAppearance {
        let dark = AppSettings.shared.darkPages
        return CanvasAppearance(
            page: UIColor(NotebookPageLook.page(colors, darkPages: dark)),
            templateLine: UIColor(NotebookPageLook.templateLine(colors, darkPages: dark)),
            lasso: UIColor(colors.lasso),
            surface: UIColor(colors.surfaceSunken)
        )
    }

    private var toolbar: some View {
        HStack(spacing: 0) {
            toolButton(model.erasing ? "eraser.fill" : "eraser", CanvasL10n.tr("Eraser"), active: model.erasing) {
                model.erasing.toggle()
            }
            .accessibilityIdentifier("inkBlock.eraser")
            toolButton("hand.draw", CanvasL10n.tr("Draw with finger"), active: model.fingerDraws) {
                model.fingerDraws.toggle()
            }
            .accessibilityIdentifier("inkBlock.finger")
            toolButton("arrow.uturn.backward", CanvasL10n.tr("Undo"), active: false, enabled: model.canUndo, action: model.undo)
            toolButton("arrow.uturn.forward", CanvasL10n.tr("Redo"), active: false, enabled: model.canRedo, action: model.redo)
        }
        .background(Capsule().fill(colors.surfaceRaised))
        .overlay(Capsule().strokeBorder(colors.outline, lineWidth: 1))
    }

    /// - Parameter enabled: off, the tool is drawn in the disabled color, never faded.
    private func toolButton(_ symbol: String, _ label: String, active: Bool, enabled: Bool = true,
                            action: @escaping () -> Void) -> some View {
        InkTapArea(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(enabled ? (active ? colors.accent : colors.onSurface) : colors.onSurfaceDisabled)
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// The resize handle (MD-18): drag down for more room, up for less.
    private var handle: some View {
        Capsule()
            .fill(colors.outlineStrong)
            .frame(width: 40, height: 5)
            .frame(maxWidth: .infinity)
            .frame(height: 24)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        let start = dragStart ?? model.pageSize.height
                        dragStart = start
                        model.setHeight(start + value.translation.height / scale, commit: false)
                    }
                    .onEnded { value in
                        let start = dragStart ?? model.pageSize.height
                        dragStart = nil
                        model.setHeight(start + value.translation.height / scale, commit: true)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel(CanvasL10n.tr("Block height"))
            .accessibilityValue(Text(verbatim: "\(Int(model.pageSize.height))"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.setHeight(model.pageSize.height + 80, commit: true)
                case .decrement: model.setHeight(model.pageSize.height - 80, commit: true)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("inkBlock.resize")
    }
}

// MARK: - Canvas

struct InkBlockCanvas: UIViewRepresentable {
    let model: InkBlockModel
    /// Passed so SwiftUI updates the view when the model changes.
    let revision: Int
    let scale: CGFloat
    let appearance: CanvasAppearance

    func makeUIView(context: Context) -> InkBlockCanvasView {
        let view = InkBlockCanvasView()
        view.model = model
        return view
    }

    func updateUIView(_ view: InkBlockCanvasView, context: Context) {
        view.model = model
        view.scale = scale
        view.appearance = appearance
        view.fingerDraws = model.fingerDraws
        view.reload()
    }
}

/// The drawing surface. A recognizer that starts at the first touch of the
/// pen takes the pen away from the note's scroll view; finger touches are left
/// to the scroll view unless finger drawing is on.
final class InkBlockCanvasView: UIView, UIPencilInteractionDelegate {
    weak var model: InkBlockModel?
    var scale: CGFloat = 1 {
        didSet { if scale != oldValue { wet.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale)) } }
    }
    var appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground)
    var fingerDraws = false {
        didSet { drawRecognizer.allowedTouchTypes = Self.touchTypes(finger: fingerDraws) }
    }

    private let wet = CAShapeLayer()
    private let drawRecognizer = InkBlockDrawRecognizer()
    private var samples: [InkSample] = []
    private var startTime: TimeInterval = 0
    private var drawnRevision = -1
    private var drawnSize: CGSize = .zero

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private static func touchTypes(finger: Bool) -> [NSNumber] {
        var types = [NSNumber(value: UITouch.TouchType.pencil.rawValue)]
        if finger { types.append(NSNumber(value: UITouch.TouchType.direct.rawValue)) }
        return types
    }

    private func setUp() {
        isOpaque = true
        contentMode = .redraw
        isMultipleTouchEnabled = false
        wet.anchorPoint = .zero
        wet.fillRule = .nonZero
        wet.contentsScale = UIScreen.main.scale
        layer.addSublayer(wet)

        drawRecognizer.allowedTouchTypes = Self.touchTypes(finger: false)
        drawRecognizer.cancelsTouchesInView = true
        drawRecognizer.onTouch = { [weak self] touch, event, phase in
            self?.handle(touch, event: event, phase: phase)
        }
        addGestureRecognizer(drawRecognizer)

        let pencil = UIPencilInteraction()
        pencil.delegate = self
        addInteraction(pencil)
    }

    func reload() {
        guard let model else { return }
        if model.revision != drawnRevision || bounds.size != drawnSize {
            drawnRevision = model.revision
            drawnSize = bounds.size
            setNeedsDisplay()
        }
        wet.fillColor = CanvasRenderer.cgColor(model.style.color)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Bounds and position, not frame: the layer carries the scale.
        wet.bounds = CGRect(x: 0, y: 0, width: bounds.width / max(scale, 0.01), height: bounds.height / max(scale, 0.01))
        wet.position = .zero
        wet.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale))
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.setFillColor(appearance.page.cgColor)
        ctx.fill(bounds)
        guard let model else { return }
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        PaperTemplate.draw(
            model.template, in: ctx, size: model.pageSize,
            line: appearance.templateLine.cgColor, rtl: AppSettings.shared.isRightToLeft
        )
        let context = CanvasRenderContext()
        // Highlighters under the ink, like on a page (PEN-07).
        for stroke in model.strokes where stroke.style.tool == .highlighter {
            CanvasRenderer.drawStroke(stroke, in: ctx, context: context)
        }
        for stroke in model.strokes where stroke.style.tool != .highlighter {
            CanvasRenderer.drawStroke(stroke, in: ctx, context: context)
        }
        ctx.restoreGState()
    }

    // MARK: Input

    private func pagePoint(_ touch: UITouch) -> CGPoint {
        let p = touch.preciseLocation(in: self)
        return CGPoint(x: p.x / max(scale, 0.01), y: p.y / max(scale, 0.01))
    }

    private func sample(_ touch: UITouch) -> InkSample {
        let p = pagePoint(touch)
        let isPencil = touch.type == .pencil
        let pressure: Float
        if touch.maximumPossibleForce > 0, touch.force > 0 {
            let ratio = touch.force / touch.maximumPossibleForce
            pressure = Float(min(1, isPencil ? pow(ratio, 0.7) : ratio))
        } else {
            pressure = -1
        }
        let elapsed = max(0, touch.timestamp - startTime)
        return InkSample(
            x: Float(p.x), y: Float(p.y),
            pressure: pressure,
            altitude: isPencil ? Float(touch.altitudeAngle) : -1,
            azimuth: isPencil ? Float(touch.azimuthAngle(in: self)) : .nan,
            tMs: UInt32(min(elapsed * 1000, Double(UInt32.max)))
        )
    }

    private func handle(_ touch: UITouch, event: UIEvent?, phase: UITouch.Phase) {
        guard let model, model.isEditable else { return }
        switch phase {
        case .began:
            startTime = touch.timestamp
            samples = [sample(touch)]
            updateWet()
        case .moved:
            let coalesced = event?.coalescedTouches(for: touch) ?? []
            for t in coalesced.isEmpty ? [touch] : coalesced {
                samples.append(sample(t))
            }
            updateWet()
        case .ended:
            samples.append(sample(touch))
            let points = samples
            samples = []
            wet.path = nil
            if model.erasing {
                model.erase(points)
            } else {
                model.commit(points)
            }
        default:
            samples = []
            wet.path = nil
        }
    }

    private func updateWet() {
        guard let model, !model.erasing, samples.count > 0 else {
            wet.path = nil
            return
        }
        let outline = model.outline(samples)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wet.path = outline.count >= 6 ? InkGeometry.path(outline: outline) : nil
        CATransaction.commit()
    }

    // MARK: Pencil

    /// A double tap switches between pen and eraser, as on a page.
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        guard samples.isEmpty, let model else { return }
        model.erasing.toggle()
    }
}

/// Recognizes at the first touch, so the note's scroll view never gets the pen.
final class InkBlockDrawRecognizer: UIGestureRecognizer {
    var onTouch: ((UITouch, UIEvent?, UITouch.Phase) -> Void)?
    private weak var tracked: UITouch?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard tracked == nil, let touch = touches.first else {
            for touch in touches where touch !== tracked { ignore(touch, for: event) }
            return
        }
        tracked = touch
        onTouch?(touch, event, .began)
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = tracked, touches.contains(touch) else { return }
        onTouch?(touch, event, .moved)
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = tracked, touches.contains(touch) else { return }
        onTouch?(touch, event, .ended)
        tracked = nil
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let touch = tracked, touches.contains(touch) else { return }
        onTouch?(touch, event, .cancelled)
        tracked = nil
        state = .cancelled
    }

    override func reset() {
        super.reset()
        tracked = nil
    }

    override func canBePrevented(by preventing: UIGestureRecognizer) -> Bool {
        false
    }
}
