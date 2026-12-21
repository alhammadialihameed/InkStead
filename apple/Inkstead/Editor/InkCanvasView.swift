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
    /// The stroke the pen starts drawing, as wet ink (#190).
    func canvasWetStroke(style: InkStyle) -> WetInkStroke
    func canvasCommitStroke(style: InkStyle, points: [InkSample]) -> InkStroke?
    func canvasErase(path: [InkSample], radius: Float, partial: Bool) -> InkPageChange
    func canvasLasso(polygon: [Float]) -> [String]
    func canvasTransform(ids: [String], by transform: CGAffineTransform) -> InkPageChange
    func canvasSelectionChanged(_ ids: [String], bounds: CGRect?)
    func canvasDidSeePencil()
    func canvasUndo()
    func canvasRedo()
    /// The notebook's pages in order, for the page flow (PAG-09).
    var canvasFlowPages: [InkPageInfo] { get }
    /// How the notebook's pages follow each other (#199).
    var canvasFlowDirection: FlowDirection { get }
    /// The notebook reads right to left: side by side, the next page is on the left.
    var canvasFlowRightToLeft: Bool { get }
    /// The view settled on another page, or the pen touched one: it becomes
    /// the page being edited, where the view is.
    func canvasOpenFlowPage(_ id: String)
    /// A scroll is heading for page `id`, which becomes live when it rests:
    /// the delegate may read it ahead.
    func canvasPrefetchFlowPage(_ id: String)
    /// The page in view changed while the flow scrolls (the corner chip shows it): the title bar names the same page.
    func canvasFlowVisiblePage(_ id: String)
    /// A picture of a page in the flow, `size` in pt; `done` on the main thread.
    func canvasFlowImage(_ page: InkPageInfo, size: CGSize, done: @escaping (UIImage) -> Void)
    /// A double tap on a whiteboard: show everything on it (PAG-13).
    func canvasFitEverything()
    func canvasPencilTap()
    func canvasPencilSqueeze()

    // M4. The model answers nil or empty results when the page has no M4 API
    // (an M1 core), and the canvas falls back to the M1 calls.

    /// Read mode or a locked page: the pen follows links and opens tape, nothing else (PAG-20).
    var canvasReadOnly: Bool { get }
    var activePenStyle: InkPenStyle { get }
    var mirrorAxis: InkMirror? { get }
    var rulerPose: InkRulerPose? { get }
    /// The commit with scribble, mirror and ruler (PEN-12, PEN-21, PEN-29), giving the stroke
    /// `strokeId` when set (pencil T3). Nil: use `canvasCommitStroke`.
    func canvasCommit(style: InkPenStyle, points: [InkSample], strokeId: String?) -> InkPageChange?
    func canvasRecognizeShape(style: InkPenStyle, points: [InkSample]) -> InkShapeFit?
    func canvasAdjustShape(_ fit: InkShapeFit, to point: CGPoint) -> InkShapeFit
    func canvasPanelShape(in rect: CGRect) -> InkShapeFit?
    func canvasAddShape(_ fit: InkShapeFit, style: InkPenStyle) -> InkPageChange
    func canvasSelect(polygon: [Float]) -> InkSelection?
    func canvasSelect(rect: CGRect) -> InkSelection?
    func canvasHit(at point: CGPoint, radius: CGFloat) -> InkSelection
    func canvasTransform(_ selection: InkSelection, by transform: CGAffineTransform) -> InkPageChange
    func canvasSnap(_ selection: InkSelection, dx: CGFloat, dy: CGFloat) -> InkSnap?
    /// The selection dragged onto another page of the flow, moved by `transform` in that page's
    /// points (lasso T4): one undo step on both pages.
    func canvasMoveSelection(_ selection: InkSelection, toPage id: String, by transform: CGAffineTransform)
    func canvasSelectionChanged(_ selection: InkSelection, bounds: CGRect?)
    /// A tap with the pen or finger: links, checkboxes, hotspots. True when it was used.
    func canvasTap(at point: CGPoint, hit: InkSelection) -> Bool
    func canvasTextTap(at point: CGPoint, hit: InkSelection, width: CGFloat?)
    func canvasInsertSpace(y: CGFloat, dy: CGFloat)
    func canvasConnect(from: CGPoint, to: CGPoint)
    func canvasOpenPage(_ id: String)
    func canvasMenu(_ action: CanvasMenuAction, at point: CGPoint)
    func canvasSnapRulerAngle(_ degrees: CGFloat) -> CGFloat
    func canvasRulerMoved(_ pose: InkRulerPose)
    /// The ruler's body in page points, from the core: the edges strokes snap to (#168).
    func canvasRulerOutline(_ pose: InkRulerPose) -> [CGPoint]
    /// The pose turned to `degrees` around the middle of the tool.
    func canvasTurnRuler(_ pose: InkRulerPose, to degrees: CGFloat) -> InkRulerPose
    /// The ruled centerline of the stroke drawn so far; empty when it is not along an edge.
    func canvasRulerStroke(_ points: [CGPoint], along pose: InkRulerPose) -> [CGPoint]
    func canvasViewportChanged(_ rect: CGRect)
    func canvasTextEdited(_ id: String, cell: String?, range: NSRange, text: String)
    func canvasTextEditingEnded(_ id: String, cell: String?)
    func canvasTableAction(_ op: String, id: String, cell: String)
    /// "Search the web" from a text box's menu (UI-28); the editor asks first.
    func canvasSearchWeb(_ text: String)
    /// The font menu for the text box being typed (UI-27); `apply` shows the pick in the open box.
    func canvasPickFont(_ id: String, current: String, apply: @escaping @MainActor (String) -> Void)
    func canvasEventTapped(_ event: PlannerEventChip)

    // M5 (AUD-02). While the audio panel is open, a finger taps stamped ink
    // to play it and long-presses it for a menu; the pen keeps drawing.

    var canvasAudioTaps: Bool { get }
    /// A finger tap at a page point. True when it played something.
    func canvasAudioTap(at point: CGPoint) -> Bool
    /// A finger long press at a page point; `viewPoint` is in the canvas view.
    func canvasAudioPress(at point: CGPoint, viewPoint: CGPoint) -> Bool

    // M10 (PEN-31, PEN-32, AUD-21). Defaults in InkCanvasView+InkTools.swift.

    /// What a held finger does per tool; off by default.
    var fingerModifierSettings: FingerModifierSettings { get }
    /// The highlighter's panel is on "Fill within lines".
    var highlighterFills: Bool { get }
    /// Starts a fill at the pen's first point; nil when this page can't fill.
    func canvasBeginFill(at point: CGPoint) -> FillStrokeBackend?
    /// Keeps the fill under the ink. Nil when nothing was painted.
    func canvasCommitFill(_ fill: FillStrokeBackend, style: InkStyle) -> InkPageChange?
    /// A tap on a live math answer, "?" or "Loop" (`rect` in page points).
    func canvasLiveMathTapped(_ line: LiveMathLine, rect: CGRect)
    /// A double tap at a page point: true when it was taken (typing in a sticky note, PAG-26)
    /// instead of zooming.
    func canvasDoubleTap(at point: CGPoint) -> Bool
    /// Whether the ink at a page point was written while a video played (PAG-27).
    func canvasHasVideoTime(at point: CGPoint) -> Bool


    // M12 (PEN-33). The editor answers in NotebookEditorModel+Shapes.swift.

    /// The shape tool makes a polyline, closed polyline or curve tap by tap.
    var canvasDrawsPointShape: Bool { get }
    var canvasPointShapePoints: [CGPoint] { get }
    /// A tap with the shape tool while it makes a shape point by point: the shape so far, nil when done.
    func canvasPointShapeTap(at point: CGPoint, doubleTap: Bool) -> InkShapeFit?
    /// The handles of a selected shape stroke; nil when it has none to show.
    func canvasShapeHandles(for stroke: InkStroke) -> ShapeHandleFrame?
    func canvasShapeHandle(of stroke: InkStroke, frame: ShapeHandleFrame, at point: CGPoint, radius: CGFloat) -> String?
    func canvasDragShapeHandle(of stroke: InkStroke, frame: ShapeHandleFrame, id: String, to point: CGPoint, all: Bool) -> InkShapeHandleDrag?
    func canvasReshape(_ id: String, fit: InkShapeFit) -> InkPageChange

    // M12 (PEN-35).

    /// At the hold of a stroke: what its loop selects instead of becoming ink; nil when hold to
    /// shape goes on as before.
    func canvasCircleToLasso(style: InkPenStyle, points: [InkSample]) -> InkSelection?
}

extension InkCanvasDelegate {
    func canvasSearchWeb(_ text: String) {}
    func canvasPickFont(_ id: String, current: String, apply: @escaping @MainActor (String) -> Void) {}
    func canvasDoubleTap(at point: CGPoint) -> Bool { false }
    func canvasHasVideoTime(at point: CGPoint) -> Bool { false }
    var canvasFlowPages: [InkPageInfo] { [] }
    var canvasFlowDirection: FlowDirection { .vertical }
    var canvasFlowRightToLeft: Bool { false }
    func canvasOpenFlowPage(_ id: String) {}
    func canvasPrefetchFlowPage(_ id: String) {}
    func canvasFlowVisiblePage(_ id: String) {}
    func canvasFlowImage(_ page: InkPageInfo, size: CGSize, done: @escaping (UIImage) -> Void) {}

    func canvasWetStroke(style: InkStyle) -> WetInkStroke {
        WholeOutlineWetStroke(style: style) { [weak self] style, points in
            self?.canvasOutline(style: style, points: points) ?? []
        }
    }

    func canvasRulerOutline(_ pose: InkRulerPose) -> [CGPoint] { StubCanvasMath.rulerOutline(pose) }
    func canvasTurnRuler(_ pose: InkRulerPose, to degrees: CGFloat) -> InkRulerPose {
        StubCanvasMath.rulerTurned(pose, to: Float(degrees))
    }
    func canvasRulerStroke(_ points: [CGPoint], along pose: InkRulerPose) -> [CGPoint] {
        StubCanvasMath.ruledLine(points, along: pose)
    }

    var canvasAudioTaps: Bool { false }
    func canvasAudioTap(at point: CGPoint) -> Bool { false }
    func canvasAudioPress(at point: CGPoint, viewPoint: CGPoint) -> Bool { false }
}

/// The short menu over a selection (UIEditMenuInteraction); the lasso bar has the rest.
enum CanvasMenuAction: String, CaseIterable {
    case cut, copy, paste, delete, duplicate, bringToFront, sendToBack, lock, unlock
    /// A long press on an empty spot inserts there (#194).
    case textBox, image, table
    /// What one held object offers (e2-hold-*; Ali, 2026-11-26, decision 9).
    case crop, altText, addLink, editText, addRow, addColumn, check

    var title: String {
        switch self {
        case .cut: CanvasL10n.tr("Cut")
        case .copy: CanvasL10n.tr("Copy")
        case .paste: CanvasL10n.tr("Paste")
        case .delete: CanvasL10n.tr("Delete")
        case .duplicate: CanvasL10n.tr("Duplicate")
        case .bringToFront: CanvasL10n.tr("Bring to front")
        case .sendToBack: CanvasL10n.tr("Send to back")
        case .lock: CanvasL10n.tr("Lock")
        case .unlock: CanvasL10n.tr("Unlock")
        case .textBox: CanvasL10n.tr("Text box")
        case .image: CanvasL10n.tr("Image")
        case .table: CanvasL10n.tr("Table")
        case .crop: CanvasL10n.tr("Crop…")
        case .altText: CanvasL10n.tr("Alt text…")
        case .addLink: CanvasL10n.tr("Add link…")
        case .editText: CanvasL10n.tr("Edit text")
        case .addRow: CanvasL10n.tr("Add row")
        case .addColumn: CanvasL10n.tr("Add column")
        case .check: CanvasL10n.tr("Check")
        }
    }

    /// The menu for one held object, by its kind (e2-hold-textbox, -table, -checkbox, -sticker, e2-image-placed);
    /// nil for ink or several things, which keep the whole menu. Cut, Duplicate and Lock stay in the lasso bar.
    static func forObject(_ kind: InkObjectKind) -> [CanvasMenuAction]? {
        switch kind {
        case .image: [.cut, .copy, .duplicate, .crop, .altText, .addLink, .bringToFront, .delete]
        case .text: [.editText, .copy, .duplicate, .delete]
        case .table: [.addRow, .addColumn, .copy, .delete]
        case .checkbox: [.check, .delete]
        case .sticker: [.copy, .duplicate, .bringToFront, .delete]
        default: nil
        }
    }

    var symbol: String {
        switch self {
        case .cut: "scissors"
        case .copy: "doc.on.doc"
        case .paste: "doc.on.clipboard"
        case .delete: "trash"
        case .duplicate: "plus.square.on.square"
        case .bringToFront: "square.3.layers.3d.top.filled"
        case .sendToBack: "square.3.layers.3d.bottom.filled"
        case .lock: "lock"
        case .unlock: "lock.open"
        case .textBox: "textformat"
        case .image: "photo"
        case .table: "tablecells"
        case .crop: "crop"
        case .altText: "text.below.photo"
        case .addLink: "link"
        case .editText: "character.cursor.ibeam"
        case .addRow: "plus"
        case .addColumn: "plus"
        case .check: "checkmark.square"
        }
    }
}

/// A calendar event drawn on a planner page (PAG-22): never stored.
struct PlannerEventChip: Identifiable, Equatable {
    let id: String
    var title: String
    var time: String
    var rect: CGRect
    var color: CGColor

    static func == (a: PlannerEventChip, b: PlannerEventChip) -> Bool {
        a.id == b.id && a.title == b.title && a.time == b.time && a.rect == b.rect
    }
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

/// Everything on a page besides its strokes (M4).
struct CanvasPageContent {
    var objects: [InkObject] = []
    var layers: [InkLayer] = []
    var art: InkTemplateArt?
    var render = CanvasRenderContext()
    /// The notebook reads right to left: lined paper has its margin on the right (PAG-03).
    var rtl = false
    /// Where a whiteboard opens: the middle of its content.
    var focus: CGPoint?
}

/// The notebook page: a zoomable scroll view with the page in it. Apple Pencil
/// draws; fingers scroll, zoom, and tap with two or three fingers for undo and
/// redo (PEN-04, PEN-05). Until a pencil has been seen, one finger draws too.
///
/// Rendering uses Core Graphics and Core Animation: committed content lives in
/// one bitmap ("dry" layer) that is extended stroke by stroke, and the stroke in
/// progress is drawn above it ("wet" ink, `WetInkLayer`): finished pieces of it
/// stay, and only its tail is redrawn on each input event (#190). A whiteboard
/// (PAG-13) renders only the part around the viewport.
final class InkCanvasView: UIView, UIScrollViewDelegate, UIPencilInteractionDelegate, UIGestureRecognizerDelegate {
    weak var delegate: InkCanvasDelegate?

    /// Measuring only: how much of UIKit's focus pass is the canvas (#261).
    /// UIKit expects the same container on every ask: made once.
    private var timedFocusContainer: UIFocusItemContainer?

    override var focusItemContainer: UIFocusItemContainer? {
        guard FrameClock.shared.isMeasuring, let own = super.focusItemContainer else { return super.focusItemContainer }
        if timedFocusContainer == nil { timedFocusContainer = FrameClock.shared.timedFocusItems(own) }
        return timedFocusContainer
    }

    let scrollView = InkScrollView()
    let pageView = InkPageView()

    // Page flow (PAG-09, #198): the pages below each other in `flowView`,
    // which the scroll view zooms. The live page sits in its slot; the pages
    // around it show as pictures (InkCanvasView+PageFlow.swift).
    let flowView = UIView()
    var flow: NotebookPageFlow?
    var flowPages: [InkPageInfo] = []
    var flowSlotViews: [String: PageSlotView] = [:]
    let flowPageNumber = UILabel()
    var flowNumberHide: DispatchWorkItem?
    /// The view size the page number was last placed for.
    var flowNumberPlacement: CGSize = .zero
    /// The page chip's height when it was last placed: it follows the text size (DS-4).
    var flowNumberHeight: CGFloat = 0
    /// The canvas itself moves the live page (a scroll settled, a pen
    /// touched another page): the view stays where it is.
    var isActivatingFlowPage = false
    /// The app moved the view to a place on the live page (Find, a link,
    /// following): it stays live until the person scrolls.
    var flowKeepsLive = false
    /// The page in view the delegate last heard of, so it hears of each change once, not per frame.
    var flowVisiblePageID: String?
    /// The page the page view shows now.
    var livePageID: String?
    /// The last picture of the page that was live, until the core's picture
    /// catches up with what was written on it.
    var flowSnapshot: (id: String, image: UIImage, size: CGSize)?
    /// Every page's size; the width of the widest.
    var contentSize: CGSize { flow?.size ?? pageTurn.shownSize }
    /// Side by side: where a swipe that lifted comes to rest (content offset x).
    var flowRestX: CGFloat?
    /// Side by side: the page a swipe started on (the one the view was on).
    var flowSwipeFrom: Int?
    /// The largest page: the widest width and the tallest height.
    var largestPage: CGSize {
        guard let slots = flow?.slots, !slots.isEmpty else { return pageTurn.shownSize }
        return CGSize(width: slots.map(\.width).max() ?? 0, height: slots.map(\.height).max() ?? 0)
    }

    private(set) var pageSize = Units.a4
    /// How the live page is shown (PAG-28). The page view keeps `pageSize` and turns about its
    /// center, so its touches reach it in page coordinates.
    private(set) var pageTurn = InkPageTurn(rotation: 0, size: Units.a4)
    private var didFitInitially = false
    /// The fitting zoom at the last layout (page width; side by side the
    /// whole page). A page shown fitting keeps fitting when the view's size
    /// changes (rotation, split view).
    private var lastFit: CGFloat = 0
    private var lastViewportSize: CGSize = .zero
    var fillsPaperWidth = false {
        didSet { if oldValue != fillsPaperWidth { setNeedsLayout() } }
    }

    static func paperMargin(width: CGFloat, fullWidth: Bool) -> CGFloat {
        fullWidth ? 0 : (width > 700 ? Tokens.Spacing.s8 : Tokens.Spacing.s3)
    }

    var inspectorInset: UIEdgeInsets = .zero {
        didSet {
            if inspectorInset != oldValue { setNeedsLayout() }
        }
    }
    private(set) var isWhiteboard = false
    var lumenWhiteboard = LumenFlags.shared.whiteboard
    private var lastBoardSize: CGSize = .zero
    private var pendingFocus: CGPoint?

    /// Half the side of the whiteboard area in points. The core allows
    /// ±500,000 pt; the view keeps to ±100,000 so Core Animation stays precise.
    static let whiteboardExtent: CGFloat = 100_000

    /// Room under the page for the tool tray.
    static let trayClearance: CGFloat = 120

    /// Room under the page for the tool tray, and the zoom window when open.
    private var bottomClearance: CGFloat { Self.trayClearance + (zoomWindow == nil ? 0 : zoomWindowHeight) }

    /// How far the on-screen keyboard reaches over the canvas. It only adds room at the
    /// bottom, so a box being typed in can scroll above the keyboard (HIG: keep the field
    /// being edited in view); it never changes the zoom.
    private var keyboardOverlap: CGFloat = 0

    // Ruler moving (PEN-21): one or two fingers on the ruler.
    private let rulerPan = UIPanGestureRecognizer()
    private let rulerRotate = UIRotationGestureRecognizer()
    private let oneFingerDoubleTap = TimedTapGestureRecognizer()
    private let twoFingerDoubleTap = TimedTapGestureRecognizer()
    private var rulerAngleStart: CGFloat = 0
    private var lastSnappedAngle: CGFloat?
    private lazy var rulerFeedback = UICanvasFeedbackGenerator(view: self)

    /// The zoom window (PEN-26), when it is open.
    private(set) var zoomWindow: ZoomWindowView?

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        scrollView.delegate = self
        scrollView.delaysContentTouches = false
        scrollView.canCancelContentTouches = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.bouncesZoom = true
        let directOnly = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        scrollView.panGestureRecognizer.allowedTouchTypes = directOnly
        // A mouse or trackpad (#197): two-finger scroll and the wheel scroll,
        // a trackpad pinch zooms; a click and drag draws (the touch model's
        // mouse), so pointer clicks never move the page.
        scrollView.panGestureRecognizer.allowedScrollTypesMask = .all
        scrollView.pinchGestureRecognizer?.allowedTouchTypes = directOnly + [NSNumber(value: UITouch.TouchType.indirectPointer.rawValue)]
        scrollView.frame = bounds
        scrollView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addSubview(scrollView)

        pageView.canvas = self
        scrollView.pageView = pageView
        flowView.frame = CGRect(origin: .zero, size: pageSize)
        pageView.frame = CGRect(origin: .zero, size: pageSize)
        flowView.addSubview(pageView)
        scrollView.addSubview(flowView)
        scrollView.contentSize = pageSize
        setUpFlowPageNumber()

        // Settings › Gestures and keyboard › Tap timeout (flow 8).
        let undoTap = TimedTapGestureRecognizer(target: self, action: #selector(twoFingerTap(_:)))
        undoTap.numberOfTouchesRequired = 2
        undoTap.allowedTouchTypes = directOnly
        scrollView.addGestureRecognizer(undoTap)
        let redoTap = TimedTapGestureRecognizer(target: self, action: #selector(threeFingerTap(_:)))
        redoTap.numberOfTouchesRequired = 3
        redoTap.allowedTouchTypes = directOnly
        scrollView.addGestureRecognizer(redoTap)
        // A double tap: with one finger, or with two when one finger draws
        // (the core decides). The two-finger one always waits, so it never
        // undoes twice.
        for (doubleTap, fingers) in [(twoFingerDoubleTap, 2), (oneFingerDoubleTap, 1)] {
            doubleTap.addTarget(self, action: #selector(doubleTapped(_:)))
            doubleTap.numberOfTouchesRequired = fingers
            doubleTap.numberOfTapsRequired = 2
            doubleTap.enforcesTimeout = false
            doubleTap.allowedTouchTypes = directOnly
            doubleTap.delegate = self
            scrollView.addGestureRecognizer(doubleTap)
        }
        undoTap.require(toFail: twoFingerDoubleTap)
        // One finger also scrolls and rests: the page sees its touches as they come.
        oneFingerDoubleTap.delaysTouchesEnded = false
        oneFingerDoubleTap.cancelsTouchesInView = false
        pageView.waitForDoubleTap(oneFingerDoubleTap)

        rulerPan.addTarget(self, action: #selector(moveRuler(_:)))
        rulerPan.allowedTouchTypes = directOnly
        rulerPan.maximumNumberOfTouches = 2
        rulerPan.delegate = self
        rulerRotate.addTarget(self, action: #selector(turnRuler(_:)))
        rulerRotate.allowedTouchTypes = directOnly
        rulerRotate.delegate = self
        scrollView.addGestureRecognizer(rulerPan)
        scrollView.addGestureRecognizer(rulerRotate)

        let pencil = UIPencilInteraction()
        pencil.delegate = self
        addInteraction(pencil)

        updateFingerMode()
    }

    // MARK: - Content

    func show(page: InkPageInfo, strokes: [InkStroke], appearance: CanvasAppearance, content: CanvasPageContent = CanvasPageContent()) {
        let wasWhiteboard = isWhiteboard
        isWhiteboard = page.isWhiteboard
        let size: CGSize
        let origin: CGPoint
        if isWhiteboard {
            let side = 2 * Self.whiteboardExtent
            size = CGSize(width: side, height: side)
            origin = CGPoint(x: -Self.whiteboardExtent, y: -Self.whiteboardExtent)
        } else {
            size = page.size.width > 0 && page.size.height > 0 ? page.size : Units.a4
            origin = .zero
        }
        let oldContent = contentSize
        let oldWidth = largestPage.width
        let samePage = livePageID == page.id
        // The same page shown again keeps its place on screen, also when its
        // slot moved (the reading direction turned the row around).
        let slotBefore = samePage && !isWhiteboard ? pageView.frame.origin : nil
        // A page made live from the flow keeps its picture for a frame (#180).
        let picture = !isActivatingFlowPage || samePage || isWhiteboard ? nil : flowSlotViews[page.id]?.image?.cgImage
        keepFlowSnapshot(leavingFor: page)
        pageSize = size
        pageTurn = InkPageTurn(rotation: isWhiteboard ? 0 : page.rotation, size: size)
        livePageID = page.id
        layOutFlow(around: page, size: pageTurn.shownSize)
        let sizeChanged = largestPage.width != oldWidth || wasWhiteboard != isWhiteboard
            || (isWhiteboard && contentSize != oldContent)
        backgroundColor = appearance.surface
        scrollView.backgroundColor = appearance.surface
        if sizeChanged {
            // Back to zoom 1 first, then resize and re-anchor at the content
            // origin. Resizing under the old page's zoom kept the old center,
            // which put a whiteboard opened from a paper page some 100 000 pt
            // off screen: nothing under the finger, nothing drawn.
            if scrollView.zoomScale != 1 {
                scrollView.minimumZoomScale = min(scrollView.minimumZoomScale, 1)
                scrollView.maximumZoomScale = max(scrollView.maximumZoomScale, 1)
                scrollView.zoomScale = 1
            }
            didFitInitially = false
        }
        placeFlow()
        if let slotBefore, !sizeChanged {
            keepLivePageOnScreen(slotWas: slotBefore)
        }
        pageView.load(
            template: page.template, size: pageSize, origin: origin, whiteboard: isWhiteboard,
            strokes: strokes, content: content, appearance: appearance, picture: picture,
            drawAtFirstFit: !didFitInitially
        )
        if isWhiteboard {
            if lumenWhiteboard, samePage, wasWhiteboard, didFitInitially, !visiblePageRect.isEmpty {
                // A sheet may republish the same page. Keep the point the user was looking at.
                let visible = visiblePageRect
                pendingFocus = CGPoint(x: visible.midX, y: visible.midY)
            } else {
                lastBoardSize = .zero
                pendingFocus = content.focus ?? .zero
            }
        }
        setNeedsLayout()
        if !isWhiteboard {
            // A page opened from elsewhere (the page panel, a link) shows from
            // its top; one the view is already on stays where it is.
            if !isActivatingFlowPage, !samePage {
                if sizeChanged { layoutIfNeeded() }
                if isHorizontalFlow {
                    showLivePageInRow()
                } else {
                    let top = pageView.frame.minY * scrollView.zoomScale - scrollView.contentInset.top
                    scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: top), animated: false)
                }
                // The page number bottom right says the opened page, as the title bar does (PAG-09).
                showFlowPageNumber(for: page.id)
            }
            pageView.refreshSharp()
        }
        updateFlowSlots()
    }

    func apply(_ change: InkPageChange) {
        pageView.apply(change)
    }

    /// M9: brings the page in step with the same page changed in another window.
    func follow(strokes: [InkStroke], objects: [InkObject]) {
        pageView.apply(pageView.changeTo(strokes: strokes, objects: objects))
    }

    func redrawArrivedImages() {
        pageView.redrawArrivedImages()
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
    /// scrolling takes two. In read mode one finger always scrolls.
    func updateFingerMode() {
        let readOnly = delegate?.canvasReadOnly ?? false
        let draws = (delegate?.fingerDraws ?? false) && !readOnly && !(delegate?.canvasAudioTaps ?? false)
        scrollView.panGestureRecognizer.minimumNumberOfTouches = draws ? 2 : 1
        // The core says how many fingers a double tap takes.
        pageView.updateTouchRules()
        oneFingerDoubleTap.isEnabled = pageView.touchState.model.doubleTapFingers == 1
        // In read mode the pen scrolls too (#193), and a click and drag (#197).
        var types = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        if readOnly {
            types.append(NSNumber(value: UITouch.TouchType.pencil.rawValue))
            types.append(NSNumber(value: UITouch.TouchType.indirectPointer.rawValue))
        }
        scrollView.panGestureRecognizer.allowedTouchTypes = types
    }

    var strokeCount: Int { pageView.strokeCount }

    /// The visible part of the page, in page points.
    var visiblePageRect: CGRect {
        let rect = scrollView.convert(scrollView.bounds, to: pageView)
        return rect.offsetBy(dx: pageView.origin.x, dy: pageView.origin.y)
    }

    /// The view point of a page point.
    func viewPoint(ofPage point: CGPoint) -> CGPoint {
        pageView.convert(CGPoint(x: point.x - pageView.origin.x, y: point.y - pageView.origin.y), to: self)
    }

    // MARK: - Layout and zoom

    /// Page width: the widest page fills the view's width.
    private var fitWidthScale: CGFloat {
        let margin = Self.paperMargin(width: bounds.width, fullWidth: fillsPaperWidth && !isHorizontalFlow)
        return max(0.1, (bounds.width - 2 * margin) / largestPage.width)
    }

    /// The zoom a page opens at: page width, or in the horizontal flow the
    /// whole page above the tool tray (PAG-09: fit to screen).
    private var fitScale: CGFloat {
        guard isHorizontalFlow else { return fitWidthScale }
        let height = bounds.height - 2 * Tokens.Spacing.s4 - bottomClearance
        return max(0.1, min(fitWidthScale, height / largestPage.height))
    }

    /// The view fits the live page anew (the page flow changed).
    func refit() {
        didFitInitially = false
        setNeedsLayout()
    }

    /// The core's zoom limits (#179). A zoom left outside them, after a
    /// rotation say, moves inside at once instead of at the next pinch.
    private func setZoomLimits(_ limits: ClosedRange<CGFloat>) {
        scrollView.minimumZoomScale = limits.lowerBound
        scrollView.maximumZoomScale = limits.upperBound
        let zoom = min(limits.upperBound, max(limits.lowerBound, scrollView.zoomScale))
        if didFitInitially, !isZooming, abs(zoom - scrollView.zoomScale) > 0.001 {
            scrollView.zoomScale = zoom
            pageView.updateResolution(zoom: zoom)
        }
    }

    /// Whether a pinch or its bounce is changing the zoom now.
    var isZooming: Bool { scrollView.isZooming || scrollView.isZoomBouncing }

    /// Whether a layout pass sets the zoom to the fit: the first time, and while the view was at
    /// the fit (a new width follows it). Never while the fingers or the bounce zoom: a pinch that
    /// starts at page width is at the fit on its first frames, and a layout pass then (a bar coming
    /// or going) put the zoom back under the fingers, so it jumped (#181).
    static func layoutFitsZoom(atFit: Bool, firstFit: Bool, zooming: Bool) -> Bool {
        firstFit || (atFit && !zooming)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        if isWhiteboard {
            setZoomLimits(pageView.touchState.model.zoomLimits(pageWidth: 1, wholePage: nil))
            scrollView.contentInset = UIEdgeInsets(top: 0, left: 0, bottom: keyboardOverlap, right: 0)
            let size = scrollView.bounds.size
            if lumenWhiteboard, size.width <= 0 || size.height <= 0 { return }
            if !didFitInitially {
                didFitInitially = true
                scrollView.zoomScale = 1
                if lumenWhiteboard {
                    // Centering below synchronously paints the visible tiles. Drawing at
                    // the uncentered origin first would produce an empty first bitmap.
                    pageView.zoomDidChange(1)
                } else {
                    pageView.updateResolution(zoom: 1)
                }
            }
            let previous = lastBoardSize
            if lumenWhiteboard { lastBoardSize = size }
            if let focus = pendingFocus {
                pendingFocus = nil
                center(onPage: focus, animated: false)
            } else if lumenWhiteboard, previous != size, previous != .zero, !isZooming {
                // UIKit has resized the scroll view. Preserve the old center in
                // document coordinates, including when a sheet stops covering it.
                let visible = visiblePageRect
                let zoom = scrollView.zoomScale
                let focus = CGPoint(x: visible.minX + previous.width / (2 * zoom),
                                    y: visible.minY + previous.height / (2 * zoom))
                center(onPage: focus, animated: false)
            }
            zoomWindow?.frame = zoomWindowFrame
            return
        }
        let fit = fitScale
        let wasAtFit = Self.layoutFitsZoom(atFit: abs(scrollView.zoomScale - lastFit) < 0.001, firstFit: !didFitInitially, zooming: isZooming)
        // Keep the same point in the flow under the centre, even when a manual zoom stays fixed.
        let previousSize = lastViewportSize
        lastViewportSize = scrollView.bounds.size
        let zoomBefore = scrollView.zoomScale
        let offset = scrollView.contentOffset
        let previousTop = scrollView.contentInset.top
        let atTop = offset.y <= -previousTop + 1
        lastFit = fit
        setZoomLimits(pageView.touchState.model.zoomLimits(pageWidth: fitWidthScale, wholePage: isHorizontalFlow ? fit : nil))
        let firstFit = !didFitInitially
        if wasAtFit {
            scrollView.zoomScale = fit
            didFitInitially = true
            pageView.updateResolution(zoom: fit)
        }
        centerPage()
        if isHorizontalFlow, firstFit || abs(scrollView.zoomScale - zoomBefore) > 0.001 {
            showLivePageInRow()
        } else if firstFit {
            // The live page's top: a notebook opens at its last page.
            let top = pageView.frame.minY * scrollView.zoomScale - scrollView.contentInset.top
            scrollView.contentOffset = CGPoint(x: -scrollView.contentInset.left + inspectorInset.left, y: top)
        } else if atTop, !isZooming, previousTop != scrollView.contentInset.top, previousSize == lastViewportSize {
            scrollView.contentOffset.y = -scrollView.contentInset.top
        } else if !isHorizontalFlow, !isZooming, previousSize != lastViewportSize {
            let ratio = scrollView.zoomScale / zoomBefore
            let inset = scrollView.contentInset
            let size = scrollView.contentSize
            let x = (offset.x + previousSize.width / 2) * ratio - lastViewportSize.width / 2
            let y = (offset.y + previousSize.height / 2) * ratio - lastViewportSize.height / 2
            scrollView.contentOffset = CGPoint(
                x: max(-inset.left, min(x, size.width + inset.right - lastViewportSize.width)),
                y: atTop ? -inset.top : max(-inset.top, min(y, size.height + inset.bottom - lastViewportSize.height))
            )
        }
        zoomWindow?.frame = zoomWindowFrame
        pageView.refreshSharp()
    }

    private func centerPage() {
        guard !isWhiteboard else { return }
        if isHorizontalFlow, let slots = flow?.slots, let leftmost = slots.min(by: { $0.minX < $1.minX }),
           let rightmost = slots.max(by: { $0.maxX < $1.maxX }) {
            // Side by side: room for the outer pages to rest centred, and the
            // pages centred above the tool tray.
            let zoom = scrollView.zoomScale
            let vertical = max(Tokens.Spacing.s4, (scrollView.bounds.height - bottomClearance - contentSize.height * zoom) / 2)
            scrollView.contentInset = UIEdgeInsets(
                top: max(inspectorInset.top, vertical), left: max(0, (scrollView.bounds.width - leftmost.width * zoom) / 2),
                bottom: vertical + bottomClearance + keyboardOverlap, right: max(0, (scrollView.bounds.width - rightmost.width * zoom) / 2)
            )
            return
        }
        let content = CGSize(width: contentSize.width * scrollView.zoomScale, height: contentSize.height * scrollView.zoomScale)
        let horizontal = max(0, (scrollView.bounds.width - content.width) / 2)
        let vertical = max(fillsPaperWidth ? 0 : Tokens.Spacing.s4, (scrollView.bounds.height - content.height) / 2)
        // Room at the bottom so the last lines can be scrolled above the tool tray.
        let bottom = vertical + bottomClearance + keyboardOverlap
        scrollView.contentInset = UIEdgeInsets(top: max(inspectorInset.top, vertical), left: horizontal + inspectorInset.left,
                                               bottom: bottom, right: horizontal + inspectorInset.right)
    }

    /// Scrolls so the page point is in the middle of the view.
    func center(onPage point: CGPoint, animated: Bool) {
        flowKeepsLive = true
        let zoom = scrollView.zoomScale
        let slot = pageView.frame.origin
        let x = (slot.x + point.x - pageView.origin.x) * zoom - scrollView.bounds.width / 2
        let y = (slot.y + point.y - pageView.origin.y) * zoom - scrollView.bounds.height / 2
        scrollView.setContentOffset(CGPoint(x: x, y: y), animated: animated)
        pageView.viewportDidChange()
    }

    /// Scrolls a page rect into view when it is not, clear of the bars over
    /// the page's top (Find in notebook, flow 5).
    func reveal(pageRect rect: CGRect, topClearance: CGFloat = 140) {
        let visible = visiblePageRect
        guard rect.width > 0, rect.height > 0, visible.height > topClearance + rect.height else { return }
        let clear = CGRect(x: visible.minX, y: visible.minY + topClearance / max(scrollView.zoomScale, 0.01),
                           width: visible.width, height: visible.height - (topClearance + 140) / max(scrollView.zoomScale, 0.01))
        guard !clear.contains(rect) else { return }
        show(pageRect: rect.offsetBy(dx: 0, dy: -topClearance / max(scrollView.zoomScale, 0.01)), animated: true)
    }

    /// Fits a page rect into the view: "Fit content" on a whiteboard, outline jumps.
    func show(pageRect rect: CGRect, animated: Bool) {
        guard rect.width > 0, rect.height > 0 else { return }
        flowKeepsLive = true
        if isWhiteboard {
            let zoom = min(scrollView.maximumZoomScale, max(scrollView.minimumZoomScale,
                min(bounds.width / (rect.width * 1.15), bounds.height / (rect.height * 1.15))))
            scrollView.setZoomScale(zoom, animated: false)
            pageView.updateResolution(zoom: zoom)
            center(onPage: CGPoint(x: rect.midX, y: rect.midY), animated: animated)
        } else {
            let zoom = scrollView.zoomScale
            let y = (pageView.frame.minY + rect.minY) * zoom - scrollView.contentInset.top - Tokens.Spacing.s8
            let maxY = max(0, scrollView.contentSize.height - scrollView.bounds.height + scrollView.contentInset.bottom)
            scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: min(max(-scrollView.contentInset.top, y), maxY)), animated: animated)
        }
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        flowView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        Perf.measure("zoom: frame") {
            centerPage()
            pageView.zoomDidChange(scrollView.zoomScale)
        }
    }

    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
        Perf.measure("zoom: end") {
            flowDidEndZooming()
            pageView.updateResolution(zoom: scale)
            pageView.viewportDidChange()
            reportViewport()
        }
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        Perf.measure("scroll: frame") {
            pageView.viewportDidScroll()
            flowDidScroll()
        }
    }

    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        flowDidSettle()
        pageView.viewportDidChange()
        reportViewport()
    }

    func scrollViewWillEndDragging(
        _ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>
    ) {
        flowWillEndDragging(velocity: velocity, target: targetContentOffset)
    }

    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate, flowMovesToRest() { return }
        flowRestX = nil
        if !decelerate {
            flowDidSettle()
            pageView.viewportDidChange()
            reportViewport()
        }
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        flowDidSettle()
        pageView.viewportDidChange()
        reportViewport()
    }

    // MARK: Follow (SYN-26)

    /// The visible part of the page changed: in page coordinates.
    var onViewportChanged: ((CGRect) -> Void)?
    /// The person moved the page by hand (ends following).
    var onUserMove: (() -> Void)?

    private func reportViewport() {
        let rect = visiblePageRect
        guard rect.width > 0, rect.height > 0 else { return }
        onViewportChanged?(rect)
    }

    /// Shows the part of the page another person sees.
    func show(pageRect rect: CGRect) {
        // In the flow's points, where the scroll view zooms.
        let target = rect.offsetBy(dx: pageView.frame.minX - pageView.origin.x, dy: pageView.frame.minY - pageView.origin.y)
        guard target.width > 0, target.height > 0, !visiblePageRect.equalTo(rect) else { return }
        flowKeepsLive = true
        scrollView.zoom(to: target, animated: true)
    }

    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        flowWillBeginDragging()
        flowKeepsLive = false
        onUserMove?()
    }

    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        if scrollView.pinchGestureRecognizer?.state == .began {
            flowKeepsLive = false
            Perf.measure("zoom: begin") { onUserMove?() }
        }
    }

    // MARK: - Zoom window (PEN-26)

    private var zoomWindowHeight: CGFloat { min(260, bounds.height * 0.32) }

    private var zoomWindowFrame: CGRect {
        CGRect(x: 0, y: bounds.height - zoomWindowHeight - 108, width: bounds.width, height: zoomWindowHeight)
    }

    func setZoomWindow(_ on: Bool) {
        if on, zoomWindow == nil {
            let window = ZoomWindowView(pageView: pageView)
            window.frame = zoomWindowFrame
            let visible = visiblePageRect
            window.place(at: CGPoint(x: visible.minX + 40, y: visible.midY - 20))
            addSubview(window)
            zoomWindow = window
        } else if !on, let window = zoomWindow {
            window.removeFromSuperview()
            zoomWindow = nil
        }
        centerPage()
        pageView.zoomWindowChanged()
    }

    // MARK: - Gestures

    // Taps count only when the core says so: never while the pen writes or
    // just after it lifts (#179).

    @objc private func twoFingerTap(_ tap: TimedTapGestureRecognizer) {
        guard pageView.tapAction(of: tap) == .undo else { return }
        delegate?.canvasUndo()
    }

    @objc private func threeFingerTap(_ tap: TimedTapGestureRecognizer) {
        guard pageView.tapAction(of: tap) == .redo else { return }
        delegate?.canvasRedo()
    }

    @objc private func doubleTapped(_ tap: TimedTapGestureRecognizer) {
        if tap.numberOfTouchesRequired == 1,
           delegate?.canvasDoubleTap(at: pageView.pagePoint(fromView: tap.location(in: pageView))) == true {
            return
        }
        switch pageView.tapAction(of: tap) {
        case .switchZoom:
            switchZoom(around: tap.location(in: flowView))
        case .fitEverything:
            delegate?.canvasFitEverything()
        default:
            break
        }
    }

    /// Page width, or back to the previous zoom, around `point` (flow
    /// points, where the scroll view zooms).
    private func switchZoom(around point: CGPoint) {
        let target = pageView.touchState.model.switchZoom(current: scrollView.zoomScale, pageWidth: fitWidthScale)
        let zoom = min(scrollView.maximumZoomScale, max(scrollView.minimumZoomScale, target))
        guard abs(zoom - scrollView.zoomScale) > 0.001 else { return }
        let size = CGSize(width: scrollView.bounds.width / zoom, height: scrollView.bounds.height / zoom)
        scrollView.zoom(to: CGRect(x: point.x - size.width / 2, y: point.y - size.height / 2,
                                   width: size.width, height: size.height), animated: true)
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        // A double tap while the pen is touching the screen is an accident (PEN-06).
        guard !pageView.isPenDown else { return }
        delegate?.canvasPencilTap()
    }

    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        guard squeeze.phase == .ended, !pageView.isPenDown else { return }
        if let hover = squeeze.hoverPose {
            pageView.hoverPoint = pageView.pagePoint(fromView: pageView.convert(hover.location, from: self))
        }
        delegate?.canvasPencilSqueeze()
    }

    // MARK: Ruler

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // A double tap the core ignores fails, so a finger tap under it still acts.
        if let doubleTap = gestureRecognizer as? TimedTapGestureRecognizer,
           doubleTap === oneFingerDoubleTap || doubleTap === twoFingerDoubleTap {
            return pageView.tapAction(of: doubleTap) != .nothing
        }
        guard gestureRecognizer === rulerPan || gestureRecognizer === rulerRotate else { return true }
        guard delegate?.rulerPose != nil else { return false }
        let point = pageView.pagePoint(fromView: gestureRecognizer.location(in: pageView))
        return pageView.rulerContains(point)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === rulerPan || gestureRecognizer === rulerRotate {
            // A palm resting on the ruler leaves it where it is (ruler T4).
            guard touch.type == .direct else { return true }
            return RulerDrag.fingerMoves(radius: touch.majorRadius) { pageView.touchState.model.isPalmSized(radius: $0) }
        }
        guard gestureRecognizer === oneFingerDoubleTap else { return true }
        // A finger on a text box being edited, a control or an object acts on
        // it at once (a link, tape, a checkbox) instead of waiting for a
        // second tap.
        var view = touch.view
        while let v = view, v !== pageView {
            if v is UITextView || v is UIControl { return false }
            view = v.superview
        }
        return !pageView.hasTapTarget(at: pageView.pagePoint(fromView: touch.location(in: pageView)))
    }

    func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool {
        (a === rulerPan && b === rulerRotate) || (a === rulerRotate && b === rulerPan)
    }

    @objc private func moveRuler(_ pan: UIPanGestureRecognizer) {
        guard var pose = delegate?.rulerPose else { return }
        switch pan.state {
        case .changed:
            // Step by step: turning (around the middle) moves the pose too.
            let t = pan.translation(in: pageView)
            pan.setTranslation(.zero, in: pageView)
            let old = pose
            pose.x += Float(t.x)
            pose.y += Float(t.y)
            // At least 2 cm of it stays on screen (ruler T7).
            if let delegate {
                pose = RulerDrag.limited(from: old, to: pose, visible: visiblePageRect) { delegate.canvasRulerOutline($0) }
            }
            delegate?.canvasRulerMoved(pose)
        default:
            break
        }
    }

    @objc private func turnRuler(_ rotation: UIRotationGestureRecognizer) {
        guard var pose = delegate?.rulerPose, let delegate else { return }
        switch rotation.state {
        case .began:
            rulerAngleStart = CGFloat(pose.angleDeg)
            lastSnappedAngle = nil
        case .changed:
            let raw = rulerAngleStart + rotation.rotation * 180 / .pi
            let snapped = delegate.canvasSnapRulerAngle(raw)
            if abs(snapped - raw) > 0.001 {
                // Snapped to a common angle: a tick on the pencil and the device.
                if lastSnappedAngle != snapped {
                    rulerFeedback.alignmentOccurred(at: rotation.location(in: self))
                }
                lastSnappedAngle = snapped
            } else {
                lastSnappedAngle = nil
            }
            pose = delegate.canvasTurnRuler(pose, to: snapped)
            delegate.canvasRulerMoved(pose)
        default:
            break
        }
    }

    /// A pen stroke snapped to the ruler edge.
    func rulerSnapped(at point: CGPoint) {
        rulerFeedback.alignmentOccurred(at: viewPoint(ofPage: point))
    }

    /// The ruler moved: redraw it.
    func rulerChanged() {
        pageView.drawRuler()
    }

    func mirrorChanged() {
        pageView.drawMirrorAxis()
    }

    // MARK: Text editing

    // MARK: Keyboard (PAG-15: the box being typed in stays in view)

    @objc private func keyboardChanged(_ note: Notification) {
        let overlap: CGFloat
        if note.name == UIResponder.keyboardWillHideNotification {
            overlap = 0
        } else if let end = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue,
                  let window {
            // The keyboard's frame is in screen coordinates; a floating or undocked keyboard that
            // doesn't reach the bottom covers nothing to scroll away from.
            let mine = convert(bounds, to: window.coordinateSpace)
            let keyboard = window.convert(end, from: window.screen.coordinateSpace)
            overlap = keyboard.maxY >= mine.maxY - 1 ? max(0, mine.maxY - keyboard.minY) : 0
        } else {
            overlap = 0
        }
        guard abs(overlap - keyboardOverlap) > 0.5 else {
            revealTextEditor()
            return
        }
        keyboardOverlap = overlap
        setNeedsLayout()
        layoutIfNeeded()
        revealTextEditor()
    }

    /// Scrolls the box or cell being typed in above the keyboard and the tool tray, when it is
    /// under them; only as far as needed.
    func revealTextEditor() {
        guard let editor = pageView.activeTextEditor, keyboardOverlap > 0 else { return }
        let box = scrollView.convert(editor.bounds, from: editor)
        let margin = Tokens.Spacing.s4
        let visibleBottom = scrollView.contentOffset.y + scrollView.bounds.height - keyboardOverlap - margin
        let visibleTop = scrollView.contentOffset.y + margin
        var y = scrollView.contentOffset.y
        if box.maxY > visibleBottom {
            // Keep its top in view when it is taller than the room above the keyboard.
            y += min(box.maxY - visibleBottom, max(0, box.minY - visibleTop))
        } else if box.minY < visibleTop {
            y -= visibleTop - box.minY
        } else {
            return
        }
        let maxY = max(-scrollView.contentInset.top, scrollView.contentSize.height - scrollView.bounds.height + scrollView.contentInset.bottom)
        // The box is on the live page: when the scroll rests, the page the view is on must not become live, or its
        // load ends the typing and drops the new empty box (Duo cover: the keyboard leaves room for the next page's
        // top, batch 3).
        flowKeepsLive = true
        scrollView.setContentOffset(CGPoint(x: scrollView.contentOffset.x, y: min(max(-scrollView.contentInset.top, y), maxY)), animated: true)
    }

    func beginTextEditing(object: InkObject, cell: String?, text: String, frame: CGRect, rightToLeft: Bool) {
        pageView.beginTextEditing(object: object, cell: cell, text: text, frame: frame, rightToLeft: rightToLeft)
    }

    func endTextEditing() {
        pageView.endTextEditing(notify: true)
    }

    var editingObjectID: String? { pageView.editingID }
}

/// The page itself, in page points. Its bounds are the page size, so touch
/// locations are page coordinates whatever the zoom (shifted by `origin` on a
/// whiteboard, whose page points can be negative).
final class InkPageView: UIView, UIEditMenuInteractionDelegate {
    /// Picture files that were there at the last full draw.
    private var drawnAssets: Set<String> = []
    weak var canvas: InkCanvasView?

    private var delegate: InkCanvasDelegate? { canvas?.delegate }

    /// The page point at the view's top left: zero on paper, minus the extent on a whiteboard.
    private(set) var origin: CGPoint = .zero { didSet { objectAXElements = nil } }

    // Layers, bottom to top. All but the content layer live in page points.
    private let contentLayer = CALayer()
    private let dryLayer = CALayer()
    /// The visible part drawn sharp when zoomed in further than the page
    /// bitmap allows (#192), and the page rect it covers.
    private let sharpLayer = CALayer()
    private var sharpContext: CGContext?
    private var sharpRect: CGRect = .zero
    /// M5: dotted underlines under stamped ink and the Follow highlight (AUD-02, AUD-03).
    private let audioLayer = CALayer()
    private let audioMarksLayer = CAShapeLayer()
    /// M5: boxes around the words a search hit found (AUD-14).
    private let searchLayer = CAShapeLayer()
    /// Flow 5: the match Find in notebook is on, ringed in the accent.
    private let currentSearchLayer = CAShapeLayer()
    /// Small card icons at strokes that became flashcards (LRN-06).
    private let cardMarksLayer = CAShapeLayer()
    private let eventsLayer = CALayer()
    private let selectionContentLayer = CALayer()
    private let guidesLayer = CAShapeLayer()
    private let trailLayer = EraserTrailLayer()
    /// The highlighter's fill while it is drawn (PEN-32).
    private let wetLayer = CAShapeLayer()
    private let wetMirrorLayer = CAShapeLayer()
    /// The stroke the pen is drawing and its mirror images (#190).
    private let wetInk = WetInkLayer()
    private let wetMirrorInk = WetInkLayer()
    private var wetStroke: WetInkStroke?
    /// The id the pen's stroke gets when it is committed, made at pen-down: the
    /// wet pencil draws its grain from it (pencil T3).
    private var penStrokeId: String?
    /// The mirror axis the wet ink is drawn with.
    private var wetMirror: InkMirror?
    /// Samples given to `wetStroke` so far.
    private var wetSent = 0
    /// The stroke has followed the ruler: one haptic tick per stroke.
    private var wasRuled = false
    /// Samples drawn into the eraser's trail so far.
    private var trailSent = 0
    private let previewLayer = CAShapeLayer()
    private let rulerLayer = CAShapeLayer()
    private let rulerTicksLayer = CAShapeLayer()
    private let mirrorLayer = CAShapeLayer()
    private let lassoLayer = CAShapeLayer()
    private let selectionBoxLayer = CAShapeLayer()
    /// The selection's count, over its top edge.
    private lazy var selectionTag: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.textColor = .systemBackground
        label.backgroundColor = .label
        label.layer.cornerRadius = 8
        label.layer.cornerCurve = .continuous
        label.clipsToBounds = true
        label.isUserInteractionEnabled = false
        label.isHidden = true
        label.accessibilityIdentifier = "selection.count"
        return label
    }()
    private let cursorLayer = CAShapeLayer()
    private let laserLayer = CAShapeLayer()
    private let laserDotLayer = CAShapeLayer()
    private let zoomBoxLayer = CAShapeLayer()
    /// Other people's pens and strokes in progress (M8, SYN-26).
    private let peersLayer = CALayer()
    /// What each touch on the page is (the core's touch model, ADR 0001).
    let touchState = PageTouchState()
    /// A finger tap on a link, tape or checkbox (PAG-12, PEN-22).
    private let fingerTap = UITapGestureRecognizer()
    /// M10: the fill being drawn and its brush ring (PEN-32), and the live
    /// math answers (AUD-21).
    private var fillStroke: FillStrokeBackend?
    private var fillSent = 0
    private let fillRingLayer = CAShapeLayer()
    let liveMathLayer = LiveMathLayer()
    /// A straight line from this sample on (a held finger with a pen).
    private var straightFrom: Int?
    /// What a held finger did to this gesture (eraser mode, lasso, shapes).
    private var gestureBehavior: FingerBehavior = .nothing
    /// The selection a lasso adds to or takes from.
    private var lassoBase: InkSelection?

    // Content.
    private var template = "blank"
    private var pageSize = Units.a4
    private var whiteboard = false
    private var appearance = CanvasAppearance(page: .white, templateLine: .lightGray, lasso: .systemTeal, surface: .systemBackground) {
        didSet { renderContext.darkPage = appearance.page.isDarkColor }
    }
    private var strokes: [String: InkStroke] = [:]
    /// "Show authors" (SYN-26): stroke id to its author's color (ARGB);
    /// such strokes are drawn in that color. Empty when off.
    var authorColors: [String: UInt32] = [:] {
        didSet { if oldValue != authorColors { renderAll() } }
    }
    private var objects: [String: InkObject] = [:] { didSet { objectAXElements = nil } }
    private var sequence: [String: Int] = [:]
    private var nextSequence = 0
    private var layers: [InkLayer] = []
    private var art: InkTemplateArt?
    private var rtl = false
    private(set) var renderContext = CanvasRenderContext() { didSet { objectAXElements = nil } }
    private var hiddenIDs: Set<String> = [] { didSet { objectAXElements = nil } }
    private(set) var events: [PlannerEventChip] = []
    // M5 replay (AUD-03): items hidden or faded at the playback time, and the
    // ids of stamped ink that gets a dotted underline.
    private var replayHidden: Set<String> = []
    private var replayLooks: [String: InkItemReplay] = [:]
    private var audioMarkIDs: [String] = []
    var audioAccent: UIColor = UIColor(Tokens.Theme.light.colors.accent)

    // The dry bitmap and the page rect it covers.
    private var dryContext: CGContext?
    /// Raised by every load, so a draw put off by `showUntilDrawn` is
    /// dropped once another page loaded.
    private var drawTicket = 0
    /// The page is drawn in the frame after next: `showUntilDrawn` shows the
    /// flow's picture until then, or the end of a zoom shows the bitmap
    /// scaled (#180, #181).
    private var drawPending = false
    /// Raised by every full redraw, so a sharp part put off by
    /// `renderAll(sharpAfterFrame:)` is dropped once the page was drawn again.
    private var sharpTicket = 0
    private var dryImageCache: CGImage?
    private var renderRect: CGRect = .zero
    private var renderScale: CGFloat = 2
    private(set) var zoom: CGFloat = 1

    // Input.
    private var activeTouch: UITouch? {
        // Toasts wait while the pen writes (design/motion.md, rule 4).
        didSet { if InkPen.shared.isDown != (activeTouch != nil) { InkPen.shared.isDown = activeTouch != nil } }
    }
    private var startTime: TimeInterval = 0
    private var samples: [InkSample] = []
    private var strokeStyle = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4)
    private var penStyle = InkPenStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4)
    private var gesture: Gesture = .none
    private var erasedPreview: Set<String> = []
    private var startPoint: CGPoint = .zero
    private var maxTravel: CGFloat = 0
    private var isPencilGesture = false
    /// A pen stroke from the zoom window is down (reported to the touch model).
    private var externalPenDown = false

    // More shapes (PEN-33): the last tap of a shape made point by point, the handles of the one
    // selected shape and the handle being dragged.
    private var lastPointTap: (time: CFTimeInterval, point: CGPoint)?
    private var shapeHandleFrame: ShapeHandleFrame?
    /// The selection was made by circling with the pen (PEN-35): the pen moves it.
    private var circleSelection = false
    private var handleDrag: (stroke: InkStroke, id: String, drag: InkShapeHandleDrag?)?

    // Hold to snap (PEN-18).
    private var holdTimer: Timer?
    /// Asks the core again while a resting finger is not a long press yet (#194, #247).
    private var pressPoll: Timer?
    /// When the pen will have rested long enough.
    private var heldShape: InkShapeFit?

    // Selection.
    private(set) var selection = InkSelection.empty
    private var selectionBounds: CGRect = .null
    private var selectionTransform: CGAffineTransform = .identity
    private var dragStart: CGPoint = .zero
    private var scaleAnchor: CGPoint = .zero
    private var rotateCenter: CGPoint = .zero
    private var rotateStartAngle: CGFloat = 0
    /// The 15° step the rotation handle is on, for one haptic tap per new step (lasso T3).
    private var rotateStep: Int? = 0
    private var snapOffset: CGVector = .zero
    private lazy var editMenu = UIEditMenuInteraction(delegate: self)

    // Laser (PEN-23): points with their time, on this device only.
    private var laserPoints: [(point: CGPoint, time: CFTimeInterval, touch: Int)] = []
    /// Counts laser touches, so two touches within the fade aren't joined by a line (the owner's beta, #170).
    private var laserTouch = 0
    private var laserLink: CADisplayLink?

    // Hover (PEN-06).
    var hoverPoint: CGPoint?

    // Presence (M8): the pen goes to the others; `liveSent` counts the
    // samples of the stroke in progress already reported.
    weak var presence: CollabBackend?
    private var liveSent = 0
    private var liveSentTime: CFTimeInterval = 0
    private var liveStroke = false

    // Text editing.
    private var textEditor: TextBoxEditorView?
    /// The box or cell being typed in, for the canvas to keep it above the keyboard.
    var activeTextEditor: TextBoxEditorView? { textEditor }
    private(set) var editingID: String?
    private(set) var editingCell: String?

    private enum Gesture {
        case none, ink, erase, lasso, move, scale, rotate, shapePanel, text, laser, space, connector, tap
        /// A handle of the selected shape (PEN-33).
        case shapeHandle
    }

    var isPenDown: Bool { activeTouch != nil || gesture != .none }
    var strokeCount: Int { strokes.count }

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
        // Touches never end here once the scene leaves (PEN-31).
        for name in [UIScene.willDeactivateNotification, UIScene.didEnterBackgroundNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(sceneWentAway(_:)), name: name, object: nil)
        }
        layer.shadowColor = UIColor.black.cgColor // ink-native: a UIKit layer shadow, black as every InkDesign shadow
        layer.shadowOpacity = 0.08
        layer.shadowRadius = 12
        layer.shadowOffset = CGSize(width: 0, height: 4)

        let quiet: [String: CAAction] = ["contents": NSNull(), "path": NSNull(), "transform": NSNull(),
                                         "position": NSNull(), "bounds": NSNull(), "hidden": NSNull(),
                                         "sublayerTransform": NSNull(), "opacity": NSNull()]
        contentLayer.anchorPoint = .zero
        contentLayer.position = .zero
        contentLayer.actions = quiet
        layer.addSublayer(contentLayer)
        for sublayer in [dryLayer, sharpLayer, liveMathLayer, audioLayer, audioMarksLayer, searchLayer, currentSearchLayer, cardMarksLayer, eventsLayer, selectionContentLayer, guidesLayer, trailLayer, wetLayer, wetMirrorLayer, wetInk, wetMirrorInk,
                         previewLayer, fillRingLayer, rulerLayer, rulerTicksLayer, mirrorLayer, lassoLayer, selectionBoxLayer,
                         cursorLayer, laserLayer, zoomBoxLayer, peersLayer] {
            sublayer.anchorPoint = .zero
            sublayer.position = .zero
            sublayer.actions = quiet
            contentLayer.addSublayer(sublayer)
        }
        dryLayer.contentsGravity = .resize
        sharpLayer.contentsGravity = .resize
        audioMarksLayer.fillColor = nil
        audioMarksLayer.lineWidth = 1.5
        audioMarksLayer.lineDashPattern = [1.5, 3]
        audioMarksLayer.lineCap = .round
        // The yellow highlighter of the design tokens (ink.hlYellow, #FFE14D).
        searchLayer.fillColor = UIColor(Tokens.Ink.hlYellow).withAlphaComponent(0.35).cgColor
        searchLayer.strokeColor = UIColor(red: 0.85, green: 0.69, blue: 0, alpha: 0.9).cgColor // ink-content: the edge of a found word's highlighter mark on the page
        searchLayer.lineWidth = 1.5
        currentSearchLayer.fillColor = UIColor(red: 1, green: 0.847, blue: 0.302, alpha: 0.4).cgColor // ink-content: the current match's warmer highlighter mark on the page
        currentSearchLayer.lineWidth = 2
        cardMarksLayer.fillColor = UIColor.systemBackground.withAlphaComponent(0.9).cgColor
        cardMarksLayer.strokeColor = UIColor.systemTeal.cgColor // ink-content: the study card marks drawn on the page, one color on every page
        cardMarksLayer.lineWidth = 1.2
        wetLayer.fillRule = .nonZero
        wetMirrorLayer.fillRule = .nonZero
        // The fill's brush width at the pen tip (flow 12, fill A1).
        fillRingLayer.fillColor = nil
        fillRingLayer.strokeColor = UIColor(Tokens.Theme.light.colors.accent).withAlphaComponent(0.9).cgColor
        fillRingLayer.lineWidth = 1.2
        fillRingLayer.lineDashPattern = [4, 4]
        previewLayer.fillColor = nil
        previewLayer.lineCap = .round
        previewLayer.lineJoin = .round
        lassoLayer.fillColor = nil
        lassoLayer.lineWidth = 1.5
        lassoLayer.lineDashPattern = [6, 5]
        selectionBoxLayer.lineWidth = 1.5
        guidesLayer.fillColor = nil
        guidesLayer.lineWidth = 1
        guidesLayer.strokeColor = UIColor.systemPink.cgColor // ink-content: the alignment guides on the page, magenta as drawing apps show them
        cursorLayer.fillColor = nil
        cursorLayer.lineWidth = 1
        // ink-content-begin: the ruler lies on the page as a real ruler, the same on every page
        rulerLayer.fillColor = UIColor(white: 0.97, alpha: 0.82).cgColor
        rulerLayer.strokeColor = UIColor(white: 0.45, alpha: 0.9).cgColor
        rulerLayer.lineWidth = 1
        rulerLayer.shadowOpacity = 0.15
        rulerLayer.shadowRadius = 6
        rulerLayer.shadowOffset = CGSize(width: 0, height: 2)
        rulerTicksLayer.fillColor = nil
        rulerTicksLayer.strokeColor = UIColor(white: 0.2, alpha: 0.9).cgColor
        // ink-content-end
        rulerTicksLayer.lineWidth = 0.6
        mirrorLayer.fillColor = nil
        mirrorLayer.lineDashPattern = [8, 6]
        mirrorLayer.lineWidth = 1
        laserLayer.addSublayer(laserDotLayer)
        zoomBoxLayer.fillColor = nil
        zoomBoxLayer.lineWidth = 1.5

        addInteraction(editMenu)

        let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
        addGestureRecognizer(hover)

        // Finger taps follow links and open tape when fingers don't draw (PAG-12, PEN-22).
        fingerTap.addTarget(self, action: #selector(fingerTapped(_:)))
        fingerTap.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        fingerTap.cancelsTouchesInView = false
        addGestureRecognizer(fingerTap)
        let press = UILongPressGestureRecognizer(target: self, action: #selector(fingerPressed(_:)))
        press.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.direct.rawValue)]
        press.cancelsTouchesInView = false
        // Just past the core's half second, so the core agrees when it fires (#194).
        press.minimumPressDuration = 0.55
        addGestureRecognizer(press)

        // A container: the page itself, then its text boxes and images (UI-20 item 8).
        isAccessibilityElement = false
        summaryElement.accessibilityIdentifier = "editor.canvas"
        summaryElement.accessibilityLabel = L10n.tr("Page")
        summaryElement.accessibilityTraits = .allowsDirectInteraction
        updateAccessibilityValue()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutLayers()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Touches that were down never end here: forget them.
        if window == nil {
            touchState.reset()
            externalPenDown = false
        }
    }

    private func layoutLayers() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentLayer.bounds = bounds
        contentLayer.setAffineTransform(CGAffineTransform(translationX: -origin.x, y: -origin.y))
        dryLayer.frame = renderRect
        layer.shadowPath = whiteboard ? nil : UIBezierPath(rect: bounds).cgPath
        layer.shadowOpacity = whiteboard ? 0 : 0.08
        CATransaction.commit()
    }

    // MARK: Presence (M8, SYN-26)

    private func beginLiveStroke() {
        guard let presence else { return }
        presence.presenceStrokeBegin(color: strokeStyle.argb, width: strokeStyle.width)
        liveStroke = true
        liveSent = 0
        sendLivePoints(now: true)
    }

    /// Sends the new samples to the others, about 30 times a second: more
    /// only costs the network while the pen writes (#190).
    private func sendLivePoints(now: Bool = false) {
        guard liveStroke, let presence, samples.count > liveSent else { return }
        let time = CACurrentMediaTime()
        guard now || time - liveSentTime >= 1.0 / 30 else { return }
        liveSentTime = time
        var points: [Float] = []
        points.reserveCapacity((samples.count - liveSent) * 3)
        for sample in samples[liveSent...] {
            points.append(sample.x)
            points.append(sample.y)
            points.append(sample.pressure)
        }
        liveSent = samples.count
        presence.presenceStrokePoints(points)
    }

    private func endLiveStroke() {
        guard liveStroke else { return }
        sendLivePoints(now: true)
        liveStroke = false
        presence?.presenceStrokeEnd()
    }

    /// Shows where other people's pens are on this page and what they draw.
    func showPeers(_ peers: [CollabPeer]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        peersLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        for peer in peers {
            let color = UIColor(argb: peer.color)
            if let stroke = peer.stroke, stroke.points.count >= 6 {
                let path = UIBezierPath()
                var index = 0
                while index + 2 < stroke.points.count {
                    let point = CGPoint(x: CGFloat(stroke.points[index]), y: CGFloat(stroke.points[index + 1]))
                    if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
                    index += 3
                }
                let line = CAShapeLayer()
                line.path = path.cgPath
                line.strokeColor = UIColor(argb: stroke.color).withAlphaComponent(0.5).cgColor
                line.fillColor = nil
                line.lineWidth = CGFloat(max(stroke.width, 1))
                line.lineCap = .round
                line.lineJoin = .round
                peersLayer.addSublayer(line)
            }
            guard let point = peer.pointer else { continue }
            let dot = CAShapeLayer()
            dot.path = UIBezierPath(ovalIn: CGRect(x: point.x - 5, y: point.y - 5, width: 10, height: 10)).cgPath
            dot.fillColor = color.cgColor
            dot.strokeColor = PeerColor.words(on: color).cgColor
            dot.lineWidth = 1.5
            peersLayer.addSublayer(dot)
            let label = CATextLayer()
            label.string = peer.name
            label.font = UIFont.systemFont(ofSize: 11, weight: .semibold)
            label.fontSize = 11
            label.foregroundColor = PeerColor.words(on: color).cgColor
            label.backgroundColor = color.cgColor
            label.cornerRadius = 3
            label.alignmentMode = .center
            label.contentsScale = window?.screen.scale ?? 2
            let width = (peer.name as NSString).size(withAttributes: [.font: UIFont.systemFont(ofSize: 11, weight: .semibold)]).width + 8
            label.frame = CGRect(x: point.x + 8, y: point.y - 22, width: width, height: 16)
            peersLayer.addSublayer(label)
        }
    }

    /// Page point of a point in this view.
    func pagePoint(fromView point: CGPoint) -> CGPoint {
        CGPoint(x: point.x + origin.x, y: point.y + origin.y)
    }

    // MARK: Content

    func load(
        template: String, size: CGSize, origin: CGPoint, whiteboard: Bool,
        strokes list: [InkStroke], content: CanvasPageContent, appearance: CanvasAppearance,
        picture: CGImage? = nil, drawAtFirstFit: Bool = false
    ) {
        cancelInput()
        endTextEditing(notify: true)
        clearSelection(notify: true)
        drawTicket += 1
        drawPending = false
        self.template = template
        self.pageSize = size
        self.origin = origin
        self.whiteboard = whiteboard
        touchState.model.setWhiteboard(whiteboard)
        self.appearance = appearance
        backgroundColor = appearance.page
        sequence = [:]
        nextSequence = 0
        strokes = [:]
        for stroke in list {
            strokes[stroke.id] = stroke
            sequence[stroke.id] = nextSequence
            nextSequence += 1
        }
        objects = [:]
        for object in content.objects {
            objects[object.id] = object
            sequence[object.id] = nextSequence
            nextSequence += 1
        }
        layers = content.layers
        art = content.art
        rtl = content.rtl
        var render = content.render
        render.openTape = []
        render.editingObject = nil
        render.darkPage = appearance.page.isDarkColor
        render.boardFrameLabels = whiteboard && canvas?.lumenWhiteboard == true
        renderContext = render
        hiddenIDs = []
        events = []
        replayHidden = []
        replayLooks = [:]
        renderContext.replayOpacity = [:]
        audioMarkIDs = []
        audioLayer.sublayers = nil
        audioMarksLayer.path = nil
        renderRect = whiteboard ? .zero : CGRect(origin: .zero, size: size)
        clearSharp()
        applyLayerColors()
        layoutLayers()
        if !whiteboard {
            // Before the canvas has fitted the page, the first layout sets the
            // zoom and draws the page at its scale: drawing it here as well drew
            // it twice while a notebook opened (#183).
            if let picture {
                showUntilDrawn(picture)
            } else if drawAtFirstFit {
                // No bitmap: the layout's `updateResolution` draws the page.
                dryContext = nil
                dryImageCache = nil
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                dryLayer.contents = nil
                CATransaction.commit()
            } else {
                renderAll()
            }
        }
        drawRuler()
        drawMirrorAxis()
        drawEvents()
        updateAccessibilityValue()
        pageIsNew = true
    }

    func updateAppearance(_ appearance: CanvasAppearance) {
        guard appearance != self.appearance else { return }
        self.appearance = appearance
        backgroundColor = appearance.page
        applyLayerColors()
        renderAll()
    }

    /// Layers, art or render lookups changed (layers panel, planner, links).
    func update(layers: [InkLayer]? = nil, art: InkTemplateArt?? = nil, missingLinks: Set<String>? = nil) {
        if let layers { self.layers = layers }
        if let art { self.art = art }
        if let missingLinks { renderContext.missingLinks = missingLinks }
        renderAll()
        if !selection.isEmpty { renderSelectionContent() }
    }

    func setEvents(_ events: [PlannerEventChip]) {
        guard events != self.events else { return }
        self.events = events
        drawEvents()
    }

    private func applyLayerColors() {
        lassoLayer.strokeColor = appearance.lasso.cgColor
        selectionBoxLayer.strokeColor = appearance.lasso.cgColor
        selectionBoxLayer.fillColor = appearance.lasso.withAlphaComponent(0.06).cgColor
        cursorLayer.strokeColor = appearance.lasso.cgColor
        trailLayer.strokeColor = appearance.page.cgColor
        mirrorLayer.strokeColor = appearance.lasso.cgColor
        zoomBoxLayer.strokeColor = appearance.lasso.cgColor
    }

    /// What turns the strokes and objects drawn now into these.
    func changeTo(strokes next: [InkStroke], objects nextObjects: [InkObject]) -> InkPageChange {
        let ids = Set(next.map(\.id))
        let objectIDs = Set(nextObjects.map(\.id))
        var change = InkPageChange()
        change.removed = strokes.keys.filter { !ids.contains($0) }
        change.added = next.filter { strokes[$0.id] != $0 }
        change.removedObjects = objects.keys.filter { !objectIDs.contains($0) }
        change.addedObjects = nextObjects.filter { objects[$0.id] != $0 }
        return change
    }

    func apply(_ change: InkPageChange) {
        guard !change.isEmpty else { return }
        // Text boxes and images are elements of their own: one coming,
        // going or moving changes the layout. Strokes and new text don't.
        let objectsMoved = !change.removedObjects.isEmpty || change.addedObjects.contains { object in
            guard let old = objects[object.id] else { return true }
            return (old.x, old.y, old.w, old.h, old.rot) != (object.x, object.y, object.w, object.h, object.rot)
        }
        let removed = Set(change.removed)
        let removedObjects = Set(change.removedObjects)
        let topZ = currentTopZ
        for id in removed {
            strokes[id] = nil
            sequence[id] = nil
        }
        for id in removedObjects {
            objects[id] = nil
            sequence[id] = nil
        }
        for stroke in change.added {
            if strokes[stroke.id] == nil {
                sequence[stroke.id] = nextSequence
                nextSequence += 1
            }
            strokes[stroke.id] = stroke
        }
        for object in change.addedObjects {
            if objects[object.id] == nil {
                sequence[object.id] = nextSequence
                nextSequence += 1
            }
            objects[object.id] = object
        }
        // A selection whose items changed no longer matches; the editor
        // reselects after its own transforms.
        if !selection.isEmpty, selection.ids.contains(where: { removed.contains($0) || removedObjects.contains($0) }) {
            clearSelection(notify: true)
        }
        // Typing in a text box or note that keeps its place: the page isn't drawing that object
        // while its editor is open, so only the copy and VoiceOver follow, without a redraw.
        if let typing = renderContext.editingObject, !objectsMoved, change.removed.isEmpty, change.added.isEmpty,
           change.addedObjects.map(\.id) == [typing], change.removedObjects.allSatisfy({ $0 == typing }) {
            updateAccessibilityValue()
            return
        }
        if canDrawOnTop(change, topZ: topZ), replayHidden.isEmpty, renderContext.replayOpacity.isEmpty, let ctx = dryContext {
            Perf.measure("pen-up: draw dry") { for stroke in change.added { CanvasRenderer.drawStroke(stroke, in: ctx, context: renderContext) } }
            Perf.measure("pen-up: dry image") { commitDryImage() }
            if let sharp = sharpContext {
                Perf.measure("pen-up: draw sharp") { for stroke in change.added { CanvasRenderer.drawStroke(stroke, in: sharp, context: renderContext) } }
                Perf.measure("pen-up: sharp image") { commitSharpImage() }
            }
        } else {
            Perf.measure("pen-up: render all") { renderAll() }
        }
        if !audioMarkIDs.isEmpty { drawAudioMarks() }
        Perf.measure("pen-up: accessibility value") { updateAccessibilityValue() }
        if objectsMoved { postLayoutChanged() }
    }

    /// Redraws the page when a picture that was missing is now there: a
    /// picture placed on another device shows as a gray box until sync
    /// brings its file (SYN-18).
    func redrawArrivedImages() {
        let arrived = objects.values.contains { object in
            guard let src = object.string("src"), src.hasPrefix("assets/") else { return false }
            let path = renderContext.assetPath(src)
            return !drawnAssets.contains(path) && FileManager.default.fileExists(atPath: path)
        }
        if arrived { renderAll() }
    }

    private var currentTopZ: String {
        var top = ""
        for stroke in strokes.values where stroke.z > top { top = stroke.z }
        for object in objects.values where object.z > top { top = object.z }
        return top
    }

    /// New strokes above everything on the top layer can be drawn on the bitmap
    /// without redrawing the page.
    private func canDrawOnTop(_ change: InkPageChange, topZ: String) -> Bool {
        guard change.removed.isEmpty, change.removedObjects.isEmpty, change.addedObjects.isEmpty, !change.added.isEmpty else { return false }
        let shown = layers.filter(\.isShown).sorted { $0.order < $1.order }
        let top = shown.last
        if let top, top.opacity < 0.999 { return false }
        return change.added.allSatisfy { stroke in
            stroke.style.tool != .highlighter && (stroke.z.isEmpty || stroke.z >= topZ)
                && (shown.count <= 1 || stroke.layer == top?.id || stroke.layer.isEmpty && shown.count == 1)
                && (!whiteboard || renderRect.contains(stroke.bbox))
        }
    }

    /// The page's number and recognized handwriting, for VoiceOver (UI-20).
    /// Only a new page or a new label is news (#200): the value changes
    /// quietly, so nothing is re-read after each stroke.
    func describe(number: Int, count: Int, recognized: String?) {
        let label = PageDescription.label(number: number, count: count)
        let news = pageIsNew || label != summaryElement.accessibilityLabel
        summaryElement.accessibilityLabel = label
        recognizedText = recognized
        updateAccessibilityValue()
        if news {
            pageIsNew = false
            postLayoutChanged()
        }
    }

    private var recognizedText: String?

    /// A page was loaded and VoiceOver has not heard about it yet.
    private var pageIsNew = true

    /// What the page's screen reader actions do: the editor.
    weak var accessibilityCommands: PageAccessibilityCommands?

    /// The page as one element: label, value and the actions on it.
    private lazy var summaryElement = UIAccessibilityElement(accessibilityContainer: self)

    /// Whether the ruler, set square or protractor was on the page at the last draw.
    private var rulerShown = false
    /// The ruler's element for VoiceOver, made once.
    private var rulerAXElement: RulerElement?
    /// Each live math answer's element by line, and each tape strip's by stroke, kept between reads for
    /// the same reason as the ruler's: VoiceOver reads them after the page hands them over, and one made
    /// anew each time and kept by nothing reads as empty.
    private var answerAXElements: [Int: TapeElement] = [:]
    private var tapeAXElements: [String: TapeElement] = [:]
    private var rulerSettle: DispatchWorkItem?

    /// Tells VoiceOver the page's layout changed. Tests count the calls.
    var postLayoutChanged: () -> Void = { InkPageView.postAccessibility(.layoutChanged) }

    /// Where every page posts to VoiceOver by default (the tests count the posts).
    static var postAccessibility: (UIAccessibility.Notification) -> Void = { UIAccessibility.post(notification: $0, argument: nil) }

    /// The stroke count and handwriting. Read when VoiceOver next reaches
    /// the page; no notification.
    private func updateAccessibilityValue() {
        // Settings › Accessibility › Read recognized handwriting aloud (flow 8, UI-20).
        summaryElement.accessibilityValue = PageDescription.value(strokes: strokes.count, recognized: recognizedText,
                                                                  readsHandwriting: AppSettings.shared.readHandwriting)
    }

    /// The text boxes', images' and other objects' elements, made again only when the objects, the
    /// hidden ones, the origin, the render context, the size or the reading direction change: each
    /// read laid every text box out again with Core Text (about 70 ms on the welcome notebook), and
    /// VoiceOver, Voice Control and the UI tests read them often.
    private var objectAXElements: (bounds: CGRect, rtl: Bool, elements: [UIAccessibilityElement])?

    /// The page, then its text boxes and images in reading order, each its
    /// own element with its text or alt text.
    override var accessibilityElements: [Any]? {
        get {
            summaryElement.accessibilityFrameInContainerSpace = bounds
            summaryElement.accessibilityCustomActions = pageActions()
            let rtl = effectiveUserInterfaceLayoutDirection == .rightToLeft
            // The text box or table cell being edited is reachable too.
            let editing: [Any] = textEditor.map { [$0] } ?? []
            return [summaryElement] + rulerElement() + tapeElements() + liveMathElements() + editing + objectElements(rtl: rtl)
        }
        set {}
    }

    private func objectElements(rtl: Bool) -> [UIAccessibilityElement] {
        if let cached = objectAXElements, cached.bounds == bounds, cached.rtl == rtl { return cached.elements }
        let elements = Perf.measure("accessibility: page objects") { () -> [UIAccessibilityElement] in
            // Selected objects live in `hiddenIDs` only so the dry layer doesn't draw them under the
            // floating selection layer; they are still on the page for VoiceOver.
            let items = objects.values.filter { !erasedPreview.contains($0.id) && renderContext.editingObject != $0.id }.compactMap { object -> (CGRect, PageObjectDescription)? in
                if let video = PageVideo(object) {
                    // "Video, 12:14, <title>" (PAG-27).
                    return (object.rect.offsetBy(dx: -origin.x, dy: -origin.y), PageObjectDescription(label: video.accessibilityLabel, isImage: true))
                }
                if let note = StickyNote(object) {
                    // "Sticky note: <first line>, folded" (PAG-26).
                    return (StickyNote.shownRect(object, folded: note.folded).offsetBy(dx: -origin.x, dy: -origin.y),
                            PageObjectDescription(label: note.accessibilityLabel, isImage: false))
                }
                let text = object.kind == .text ? TextBoxLayout.attributed(object, spans: renderContext.markdownSpans).string : nil
                guard let description = PageObjectDescription(kind: object.kind, text: text, alt: object.string("alt")) else { return nil }
                return (itemBounds(of: object).offsetBy(dx: -origin.x, dy: -origin.y), description)
            }
            let ordered = PageObjectDescription.readingOrder(items.map(\.0), rightToLeft: rtl).map { items[$0] }
            return ordered.map { frame, description in
                let element = UIAccessibilityElement(accessibilityContainer: self)
                element.accessibilityFrameInContainerSpace = frame.intersection(bounds).isNull ? frame : frame.intersection(bounds)
                element.accessibilityLabel = description.label
                element.accessibilityTraits = description.isImage ? .image : .staticText
                return element
            }
        }
        objectAXElements = (bounds, rtl, elements)
        return elements
    }

    /// Each tape strip as a button: "Tape, covered", and activating it reveals or covers it
    /// (Tape accessibility). The hidden text is never read.
    func tapeElements() -> [Any] {
        let tapes = strokes.values.filter { $0.style.tool == .tape && !hiddenIDs.contains($0.id) }
            .sorted { ($0.bbox.minY, $0.bbox.minX) < ($1.bbox.minY, $1.bbox.minX) }
        let kept = tapeAXElements
        tapeAXElements = [:]
        return tapes.map { stroke in
            let element = kept[stroke.id] ?? TapeElement(accessibilityContainer: self)
            tapeAXElements[stroke.id] = element
            element.accessibilityIdentifier = "page.tape"
            element.accessibilityLabel = CanvasL10n.tr("Tape")
            element.accessibilityValue = TapeStrip.state(open: renderContext.openTape.contains(stroke.id))
            element.accessibilityTraits = .button
            // At least 44 pt tall, even for a thin strip.
            let box = stroke.bbox.offsetBy(dx: -origin.x, dy: -origin.y)
            element.accessibilityFrameInContainerSpace = box.insetBy(dx: 0, dy: min(0, (box.height - 44) / 2))
            element.onActivate = { [weak self, weak element] in
                self?.toggleTape(stroke.id)
                element?.accessibilityValue = TapeStrip.state(open: self?.renderContext.openTape.contains(stroke.id) == true)
            }
            return element
        }
    }

    /// Each live math answer, "?" or "Loop" as a button: VoiceOver reads it,
    /// and activating it opens its card, as a tap does (AUD-21, HIG Accessibility).
    func liveMathElements() -> [Any] {
        let kept = answerAXElements
        answerAXElements = [:]
        return liveMathLayer.answerRects.map { answer in
            let element = kept[answer.line.line] ?? TapeElement(accessibilityContainer: self)
            answerAXElements[answer.line.line] = element
            element.accessibilityIdentifier = "livemath.answer"
            element.accessibilityLabel = answer.line.line < 0
                ? LumenMathStrings.tr("Review expression") + ", " + LumenMathText.isolated(answer.line.text)
                : MathL10n.format("Answer %@", answer.line.shown)
            element.accessibilityTraits = .button
            // At least 44 pt, even for a short answer.
            let box = answer.rect.offsetBy(dx: -origin.x, dy: -origin.y)
            element.accessibilityFrameInContainerSpace = box.insetBy(dx: min(0, (box.width - 44) / 2), dy: min(0, (box.height - 44) / 2))
            element.onActivate = { [weak self] in
                self?.delegate?.canvasLiveMathTapped(answer.line, rect: answer.rect)
            }
            return element
        }
    }

    /// The ruler, set square or protractor on the page, with its angle (PEN-21).
    private func rulerElement() -> [Any] {
        guard let pose = delegate?.rulerPose else { return [] }
        // One element, kept: VoiceOver holds on to it between reads, so a new one each time
        // would read as empty.
        let element = rulerAXElement ?? RulerElement(accessibilityContainer: self)
        rulerAXElement = element
        guard update(element, to: pose) else { return [] }
        return [element]
    }

    /// The ruler's element at `pose`: its name, its angle and where it is. Also run on every
    /// move, so VoiceOver's frame follows the ruler.
    @discardableResult
    private func update(_ element: RulerElement, to pose: InkRulerPose) -> Bool {
        let body = rulerOutline(pose)
        guard let first = body.first else { return false }
        var box = CGRect(origin: first, size: .zero)
        for p in body.dropFirst() { box = box.union(CGRect(origin: p, size: .zero)) }
        element.accessibilityIdentifier = "editor.ruler"
        // Adjustable: a swipe up or down turns it 15° about its middle (PEN-21, HIG Accessibility).
        element.accessibilityTraits = .adjustable
        element.accessibilityHint = CanvasL10n.tr("Swipe up or down to turn it 15°.")
        element.onTurn = { [weak self] step in
            guard let self, let delegate = self.delegate, let pose = delegate.rulerPose else { return }
            var next = (Double(pose.angleDeg) + step).truncatingRemainder(dividingBy: 360)
            if next < 0 { next += 360 }
            delegate.canvasRulerMoved(delegate.canvasTurnRuler(pose, to: CGFloat(next)))
            UIAccessibility.post(notification: .announcement, argument: RulerLabels.decimal(next, eastern: CanvasSettings.shared.easternDigits) + "°")
        }
        element.accessibilityLabel = switch pose.kind {
        case "setsquare": CanvasL10n.tr("Set square")
        case "protractor": CanvasL10n.tr("Protractor")
        default: CanvasL10n.tr("Ruler")
        }
        var shown = Double(pose.angleDeg).truncatingRemainder(dividingBy: 360)
        if shown < 0 { shown += 360 }
        element.accessibilityValue = RulerLabels.decimal(shown, eastern: CanvasSettings.shared.easternDigits) + "°"
        element.accessibilityFrameInContainerSpace = box.offsetBy(dx: -origin.x, dy: -origin.y)
        return true
    }

    /// Recognize this page (when nothing is recognized yet), undo and redo
    /// (UI-20 items 8 and 10).
    private func pageActions() -> [UIAccessibilityCustomAction] {
        guard let commands = accessibilityCommands else { return [] }
        var actions: [UIAccessibilityCustomAction] = []
        if !strokes.isEmpty, recognizedText?.isEmpty ?? true, commands.canRecognizePage {
            actions.append(UIAccessibilityCustomAction(name: AL.tr("Recognize this page")) { [weak commands] _ in
                commands?.recognizePage()
                return true
            })
        }
        if commands.canUndo {
            actions.append(UIAccessibilityCustomAction(name: L10n.tr("Undo")) { [weak commands] _ in
                commands?.undo()
                return true
            })
        }
        if commands.canRedo {
            actions.append(UIAccessibilityCustomAction(name: L10n.tr("Redo")) { [weak commands] _ in
                commands?.redo()
                return true
            })
        }
        return actions
    }

    func object(_ id: String) -> InkObject? { objects[id] }
    func stroke(_ id: String) -> InkStroke? { strokes[id] }
    var allObjects: [InkObject] { Array(objects.values) }
    var allStrokes: [InkStroke] { Array(strokes.values) }

    /// The box an object takes on the page, with text boxes at their grown height.
    func itemBounds(of object: InkObject) -> CGRect {
        if object.kind == .text, object.h <= 0 {
            let frame = TextBoxLayout.frame(of: object, spans: renderContext.markdownSpans)
            return object.rot == 0 ? frame : frame.applying(object.transform)
        }
        if object.kind == .connector, object.path.count >= 4 {
            return InkGeometry.union(InkGeometry.points(object.path).map { CGRect(x: $0.x - 4, y: $0.y - 4, width: 8, height: 8) })
        }
        return object.bounds
    }

    // MARK: Rendering

    /// The bitmap scale for a zoom level, capped so the bitmap stays under
    /// about 4096 pixels on its long side.
    private func scale(forZoom zoom: CGFloat, size: CGSize) -> CGFloat {
        let screen = max(traitCollection.displayScale, 1)
        let longSide = max(size.width, size.height, 1)
        return min(screen * max(zoom, 0.05), 4096 / longSide)
    }

    func zoomDidChange(_ zoom: CGFloat) {
        self.zoom = zoom
        let lineWidth = 1.5 / max(zoom, 0.01)
        lassoLayer.lineWidth = lineWidth
        selectionBoxLayer.lineWidth = lineWidth
        zoomBoxLayer.lineWidth = lineWidth
        cursorLayer.lineWidth = 1 / max(zoom, 0.01)
        guidesLayer.lineWidth = 1 / max(zoom, 0.01)
        mirrorLayer.lineWidth = 1 / max(zoom, 0.01)
    }

    func updateResolution(zoom: CGFloat) {
        zoomDidChange(zoom)
        let wanted = scale(forZoom: zoom, size: whiteboard ? wantedRenderRect.size : bounds.size)
        if whiteboard {
            renderScale = wanted
            renderRect = wantedRenderRect
            renderAll()
        } else if dryContext == nil {
            renderScale = wanted
            // A page made live from the flow is drawn in a frame of its own,
            // at this scale; drawing it here, in the layout after the page
            // change, put it back in the page change's frame (#180).
            if !drawPending { renderAll() }
        } else if abs(wanted - renderScale) / renderScale > 0.1 {
            // The bitmap shown while the pinch zoomed stays for this frame;
            // the page at the new scale comes in the next, its sharp part in
            // the one after: one piece of work per frame (#181).
            sharpTicket += 1
            drawPending = true
            let ticket = sharpTicket
            FrameClock.shared.inFrameAfterNext { [weak self] in
                guard let self, self.sharpTicket == ticket else { return }
                self.renderScale = self.scale(forZoom: self.zoom, size: self.bounds.size)
                Perf.measure("render: after the zoom") { self.renderAll(sharpAfterFrame: true) }
            }
        } else {
            renderSharp()
        }
        if !selection.isEmpty { renderSelectionContent() }
        updateSelectionBox()
        textEditor?.contentScaleFactor = max(traitCollection.displayScale, 1) * max(zoom, 1)
    }

    /// The visible part of a whiteboard and half of it again on every side.
    private var wantedRenderRect: CGRect {
        guard let canvas else { return CGRect(origin: .zero, size: pageSize) }
        let visible = canvas.visiblePageRect
        return visible.insetBy(dx: -visible.width / 2, dy: -visible.height / 2)
    }

    /// Scrolling a whiteboard: redraw once the viewport leaves the drawn area.
    func viewportDidScroll() {
        // Not while a pinch zooms: the end of the pinch draws once (#192).
        guard whiteboard, let canvas, !canvas.isZooming else { return }
        let visible = canvas.visiblePageRect
        if !renderRect.contains(visible) {
            renderRect = wantedRenderRect
            renderScale = scale(forZoom: zoom, size: renderRect.size)
            renderAll()
        }
        updateZoomBox()
    }

    func viewportDidChange() {
        guard let canvas else { return }
        if whiteboard { viewportDidScroll() }
        refreshSharp()
        delegate?.canvasViewportChanged(canvas.visiblePageRect)
        updateZoomBox()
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

    /// A page made live from the page flow: the picture the flow showed
    /// stays for this frame, and the page is drawn once that frame is on
    /// screen, so the page change is split over two frames (#180). Until
    /// then there is no bitmap to draw on: a stroke ending first, or a zoom,
    /// draws the page at once.
    private func showUntilDrawn(_ picture: CGImage) {
        dryContext = nil
        dryImageCache = picture
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dryLayer.frame = renderRect
        dryLayer.contents = picture
        CATransaction.commit()
        drawTicket += 1
        drawPending = true
        let ticket = drawTicket
        FrameClock.shared.inFrameAfterNext { [weak self] in
            guard let self, self.drawTicket == ticket, self.dryContext == nil else { return }
            Perf.measure("render: after the picture") { self.renderAll() }
        }
    }

    /// Redraws page, template and everything shown, layer by layer. With
    /// `sharpAfterFrame`, the sharp part is drawn once this frame is on
    /// screen (the end of a zoom), so the two are not in one frame.
    private func renderAll(sharpAfterFrame: Bool = false) {
        drawPending = false
        let rect = renderRect
        guard rect.width > 0, rect.height > 0, let ctx = makeContext(size: rect.size, scale: renderScale, opaque: true) else { return }
        ctx.translateBy(x: -rect.minX, y: -rect.minY)
        Perf.measure("render: draw page") { drawPage(in: ctx, rect: rect, clip: whiteboard) }
        dryContext = ctx
        Perf.measure("render: dry image") { commitDryImage() }
        sharpTicket += 1
        guard !whiteboard else { return }
        if sharpAfterFrame {
            let ticket = sharpTicket
            FrameClock.shared.inFrameAfterNext { [weak self] in
                guard let self, self.sharpTicket == ticket else { return }
                Perf.measure("render: sharp after the frame") { self.renderSharp() }
            }
        } else {
            Perf.measure("render: sharp") { renderSharp() }
        }
    }

    // The local background must never change the template synced to other devices.
    static func boardBackground(_ template: String, lumen: Bool) -> String {
        lumen && template == "blank" ? "dotted" : template
    }

    /// Page, template and everything shown in `rect` (page points).
    private func drawPage(in ctx: CGContext, rect: CGRect, clip: Bool) {
        ctx.setFillColor(appearance.page.cgColor)
        ctx.fill(rect)
        let line = appearance.templateLine.cgColor
        if whiteboard {
            let background = Self.boardBackground(template, lumen: LumenFlags.shared.whiteboard)
            CanvasRenderer.drawWhiteboardBackground(background, in: ctx, rect: rect, zoom: zoom, color: line)
        } else {
            PaperTemplate.draw(template, in: ctx, size: pageSize, line: line, rtl: rtl)
        }
        if let art { CanvasRenderer.drawArt(art, in: ctx) }
        let shown = authorColors.isEmpty ? strokes : strokes.mapValues { stroke in
            guard let argb = authorColors[stroke.id] else { return stroke }
            var colored = stroke
            colored.style.color = String(format: "#%06X%02X", argb & 0xff_ffff, (argb >> 24) & 0xff)
            return colored
        }
        let groups = CanvasRenderer.groups(
            strokes: shown, objects: objects, sequence: sequence, layers: layers, hidden: hiddenIDs.union(replayHidden)
        )
        // Ink reaches past its centre line: strokes just outside still count.
        CanvasRenderer.draw(groups, in: ctx, context: renderContext, clip: clip ? rect.insetBy(dx: -64, dy: -64) : nil)
        drawnAssets = Set(objects.values.compactMap { object in
            object.string("src").map { renderContext.assetPath($0) }.flatMap { FileManager.default.fileExists(atPath: $0) ? $0 : nil }
        })
        drawLockBadges(in: ctx)
    }

    /// The page's picture as drawn now (the page flow keeps it while the page
    /// is not live).
    var pageImage: CGImage? { dryImageCache }

    /// The pixels per point the zoom wants on this screen.
    private var wantedScale: CGFloat { max(traitCollection.displayScale, 1) * max(zoom, 0.05) }

    /// The page bitmap is less sharp than the zoom wants.
    private var sharpWanted: Bool { !whiteboard && wantedScale > renderScale * 1.1 }

    /// Draws the sharp part again when the view left it (a scroll, a page
    /// load, a rotation) or the zoom no longer needs it.
    func refreshSharp() {
        // A full redraw in a later frame draws the sharp part too.
        guard !whiteboard, !drawPending else { return }
        let stale = sharpWanted ? !sharpRect.contains(sharpVisibleRect) : sharpContext != nil
        if stale { renderSharp() }
    }

    /// The visible part of the page, in page points.
    private var sharpVisibleRect: CGRect {
        guard let canvas else { return .null }
        return canvas.visiblePageRect.intersection(CGRect(origin: .zero, size: pageSize))
    }

    /// Zoomed in further than the page bitmap allows (its long side stays
    /// under 4096 pixels), the visible part and a margin are drawn sharp on
    /// top. Only when a pinch or scroll ends, never during one (#192).
    private func renderSharp() {
        let visible = sharpVisibleRect
        guard sharpWanted, !visible.isNull, visible.width > 0, visible.height > 0 else { return clearSharp() }
        // A small margin: the bitmap is about the screen's pixels, and copied
        // once per stroke written.
        let rect = visible.insetBy(dx: -visible.width / 10, dy: -visible.height / 10)
            .intersection(CGRect(origin: .zero, size: pageSize))
        let scale = min(wantedScale, 4096 / max(rect.width, rect.height, 1))
        guard scale > renderScale * 1.05, let ctx = makeContext(size: rect.size, scale: scale, opaque: true) else { return clearSharp() }
        ctx.translateBy(x: -rect.minX, y: -rect.minY)
        drawPage(in: ctx, rect: rect, clip: true)
        sharpContext = ctx
        sharpRect = rect
        commitSharpImage()
    }

    private func clearSharp() {
        guard sharpContext != nil || sharpLayer.contents != nil else { return }
        sharpContext = nil
        sharpRect = .zero
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sharpLayer.contents = nil
        CATransaction.commit()
    }

    private func commitSharpImage() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        sharpLayer.frame = sharpRect
        sharpLayer.contents = sharpContext?.makeImage()
        CATransaction.commit()
    }

    private func drawLockBadges(in ctx: CGContext) {
        let icon = SVGPath.parse(InkIcon.lock.pathData)
        for object in objects.values where object.locked && !hiddenIDs.contains(object.id) {
            let box = itemBounds(of: object)
            let size: CGFloat = 12
            var t = CGAffineTransform(translationX: box.maxX - size - 2, y: box.minY + 2).scaledBy(x: size / 24, y: size / 24)
            guard let path = icon.copy(using: &t) else { continue }
            ctx.saveGState()
            ctx.setFillColor(UIColor(white: 1, alpha: 0.85).cgColor) // ink-content: the lock badge drawn on a locked item on the page
            ctx.fillEllipse(in: CGRect(x: box.maxX - size - 4, y: box.minY, width: size + 4, height: size + 4))
            ctx.addPath(path)
            ctx.setStrokeColor(UIColor(white: 0.3, alpha: 1).cgColor) // ink-content: the lock badge drawn on a locked item on the page
            ctx.setLineWidth(1.4)
            ctx.strokePath()
            ctx.restoreGState()
        }
    }

    private func commitDryImage() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        dryLayer.frame = renderRect
        dryImageCache = dryContext?.makeImage()
        dryLayer.contents = dryImageCache
        CATransaction.commit()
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

    /// Opens or closes a tape strip on this device (PEN-22: never stored).
    func toggleTape(_ id: String) {
        if renderContext.openTape.contains(id) {
            renderContext.openTape.remove(id)
        } else {
            renderContext.openTape.insert(id)
        }
        renderAll()
        onTapeChanged?(renderContext.openTape.count)
    }

    /// Opens every tape strip of the page, or closes them all again.
    func setAllTape(open: Bool) {
        renderContext.openTape = open ? Set(strokes.values.filter { $0.style.tool == .tape }.map(\.id)) : []
        renderAll()
        onTapeChanged?(renderContext.openTape.count)
    }

    /// Called with the number of open strips when one opens or closes.
    var onTapeChanged: ((Int) -> Void)?

    var openTapeCount: Int { renderContext.openTape.count }

    /// Calendar events as chips in their day slots (PAG-22): drawn, never stored.
    private func drawEvents() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        eventsLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        for event in events {
            let chip = CALayer()
            chip.frame = event.rect
            chip.backgroundColor = event.color.copy(alpha: 0.16)
            chip.borderColor = event.color
            chip.borderWidth = 0.6
            chip.cornerRadius = 3
            let text = CATextLayer()
            text.frame = event.rect.insetBy(dx: 3, dy: 1).offsetBy(dx: -event.rect.minX, dy: -event.rect.minY)
            text.string = event.time.isEmpty ? event.title : "\(event.time)  \(event.title)"
            text.fontSize = min(9, max(6, event.rect.height - 3))
            text.font = UIFont.systemFont(ofSize: 9, weight: .medium)
            text.foregroundColor = UIColor(white: 0.15, alpha: 1).cgColor // ink-content: a calendar event printed on the planner page
            text.contentsScale = 4
            text.truncationMode = .end
            text.alignmentMode = AppSettings.shared.isRightToLeft ? .right : .left
            chip.addSublayer(text)
            eventsLayer.addSublayer(chip)
        }
        CATransaction.commit()
    }

    // MARK: Touches

    /// Touches at least this wide (major radius, points) are a palm. Fingertips
    /// are usually 10 to 25 pt; the simulator's synthesized touches are about 32.
    /// Palm sensitivity in Settings moves it (flow 8).
    private static var palmRadius: CGFloat { PenInputSettings.palmSize.radius }

    /// The id the touch model knows a stroke from the zoom window by.
    private static let externalPenID = UInt64.max

    /// What touched the page, for the touch model: a click with a mouse or
    /// trackpad is the mouse, which draws (#197). Other touches go on to the
    /// system.
    static func pointer(of type: UITouch.TouchType) -> PageTouchPointer? {
        switch type {
        case .pencil: .pen
        case .direct: .finger
        case .indirectPointer: .mouse
        default: nil
        }
    }

    private static func pointer(of touch: UITouch) -> PageTouchPointer? {
        pointer(of: touch.type)
    }

    /// Hands the rules their settings before a touch or tap counts, so a
    /// change applies at once.
    func updateTouchRules() {
        let readOnly = delegate?.canvasReadOnly == true
        let draws = (delegate?.fingerDraws ?? false) && !readOnly && delegate?.canvasAudioTaps != true
        touchState.model.setRules(PageTouchRules(
            fingerDrawing: draws, palmRadius: Self.palmRadius,
            // Settings › Gestures and keyboard (flow 8).
            undoTap: AppSettings.shared.twoFingerTap, redoTap: AppSettings.shared.threeFingerTap,
            // In read mode nothing draws and the pen scrolls (#193).
            readMode: readOnly,
            holdToShape: CanvasSettings.shared.holdToShape,
            // The writing hand's palm rests next to the pen (PEN-31).
            writingHand: Self.palmSide(for: WritingHandSetting.shared.hand)
        ))
        touchState.model.setWhiteboard(whiteboard)
    }

    /// The hand the touch rules get: the one chosen in Settings, or none while it was never chosen, so the palm area
    /// covers both sides of the pen (a left hand that never said so has its palm left of the tip).
    static func palmSide(for setting: WritingHand?) -> WritingHand? { setting }

    /// A finger tap waits until it is not the first tap of a double tap.
    func waitForDoubleTap(_ doubleTap: UIGestureRecognizer) {
        fingerTap.require(toFail: doubleTap)
    }

    /// What a tap that ends now does (the core's rule).
    func tapAction(of tap: TimedTapGestureRecognizer) -> PageTapAction {
        updateTouchRules()
        let now = CACurrentMediaTime() * 1000
        return touchState.model.tap(
            fingers: tap.numberOfTouchesRequired, taps: tap.numberOfTapsRequired,
            startMS: tap.began.map { $0 * 1000 } ?? now, endMS: now
        )
    }

    /// Whether a finger tap at `point` (page points) acts on something: a live
    /// math answer, a link, an event, tape or an object.
    func hasTapTarget(at point: CGPoint) -> Bool {
        if liveMathLayer.answer(at: point) != nil { return true }
        if art?.hotspots.contains(where: { $0.rect.contains(point) }) == true { return true }
        if events.contains(where: { $0.rect.contains(point) }) { return true }
        let hit = objectHit(at: point)
        // An open sticky note is no target of a single tap: a double tap types in it (PAG-26 T2), so
        // the one-finger double tap must get its touches. A folded note opens on a tap, and a
        // checkbox or link on a note is a target of its own.
        let targets = hit.objects.filter { id in
            guard let object = objects[id], object.isSticky else { return true }
            return StickyNote(object)?.folded != false
        }
        // Ink written while a video played: a finger tap on it plays the video from there (#401), also
        // while the finger draws.
        return !targets.isEmpty || hit.strokes.contains { strokes[$0]?.style.tool == .tape }
            || delegate?.canvasHasVideoTime(at: point) == true
    }

    /// Reports a touch to the touch model and answers what it is; nil for
    /// touches it does not read.
    @discardableResult
    private func report(_ touch: UITouch, _ phase: PageTouchPhase) -> PageTouchMeaning? {
        guard let pointer = Self.pointer(of: touch) else { return nil }
        // An object under a touch that lands: a quick tap on it acts on it.
        let onObject = phase == .down && hasTapTarget(at: pagePoint(fromView: touch.location(in: self)))
        // Window points: the move and palm limits are sizes on the glass.
        return touchState.model.touch(
            id: touchState.id(for: touch), pointer: pointer, phase: phase, at: touch.location(in: nil),
            radius: touch.type == .direct ? touch.majorRadius : nil, timeMS: touch.timestamp * 1000, onObject: onObject
        )
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        updateTouchRules()
        // Before a new touch counts (the pen landing too): forget touches whose end never came here.
        dropLostTouches(event)
        var stroke: UITouch?
        // Two fingers: neither draws (they landed together, or the second took the first one's stroke back).
        var twoFingers = touches.filter { $0.type == .direct }.count >= 2
        // The pen first, so a finger in the same event lands while it writes.
        // A secondary click (right button) draws nothing (#197).
        let secondary = event.map { !$0.buttonMask.isEmpty && $0.buttonMask != .primary } ?? false
        for touch in touches.sorted(by: { $0.type == .pencil && $1.type != .pencil })
        where !(touch.type == .indirectPointer && secondary) {
            // A second finger just after a finger's stroke began: the two scroll or pinch, so the stroke goes, ink
            // and all, before the pan takes the touches.
            if let first = activeTouch, first !== touch,
               Self.secondFingerCancelsStroke(strokeIsFinger: first.type == .direct, landingIsFinger: touch.type == .direct,
                                              sinceStroke: touch.timestamp - startTime) {
                cancelInput()
                twoFingers = true
            }
            let wasHeld = touchState.isHeld
            if report(touch, .down) == .drawingStroke, stroke == nil, activeTouch == nil, !(twoFingers && touch.type == .direct) {
                stroke = touch
            }
            // A finger landing while the pen writes, or one resting when it lands.
            noticeRestingFinger(wasHeld: wasHeld)
        }
        guard let touch = stroke, let delegate else {
            super.touchesBegan(touches, with: event)
            return
        }
        if touch.type == .pencil {
            delegate.canvasDidSeePencil()
            // The fingers scroll: the pen leaves the scroll going and draws nothing (it was stopping the scroll and
            // writing, PEN-04, which Ali met as "it touches the page" while scrolling).
            if !Self.penWrites(scrolling: fingersScroll) {
                super.touchesBegan(touches, with: event)
                return
            }
        }
        activeTouch = touch
        startTime = touch.timestamp
        samples = []
        appendSamples(for: touch, event: event)
        isPencilGesture = touch.type == .pencil
        // Pencil Pro roll turns the calligraphy nib (PEN-06, PEN-28).
        let roll = touch.type == .pencil ? Float(touch.rollAngle * 180 / .pi) : 0
        begin(roll: roll)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let wasHeld = touchState.isHeld
        for touch in touches where touchState.knows(touch) { report(touch, .move) }
        if wasHeld, !touchState.isHeld { heldFingerLetGo() }
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesMoved(touches, with: event)
            return
        }
        appendSamples(for: touch, event: event)
        let predicted = gesture == .ink && PenInputSettings.strokePrediction ? (event?.predictedTouches(for: touch) ?? []).map { self.sample($0) } : []
        move(predicted: predicted)
        if gesture == .ink { Perf.inkChanged(touchTime: touch.timestamp) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let tapped = touchesLifted(touches, .up)
        // A finger that tapped an object acts on it, whatever the tool (#193).
        for touch in tapped where touch !== activeTouch {
            let point = pagePoint(fromView: touch.location(in: self))
            if touch.type == .pencil {
                // Read mode: the pen scrolls, and its tap follows links and
                // opens tape.
                _ = handleTap(at: point)
            } else if delegate?.canvasAudioTaps != true {
                // In replay a finger tap goes to the audio first (fingerTapped).
                _ = tapObjectWithFinger(at: point)
            }
        }
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesEnded(touches, with: event)
            return
        }
        appendSamples(for: touch, event: event)
        finishGesture(objectTap: tapped.contains(touch))
        activeTouch = nil
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        touchesLifted(touches, .cancel)
        guard let touch = activeTouch, touches.contains(touch) else {
            super.touchesCancelled(touches, with: event)
            return
        }
        cancelInput()
    }

    /// Reports the touches that lifted; returns those that tapped an object.
    @discardableResult
    private func touchesLifted(_ touches: Set<UITouch>, _ phase: PageTouchPhase) -> [UITouch] {
        let wasHeld = touchState.isHeld
        var tapped: [UITouch] = []
        var tappedChip = false
        for touch in touches where touchState.knows(touch) {
            let point = touch.location(in: nil)
            // A tap on the chip: a finger's, short and still; a scroll or a palm lifting there is not one.
            let chipTap = phase == .up && touch.type == .direct && touchState.wasTap(touch, at: point, time: touch.timestamp)
                && canvas?.modifierChipContains(windowPoint: point) == true
            let meaning = report(touch, phase)
            if meaning == .objectTap { tapped.append(touch) }
            if chipTap, meaning != .palm { tappedChip = true }
            touchState.forget(touch)
        }
        if wasHeld, !touchState.isHeld { heldFingerLetGo() }
        // A finger tap on the chip turns the held finger off (PEN-31).
        if tappedChip { letGoHeldFinger() }
        return tapped
    }

    // MARK: Lost touches (PEN-31)

    /// Touches the model still has down that UIKit let go of without their end reaching this page are cancelled, so
    /// a held finger never stays: "Straight line" used to stay on after a palm rested while writing, until the
    /// notebook closed. A held finger from another tool lets go too.
    private func dropLostTouches(_ event: UIEvent?) {
        let wasHeld = touchState.isHeld
        let now = event?.timestamp ?? ProcessInfo.processInfo.systemUptime
        touchState.dropLostTouches(alive: event?.allTouches, now: now, keep: externalPenDown ? [Self.externalPenID] : [])
        if touchState.isHeld, let tool = touchState.heldTool, tool != delegate?.activeTool {
            touchState.letGoHeldFinger(atMS: now * 1000)
        }
        if wasHeld, !touchState.isHeld { heldFingerLetGo() }
    }

    /// The held finger lets go without lifting (a tap on the chip, another tool): the pen goes back to its normal
    /// behavior, and the finger counts as a palm until it lifts.
    func letGoHeldFinger() {
        touchState.letGoHeldFinger(atMS: ProcessInfo.processInfo.systemUptime * 1000)
        heldFingerLetGo()
    }

    /// The window's scene went to the background or stopped being active: touches don't end here any more.
    @objc private func sceneWentAway(_ note: Notification) {
        guard let scene = note.object as? UIScene, scene === window?.windowScene else { return }
        // A stroke under way ends through touchesCancelled; the rest is forgotten now.
        if activeTouch == nil, !externalPenDown {
            touchState.reset()
        } else {
            touchState.letGoHeldFinger(atMS: ProcessInfo.processInfo.systemUptime * 1000)
        }
        heldFingerLetGo()
    }

    /// Whether finger scrolling and zooming should wait: the pen is down or
    /// just lifted, a palm rests on the page or a finger is held (the core's
    /// rule).
    var blocksFingerScrolling: Bool {
        touchState.model.scrollBlocked(atMS: CACurrentMediaTime() * 1000)
    }

    // MARK: Held finger (PEN-31)

    /// The second behavior a held finger gives the current tool, or `.nothing`.
    private var heldBehavior: FingerBehavior {
        guard touchState.isHeld else { return .nothing }
        return touchState.behavior
    }

    /// A finger became the held finger: it landed while the pen writes, or
    /// rested still when the pen landed. Only a pen's stroke has a held finger:
    /// next to a finger's own stroke (finger drawing on) a second finger is the
    /// two-finger scroll, not "Straight line" (Ali, 2026-11-24; Android does the
    /// same with !penIsFinger).
    private func noticeRestingFinger(wasHeld: Bool) {
        guard Self.allowsHeldFinger(strokeIsFinger: activeTouch?.type == .direct, externalPen: externalPenDown,
                                    scrolling: fingersScroll) else { return }
        if !wasHeld, let at = touchState.model.heldFinger { fingerHeld(above: at) }
    }

    /// Whether a resting finger may give the stroke its second behavior: not while a finger draws the stroke itself,
    /// and not while the fingers scroll the page. The touch model calls a finger resting until it has moved 10 pt, so
    /// a pen that landed (or grazed the glass) just after a scroll began turned the scrolling finger into a held one:
    /// "Straight line" showed and the stroke came out straight (Ali: "every time I want to scroll, it says straight
    /// line and touches the page"; #182).
    static func allowsHeldFinger(strokeIsFinger: Bool, externalPen: Bool, scrolling: Bool = false) -> Bool {
        !scrolling && (externalPen || !strokeIsFinger)
    }

    /// Whether the scroll view's pan is under way (it has begun and not ended).
    static func scrollUnderway(_ state: UIGestureRecognizer.State) -> Bool {
        state == .began || state == .changed
    }

    /// A pen that lands while the fingers scroll leaves the scroll going and draws nothing until it lifts: the
    /// hand holding the pen grazes the glass while it scrolls (Ali, #182). Before, the pen stopped the scroll and drew.
    static func penWrites(scrolling: Bool) -> Bool {
        !scrolling
    }

    /// With finger drawing on, a second finger that lands within this time of the first finger's stroke makes the two
    /// a scroll or pinch: the first finger's ink is taken back, so no mark is left (as note apps do).
    static let secondFingerWindow: TimeInterval = 0.25

    /// Whether a finger landing now takes back the finger stroke that began `sinceStroke` seconds ago.
    static func secondFingerCancelsStroke(strokeIsFinger: Bool, landingIsFinger: Bool, sinceStroke: TimeInterval) -> Bool {
        strokeIsFinger && landingIsFinger && sinceStroke < secondFingerWindow
    }

    /// The scroll view's pan is under way.
    private var fingersScroll: Bool {
        canvas.map { Self.scrollUnderway($0.scrollView.panGestureRecognizer.state) } ?? false
    }

    /// A finger rests while the pen writes: it gives the pen its second
    /// behavior and shows the chip above `point` (window points).
    private func fingerHeld(above point: CGPoint) {
        guard let delegate else { return }
        let behavior = delegate.fingerModifierSettings.behavior(
            for: delegate.activeTool, fingerDrawing: delegate.fingerDraws, readMode: delegate.canvasReadOnly
        )
        touchState.behavior = behavior
        touchState.heldTool = delegate.activeTool
        guard behavior != .nothing else { return }
        // Settings › Held finger › Show what the pen does.
        if let canvas, CanvasSettings.shared.fingerChip {
            canvas.showModifierChip(behavior, eraser: delegate.eraserMode, above: canvas.convert(point, from: nil))
        }
        if activeTouch != nil { applyModifierMidStroke(behavior) }
    }

    /// The held finger moved away or lifted: the stroke goes on as it was
    /// and the chip fades.
    private func heldFingerLetGo() {
        touchState.behavior = .nothing
        canvas?.hideModifierChip()
    }

    /// A finger landed while the pen was already drawing: the behavior takes
    /// over from that point; a fill takes the whole stroke.
    private func applyModifierMidStroke(_ behavior: FingerBehavior) {
        switch gesture {
        case .ink where heldShape == nil:
            if behavior == .fill, strokeStyle.tool == .highlighter, fillStroke == nil {
                startFill()
            } else if behavior == .straightLine, straightFrom == nil, fillStroke == nil {
                straightFrom = max(0, samples.count - 1)
                holdTimer?.invalidate()
                holdTimer = nil
            }
        case .erase, .shapePanel:
            gestureBehavior = behavior
        default:
            break
        }
    }

    // MARK: Fill within lines (PEN-32)

    private func startFill() {
        guard let delegate, let fill = delegate.canvasBeginFill(at: samples.first?.point ?? startPoint) else { return }
        fillStroke = fill
        fillSent = 0
        holdTimer?.invalidate()
        holdTimer = nil
        wetLayer.fillColor = fillColor(strokeStyle, opacity: InkTools.fillOpacity)
        wetMirrorLayer.path = nil
        clearWetInk()
        updateFill()
    }

    private func updateFill() {
        guard let fill = fillStroke else { return }
        let fresh = samples.dropFirst(fillSent).map(\.point)
        fillSent = samples.count
        let rings = fresh.isEmpty ? fill.outline : fill.add(Array(fresh))
        let r = CGFloat(strokeStyle.width) / 2
        let tip = location
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = InkTools.path(rings)
        fillRingLayer.lineWidth = 1.2 / max(zoom, 0.25)
        fillRingLayer.lineDashPattern = [NSNumber(value: 4 / max(zoom, 0.25)), NSNumber(value: 4 / max(zoom, 0.25))]
        fillRingLayer.path = CGPath(ellipseIn: CGRect(x: tip.x - r, y: tip.y - r, width: 2 * r, height: 2 * r), transform: nil)
        CATransaction.commit()
    }

    /// The samples with a straight line from `straightFrom` to the pen,
    /// snapped to 15° steps (the core's rule, one sample at the end).
    private func straightened(_ points: [InkSample]) -> [InkSample] {
        guard let k = straightFrom else { return points }
        return InkTools.straightenFrom(points, from: k)
    }

    /// The lasso's result, added to or taken from the selection it started
    /// with when a finger was held.
    private func lassoPicked(_ picked: InkSelection) {
        guard let base = lassoBase else {
            if !picked.isEmpty { select(picked) }
            return
        }
        var merged = base
        if gestureBehavior == .removeFromSelection {
            merged.strokes.removeAll { picked.strokes.contains($0) }
            merged.objects.removeAll { picked.objects.contains($0) }
        } else {
            merged.strokes += picked.strokes.filter { !base.strokes.contains($0) }
            merged.objects += picked.objects.filter { !base.objects.contains($0) }
        }
        if merged.isEmpty { clearSelection(notify: true) } else { select(merged) }
    }

    /// Whether a finger touching here should leave the scroll view alone (the ruler).
    func fingerBelongsToRuler(_ point: CGPoint) -> Bool {
        delegate?.rulerPose != nil && rulerContains(pagePoint(fromView: point))
    }

    private func cancelInput() {
        endLiveStroke()
        activeTouch = nil
        samples = []
        holdTimer?.invalidate()
        holdTimer = nil
        heldShape = nil
        fillStroke = nil
        straightFrom = nil
        gestureBehavior = .nothing
        lassoBase = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = nil
        wetMirrorLayer.path = nil
        clearWetInk()
        fillRingLayer.path = nil
        trailLayer.clear()
        lassoLayer.path = nil
        cursorLayer.path = nil
        previewLayer.path = nil
        guidesLayer.path = nil
        CATransaction.commit()
        if gesture == .erase, !erasedPreview.isEmpty {
            erasedPreview = []
            setHidden(Set(selection.ids))
        }
        if gesture == .move || gesture == .scale || gesture == .rotate {
            setSelectionTransform(.identity)
        }
        if gesture == .shapeHandle { endHandleDrag(commit: false) }
        gesture = .none
    }

    private func sample(_ touch: UITouch) -> InkSample {
        let p = pagePoint(fromView: touch.preciseLocation(in: self))
        // Values a touch can't measure go to the core as unknown: pressure and
        // altitude -1, azimuth NaN.
        let pressure: Float
        if touch.type == .pencil, touch.maximumPossibleForce > 0 {
            // A gentle base curve, then this device's pressure curve (PEN-03).
            pressure = PenPressure.pencil(force: touch.force, maximum: touch.maximumPossibleForce)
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
            append(sample(t))
        }
    }

    private func append(_ s: InkSample) {
        if let last = samples.last, last.x == s.x, last.y == s.y, last.tMs == s.tMs { return }
        samples.append(s)
        if let first = samples.first {
            maxTravel = max(maxTravel, hypot(CGFloat(s.x - first.x), CGFloat(s.y - first.y)))
        }
    }

    // MARK: Input from the zoom window

    /// The zoom window writes here in page points (PEN-26).
    func externalBegin(_ sample: InkSample, pencil: Bool, glass: CGPoint? = nil) {
        guard activeTouch == nil, gesture == .none else { return }
        samples = [sample]
        maxTravel = 0
        isPencilGesture = pencil
        begin(roll: 0)
        if pencil, gesture != .none {
            reportExternalPen(.down, at: sample.point, glass: glass)
            // The hold timer started before the touch model knew the pen.
            if gesture == .ink { armHoldTimer() }
        }
    }

    func externalMove(_ new: [InkSample], glass: CGPoint? = nil) {
        guard gesture != .none else { return }
        for s in new { append(s) }
        if externalPenDown, let last = new.last { reportExternalPen(.move, at: last.point, glass: glass) }
        move(predicted: [])
    }

    func externalEnd() {
        reportExternalPen(.up)
        guard gesture != .none else { return }
        finishGesture()
    }

    func externalCancel() {
        reportExternalPen(.cancel)
        cancelInput()
    }

    /// A pen stroke from the zoom window counts as the pen writing here.
    /// Its lift is always reported, so the pen is never left down. `point`
    /// is a page point; the model gets window points like any touch: where
    /// the pencil is on the glass (`glass`, in the zoom window) when known, as
    /// the writing hand's palm rests next to it there (PEN-31).
    private func reportExternalPen(_ phase: PageTouchPhase, at point: CGPoint? = nil, glass: CGPoint? = nil) {
        if phase != .move {
            guard (phase == .down) != externalPenDown else { return }
            externalPenDown = phase == .down
        }
        let wasHeld = touchState.isHeld
        let window = glass ?? point.map { convert(CGPoint(x: $0.x - origin.x, y: $0.y - origin.y), to: nil) } ?? .zero
        _ = touchState.model.touch(
            id: Self.externalPenID, pointer: .pen, phase: phase, at: window, radius: nil,
            timeMS: CACurrentMediaTime() * 1000, onObject: false
        )
        if phase == .down { noticeRestingFinger(wasHeld: wasHeld) }
    }

    // MARK: Gesture core

    private var location: CGPoint { samples.last?.point ?? startPoint }

    private func begin(roll: Float) {
        guard let delegate else { return }
        startPoint = samples.first?.point ?? .zero
        maxTravel = 0
        heldShape = nil
        let readOnly = delegate.canvasReadOnly
        if readOnly {
            // Read mode: only taps, for links, hotspots and tape (PAG-20).
            gesture = .tap
            return
        }
        gestureBehavior = heldBehavior
        straightFrom = nil
        fillStroke = nil
        lassoBase = nil
        switch delegate.activeTool {
        case .pen where circleSelection && !selection.isEmpty && beginOnSelection():
            // A selection the pen made by circling (PEN-35) is moved, scaled and turned by the pen.
            break
        case .pen:
            if circleSelection { clearSelection(notify: true) }
            gesture = .ink
            strokeStyle = delegate.activeStyle
            penStyle = delegate.activePenStyle
            if roll != 0, penStyle.tool == .calligraphy || penStyle.tool == .brush {
                penStyle.nibAngle = (penStyle.nibAngle + roll).truncatingRemainder(dividingBy: 180)
            }
            penStrokeId = StrokeIds.next()
            startWetStroke()
            previewLayer.strokeColor = fillColor(strokeStyle, opacity: 1)
            previewLayer.lineWidth = CGFloat(strokeStyle.width)
            if strokeStyle.tool == .highlighter, delegate.highlighterFills || gestureBehavior == .fill {
                startFill()
                if fillStroke != nil { break }
            }
            if gestureBehavior == .straightLine { straightFrom = 0 }
            updateWet(predicted: [])
            beginLiveStroke()
            armHoldTimer()
        case .eraser:
            gesture = .erase
            erasedPreview = []
            trailSent = 0
            trailLayer.lineWidth = CGFloat(delegate.eraserRadius) * 2
            updateErase(at: startPoint)
        case .lasso:
            let fingerLasso = gestureBehavior == .addToSelection || gestureBehavior == .removeFromSelection
            // The nearest handle wins: the shape's own, or the box's corners and rotation (PEN-33 T12).
            let shapeHit = fingerLasso ? nil : shapeHandleHit(startPoint)
            let shapeDistance = shapeHit == nil ? nil : shapeHandleFrame?.nearestDistance(to: startPoint, reach: 22 / max(zoom, 0.01))
            if let hit = shapeHit, ShapeHandleFrame.shapeHandleWins(shape: shapeDistance, box: boxHandleDistance(startPoint)) {
                // A handle of the selected shape reshapes it (PEN-33).
                gesture = .shapeHandle
                handleDrag = (hit.stroke, hit.id, nil)
            } else if !fingerLasso, !selection.isEmpty, rotateHandleHit(startPoint) {
                gesture = .rotate
                rotateCenter = CGPoint(x: selectionBounds.midX, y: selectionBounds.midY)
                rotateStartAngle = atan2(startPoint.y - rotateCenter.y, startPoint.x - rotateCenter.x)
                rotateStep = 0
            } else if !fingerLasso, !selection.isEmpty, let handle = cornerHandle(at: startPoint) {
                gesture = .scale
                scaleAnchor = handle
                dragStart = startPoint
            } else if !fingerLasso, !selection.isEmpty, selectionBounds.applying(selectionTransform).insetBy(dx: -8, dy: -8).contains(startPoint) {
                gesture = .move
                dragStart = startPoint
                snapOffset = .zero
            } else if gestureBehavior == .addToSelection || gestureBehavior == .removeFromSelection {
                // A held finger: this lasso adds to or takes from the selection.
                lassoBase = selection
                gesture = .lasso
                updateLasso()
            } else {
                clearSelection(notify: true)
                gesture = .lasso
                updateLasso()
            }
        case .shape:
            gesture = .shapePanel
            previewLayer.strokeColor = fillColor(delegate.activeStyle, opacity: 1)
            previewLayer.lineWidth = CGFloat(delegate.activeStyle.width)
        case .text:
            gesture = .text
        case .laser:
            gesture = .laser
            laserTouch += 1
            startLaser()
            addLaserPoint(startPoint)
        case .space:
            gesture = .space
            updateSpace()
        case .connector:
            gesture = .connector
            previewLayer.strokeColor = appearance.lasso.cgColor
            previewLayer.lineWidth = 1.5 / max(zoom, 0.01)
        }
    }

    private func move(predicted: [InkSample]) {
        let point = location
        switch gesture {
        case .ink where fillStroke != nil:
            updateFill()
        case .ink:
            if let fit = heldShape, let delegate {
                // Live adjust: the held shape follows the pen (PEN-18).
                heldShape = delegate.canvasAdjustShape(fit, to: point)
                showShapePreview(heldShape)
            } else {
                updateWet(predicted: predicted)
                sendLivePoints()
            }
        case .erase:
            updateErase(at: point)
        case .lasso:
            updateLasso()
        case .move:
            var dx = point.x - dragStart.x, dy = point.y - dragStart.y
            if CanvasSettings.shared.smartAlignment, let snap = delegate?.canvasSnap(selection, dx: dx, dy: dy) {
                dx = snap.dx
                dy = snap.dy
                showGuides(snap.guides)
            }
            setSelectionTransform(CGAffineTransform(translationX: dx, y: dy))
        case .scale:
            // Corner handles keep the proportions (PEN-13).
            setSelectionTransform(SelectionDrag.cornerScale(anchor: scaleAnchor, from: dragStart, to: point))
        case .rotate:
            // 15° steps, caught within 4°, with a light impact on each new step (PEN-13).
            let raw = atan2(point.y - rotateCenter.y, point.x - rotateCenter.x) - rotateStartAngle
            let snaps = CanvasSettings.shared.snapWhenRotating
            let angle = SelectionDrag.rotation(raw, snaps: snaps)
            let step = snaps ? SelectionDrag.step(of: raw) : nil
            if let step, step != rotateStep { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
            rotateStep = step
            let t = CGAffineTransform(translationX: -rotateCenter.x, y: -rotateCenter.y)
                .concatenating(CGAffineTransform(rotationAngle: angle))
                .concatenating(CGAffineTransform(translationX: rotateCenter.x, y: rotateCenter.y))
            setSelectionTransform(t)
        case .shapePanel where delegate?.canvasDrawsPointShape == true:
            // Point by point: the pen's lift puts the point down (PEN-33).
            break
        case .shapeHandle:
            dragHandle(to: point)
        case .shapePanel:
            // A held finger keeps the proportions (circle, square) or grows from the centre (PEN-31).
            let rect = ShapeDrag.rect(from: startPoint, to: point, behavior: gestureBehavior == .nothing ? heldBehavior : gestureBehavior)
            if rect.width > 2 || rect.height > 2 {
                var shapeRect = rect
                if let kind = currentShapeKind, kind.isLine {
                    // Lines run from where the pen went down to where it is.
                    shapeRect = CGRect(x: startPoint.x, y: startPoint.y, width: point.x - startPoint.x, height: point.y - startPoint.y)
                }
                showShapePreview(delegate?.canvasPanelShape(in: shapeRect))
            }
        case .laser:
            addLaserPoint(point)
        case .space:
            updateSpace()
        case .connector:
            let path = CGMutablePath()
            path.move(to: startPoint)
            path.addLine(to: point)
            setPath(previewLayer, path)
        case .text, .tap, .none:
            break
        }
    }

    /// The panel shape kind the editor uses, for line handling while dragging.
    var currentShapeKind: InkShapeKind?

    /// `objectTap`: the touch model said the pen or finger tapped an object;
    /// nil when the touch did not go through it (the zoom window).
    private func finishGesture(objectTap: Bool? = nil) {
        holdTimer?.invalidate()
        holdTimer = nil
        guard let delegate else { return cancelInput() }
        endLiveStroke()
        let points = samples
        let isTap = maxTravel < 4 && (points.last.map { Double($0.tMs) } ?? 0) < 350
        switch gesture {
        case .ink where fillStroke != nil:
            let fill = fillStroke
            updateFill()
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if let fill, let change = delegate.canvasCommitFill(fill, style: strokeStyle) { apply(change) }
            wetLayer.path = nil
            wetMirrorLayer.path = nil
            clearWetInk()
            fillRingLayer.path = nil
            CATransaction.commit()
            fillStroke = nil
        case .ink:
            if let fit = heldShape {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                apply(delegate.canvasAddShape(fit, style: penStyle))
                previewLayer.path = nil
                wetLayer.path = nil
                wetMirrorLayer.path = nil
                clearWetInk()
                CATransaction.commit()
            } else if objectTap ?? isTap, isPencilGesture ? tapObjectWithPen(at: startPoint)
                        : objectTap == nil ? handleTap(at: startPoint) : tapObjectWithFinger(at: startPoint) {
                // The pen toggles tape and checkboxes, follows links and
                // opens text boxes and cells; a drawing finger acts on the
                // object like any finger (#193).
                clearWet()
            } else {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                Perf.measure("pen-up: commit ink") { commitInk(points) }
                // Cleared in the same transaction as the dry image update, so the
                // stroke never blinks.
                wetLayer.path = nil
                wetMirrorLayer.path = nil
                clearWetInk()
                CATransaction.commit()
            }
            heldShape = nil
        case .erase:
            // A held finger flips the eraser mode while it is held (PEN-31).
            let flip = gestureBehavior == .otherEraser || heldBehavior == .otherEraser
            let partial = (delegate.eraserMode == .precise) != flip
            let change = delegate.canvasErase(path: points, radius: delegate.eraserRadius, partial: partial)
            erasedPreview = []
            let wasHidden = hiddenIDs
            hiddenIDs = Set(selection.ids)
            apply(change)
            // Strokes the preview hid come back when nothing was erased.
            if change.isEmpty, hiddenIDs != wasHidden { renderAll() }
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            trailLayer.clear()
            cursorLayer.path = nil
            CATransaction.commit()
        case .lasso:
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            lassoLayer.path = nil
            CATransaction.commit()
            if isTap {
                // A tap selects what is under it (PAG-19).
                let hit = delegate.canvasHit(at: startPoint, radius: 6 / max(zoom, 0.25))
                if !hit.isEmpty { select(hit) } else { _ = handleTap(at: startPoint) }
            } else if CanvasSettings.shared.lassoRectangle {
                if let picked = delegate.canvasSelect(rect: lassoRect) {
                    lassoPicked(picked)
                } else {
                    let ids = delegate.canvasLasso(polygon: lassoRect.polygon)
                    lassoPicked(InkSelection(strokes: ids))
                }
            } else if points.count >= 3 {
                let polygon = InkGeometry.flatten(points.map(\.point))
                if let picked = delegate.canvasSelect(polygon: polygon) {
                    lassoPicked(picked)
                } else {
                    let ids = delegate.canvasLasso(polygon: polygon)
                    lassoPicked(InkSelection(strokes: ids))
                }
            }
        case .move, .scale, .rotate:
            hideGuides()
            let t = selectionTransform
            let chosen = selection
            if isTap, gesture == .move {
                setSelectionTransform(.identity)
                showEditMenu(at: startPoint)
            } else if gesture == .move, !t.isIdentity, !chosen.isEmpty, let canvas, let flow = canvas.flow,
                      let live = canvas.liveFlowIndex,
                      let drop = SelectionDrag.dropPage(bounds: selectionBounds, moved: t, live: live, slots: flow.slots),
                      drop.page < canvas.flowPages.count {
                // Dragged past the page's edge onto the next or previous page (PEN-13): one undo.
                setSelectionTransform(.identity)
                delegate.canvasMoveSelection(chosen, toPage: canvas.flowPages[drop.page].id, by: drop.transform)
            } else if !t.isIdentity, !chosen.isEmpty {
                let change = delegate.canvasTransform(chosen, by: t)
                selection = .empty  // keep apply() from clearing and notifying
                apply(change)
                let keptStrokes = chosen.strokes.filter { strokes[$0] != nil }
                let keptObjects = chosen.objects.filter { objects[$0] != nil }
                selectionTransform = .identity
                select(InkSelection(strokes: keptStrokes, objects: keptObjects))
            } else {
                setSelectionTransform(.identity)
            }
        case .shapePanel where delegate.canvasDrawsPointShape:
            // Each pen tap adds a point and the shape follows at once (PEN-33, shapes T10).
            let now = CACurrentMediaTime()
            let doubleTap = lastPointTap.map { now - $0.time < 0.35 && hypot($0.point.x - location.x, $0.point.y - location.y) < 22 } ?? false
            lastPointTap = doubleTap ? nil : (now, location)
            let fit = delegate.canvasPointShapeTap(at: location, doubleTap: doubleTap)
            showPointShape(fit, points: delegate.canvasPointShapePoints)
        case .shapePanel:
            if let fit = currentPreviewFit {
                apply(delegate.canvasAddShape(fit, style: delegate.activePenStyle))
            }
            clearPreview()
        case .shapeHandle:
            endHandleDrag(commit: true)
        case .text:
            let hit = delegate.canvasHit(at: startPoint, radius: 6 / max(zoom, 0.25))
            let width: CGFloat? = maxTravel > 40 ? abs(location.x - startPoint.x) : nil
            if isTap, !hit.isEmpty, handleTap(at: startPoint) {
                break
            }
            delegate.canvasTextTap(at: width == nil ? startPoint : CGPoint(x: min(startPoint.x, location.x), y: startPoint.y), hit: hit, width: width)
        case .tap:
            if isTap { _ = handleTap(at: startPoint) }
        case .laser:
            break
        case .space:
            let dy = location.y - startPoint.y
            clearPreview()
            if abs(dy) > 4 { delegate.canvasInsertSpace(y: startPoint.y, dy: dy) }
        case .connector:
            clearPreview()
            if maxTravel > 10 { delegate.canvasConnect(from: startPoint, to: location) }
        case .none:
            break
        }
        samples = []
        gesture = .none
        straightFrom = nil
        gestureBehavior = .nothing
        lassoBase = nil
    }

    private func clearWet() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = nil
        wetMirrorLayer.path = nil
        clearWetInk()
        previewLayer.path = nil
        fillRingLayer.path = nil
        CATransaction.commit()
    }

    /// Tape, hotspots, events and the editor's links and checkboxes.
    private func handleTap(at point: CGPoint) -> Bool {
        guard let delegate else { return false }
        // Tape first: a strip lies over everything under it, live math answers included, so a tap on it reveals or
        // covers it rather than opening what it hides (the owner's beta, #169).
        let hit = delegate.canvasHit(at: point, radius: 6 / max(zoom, 0.25))
        if let tape = hit.strokes.reversed().first(where: { strokes[$0]?.style.tool == .tape }) {
            toggleTape(tape)
            return true
        }
        if let answer = liveMathLayer.answer(at: point) {
            // Live math: the answer card or the error card (AUD-21).
            delegate.canvasLiveMathTapped(answer.line, rect: answer.rect)
            return true
        }
        if let art {
            for hotspot in art.hotspots where hotspot.rect.contains(point) {
                delegate.canvasOpenPage(hotspot.pageID)
                return true
            }
        }
        if let event = events.first(where: { $0.rect.contains(point) }) {
            delegate.canvasEventTapped(event)
            return true
        }
        return delegate.canvasTap(at: point, hit: hit)
    }

    /// The core's hit at `point`, plus a text box that grows with its text:
    /// the core knows only its top edge, the page its measured height.
    private func objectHit(at point: CGPoint) -> InkSelection {
        guard let delegate else { return .empty }
        let radius = 6 / max(zoom, 0.25)
        var hit = delegate.canvasHit(at: point, radius: radius)
        if hit.objects.isEmpty, let text = objects.values
            .filter({ $0.kind == .text && $0.h <= 0 && !$0.locked && !hiddenIDs.contains($0.id) })
            .filter({ itemBounds(of: $0).insetBy(dx: -radius, dy: -radius).contains(point) })
            .max(by: { $0.z < $1.z }) {
            hit.objects = [text.id]
        }
        return hit
    }

    /// The pen tapped an object: tape, checkboxes and links as `handleTap`,
    /// and a text box or table cell opens for typing, whatever the tool
    /// (Text T2, Table T2). Not in read mode. Returns whether anything happened.
    @discardableResult
    func tapObjectWithPen(at point: CGPoint) -> Bool {
        guard let delegate else { return false }
        if handleTap(at: point) { return true }
        guard !delegate.canvasReadOnly else { return false }
        let hit = objectHit(at: point)
        guard hit.objects.contains(where: { objects[$0]?.kind == .text || objects[$0]?.kind == .table }) else { return false }
        delegate.canvasTextTap(at: point, hit: hit, width: nil)
        return true
    }

    /// A finger tapped an object (#193): it acts on it whatever the tool. It
    /// edits a text box or table cell, follows a link, toggles a checkbox or
    /// tape and selects an image; other objects get what the tool does with
    /// a tap. Returns whether anything happened.
    @discardableResult
    private func tapObjectWithFinger(at point: CGPoint) -> Bool {
        guard let delegate else { return false }
        if handleTap(at: point) { return true }
        guard !delegate.canvasReadOnly else { return false }
        let hit = objectHit(at: point)
        let tapped = hit.objects.compactMap { objects[$0] }
        if tapped.contains(where: { $0.kind == .text || $0.kind == .table }) {
            delegate.canvasTextTap(at: point, hit: hit, width: nil)
            return true
        }
        if let image = tapped.last(where: { $0.kind == .image }) {
            select(InkSelection(objects: [image.id]))
            return true
        }
        switch delegate.activeTool {
        case .text, .lasso:
            toolTap(at: point)
            return true
        default:
            return false
        }
    }

    private func commitInk(_ points: [InkSample]) {
        guard let delegate else { return }
        var input = straightened(points)
        // Tape goes straight unless it is drawn freehand (PEN-22).
        if penStyle.tool == .tape {
            input = TapeStrip.points(points, freehand: CanvasSettings.shared.tapeFreehand)
        }
        let id = penStrokeId
        penStrokeId = nil
        if let change = delegate.canvasCommit(style: penStyle, points: input, strokeId: id) {
            apply(change)
        } else if let stroke = delegate.canvasCommitStroke(style: strokeStyle, points: input) {
            apply(InkPageChange(added: [stroke], removed: []))
        }
    }

    // MARK: Ink

    /// Starts the wet ink of a pen stroke (#190).
    private func startWetStroke() {
        guard let delegate else { return }
        wetStroke = delegate.canvasWetStroke(style: strokeStyle)
        wetSent = 0
        wetMirror = delegate.mirrorAxis
        let color = fillColor(strokeStyle, opacity: StubGeometry.opacity(for: strokeStyle.tool) * penStyle.opacity)
        // The pencil's grain while it is written (pencil T3): the grain of the id the stroke keeps.
        // Mirror images show the same grain mirrored; once kept, each has its own.
        let grain = strokeStyle.tool == .pencil ? penStrokeId.map(PencilGrain.seed) : nil
        wetInk.begin(color: color, transforms: [.identity], grainSeed: grain)
        wetMirrorInk.begin(color: color, transforms: wetMirror.map { StubCanvasMath.mirrorTransforms($0) } ?? [], grainSeed: grain)
    }

    private func clearWetInk() {
        wetStroke = nil
        wetSent = 0
        wasRuled = false
        wetInk.clear()
        wetMirrorInk.clear()
    }

    /// The end of the straight line a held finger draws from `straightFrom`
    /// on, snapped to 15° steps; nil before the pen has moved on from there.
    private func straightTail() -> InkSample? {
        guard let k = straightFrom, k < samples.count - 1, let last = samples.last else { return nil }
        let end = InkTools.snapStraight(from: samples[k].point, to: last.point)
        var tail = last
        tail.x = Float(end.x)
        tail.y = Float(end.y)
        return tail
    }

    /// Draws the new samples. Only they go to the wet stroke, so the work per
    /// event stays the same however long the stroke gets (#190).
    private func updateWet(predicted: [InkSample]) {
        guard let delegate else { return }
        // The mirror changed while the pen is down: draw the stroke again.
        if wetStroke == nil || delegate.mirrorAxis != wetMirror { startWetStroke() }
        // A straight line: the samples up to its start stay, its end is drawn
        // like a prediction.
        let end = straightFrom.map { min($0 + 1, samples.count) } ?? samples.count
        let guess = straightFrom == nil ? predicted : (straightTail().map { [$0] } ?? [])
        if wetSent > end {
            // The line starts before what was drawn: draw it again.
            wetStroke = delegate.canvasWetStroke(style: strokeStyle)
            wetSent = 0
            wetInk.removePieces()
            wetMirrorInk.removePieces()
        }
        guard let wetStroke else { return }
        let update = wetStroke.add(wetSent < end ? Array(samples[wetSent..<end]) : [], predicted: guess)
        wetSent = end
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetInk.apply(update)
        wetMirrorInk.apply(update)
        var ruled: [InkSample]?
        if let pose = delegate.rulerPose, let first = samples.first {
            // Near the ruler the line follows its edge (PEN-21), by the core's
            // rule, so it ends where the commit puts it.
            let line = delegate.canvasRulerStroke((samples + guess).map(\.point), along: pose)
            if line.count >= 2 {
                ruled = line.map { p in
                    var sample = first
                    sample.x = Float(p.x)
                    sample.y = Float(p.y)
                    return sample
                }
                // One tick per stroke, the first time it follows the ruler.
                if !wasRuled { canvas?.rulerSnapped(at: location) }
                wasRuled = true
            }
        }
        let path = ruled.map { delegate.canvasOutline(style: strokeStyle, points: $0) }.flatMap { $0.count >= 6 ? InkGeometry.path(outline: $0) : nil }
        for layer in [wetInk, wetMirrorInk] {
            layer.piecesHidden = ruled != nil
            if ruled != nil { layer.setLive(path: path) }
        }
        CATransaction.commit()
    }

    /// Hold to shape (PEN-18, #196): one timer per stroke, set by the core's
    /// touch model, which says when the drawing stroke has rested at its end
    /// long enough. Moving on only moves that moment; a scroll never gets
    /// here, and tape, a straight line and a fill don't become shapes.
    private func armHoldTimer() {
        holdTimer?.invalidate()
        holdTimer = nil
        guard penStyle.tool != .tape, straightFrom == nil, fillStroke == nil,
              let wait = touchState.model.shapeHoldIn(atMS: CACurrentMediaTime() * 1000) else { return }
        holdTimer = Timer.scheduledTimer(withTimeInterval: max(wait, 16) / 1000, repeats: false) { [weak self] _ in
            guard let self, self.gesture == .ink, self.heldShape == nil else { return }
            if self.samples.count > 4, self.touchState.model.shapeHoldIn(atMS: CACurrentMediaTime() * 1000) == 0 {
                self.holdTimer = nil
                self.holdElapsed()
            } else {
                self.armHoldTimer()
            }
        }
    }

    private func holdElapsed() {
        // Not while a held finger straightens the stroke (PEN-18 with PEN-31): the straight line keeps its 15° snap.
        guard gesture == .ink, heldShape == nil, straightFrom == nil, let delegate else { return }
        if fillStroke == nil, straightFrom == nil, let picked = delegate.canvasCircleToLasso(style: penStyle, points: samples) {
            circleSelected(picked)
            return
        }
        guard let fit = delegate.canvasRecognizeShape(style: penStyle, points: samples) else { return }
        heldShape = fit
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = nil
        wetMirrorLayer.path = nil
        clearWetInk()
        CATransaction.commit()
        showShapePreview(fit)
    }

    /// Circle to lasso (PEN-35): the held loop selects what it holds. The loop's ink goes without
    /// a trace (nothing to undo), the box and the lasso's menu come as after a lasso loop, with the
    /// same light impact as hold to shape's snap. The rest of the touch does nothing.
    private func circleSelected(_ picked: InkSelection) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        endLiveStroke()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wetLayer.path = nil
        wetMirrorLayer.path = nil
        clearWetInk()
        previewLayer.path = nil
        CATransaction.commit()
        samples = []
        gesture = .none
        straightFrom = nil
        gestureBehavior = .nothing
        select(picked)
        circleSelection = !selection.isEmpty
    }

    private var currentPreviewFit: InkShapeFit?

    private func showShapePreview(_ fit: InkShapeFit?) {
        currentPreviewFit = fit
        guard let fit, fit.outline.count >= 4 else {
            setPath(previewLayer, nil)
            return
        }
        let points = InkGeometry.points(fit.outline)
        let path = CGMutablePath()
        path.addLines(between: points)
        setPath(previewLayer, path)
    }

    private func clearPreview() {
        currentPreviewFit = nil
        setPath(previewLayer, nil)
    }

    // MARK: More shapes (PEN-33)

    /// The shape made point by point so far, with a dot on each point so the first one can be found
    /// again to close it (shapes T10). Nil and no points: nothing.
    func showPointShape(_ fit: InkShapeFit?, points: [CGPoint]) {
        currentPreviewFit = nil
        guard !points.isEmpty else {
            lastPointTap = nil
            setPath(previewLayer, nil)
            return
        }
        if let delegate {
            previewLayer.strokeColor = fillColor(delegate.activeStyle, opacity: 1)
            previewLayer.lineWidth = CGFloat(delegate.activeStyle.width)
        }
        let path = CGMutablePath()
        if let fit, fit.outline.count >= 4 {
            path.addLines(between: InkGeometry.points(fit.outline))
        }
        let r = max(previewLayer.lineWidth, 3 / max(zoom, 0.01))
        for p in points {
            path.addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
        }
        setPath(previewLayer, path)
    }

    /// The selected shape's handle under `point`: a 44 pt target around each (HIG).
    private func shapeHandleHit(_ point: CGPoint) -> (stroke: InkStroke, id: String)? {
        guard let frame = shapeHandleFrame, selectionTransform.isIdentity, !selectionIsLocked, let delegate,
              selection.strokes.count == 1, let stroke = strokes[selection.strokes[0]],
              let id = delegate.canvasShapeHandle(of: stroke, frame: frame, at: point, radius: 22 / max(zoom, 0.01))
        else { return nil }
        return (stroke, id)
    }

    /// The shape follows the handle; a pie's 5 % steps and a wave's quarter waves tap lightly.
    private func dragHandle(to point: CGPoint) {
        guard let current = handleDrag, let frame = shapeHandleFrame, let delegate else { return }
        let all = touchState.isHeld
        guard let drag = delegate.canvasDragShapeHandle(of: current.stroke, frame: frame, id: current.id, to: point, all: all) else { return }
        if let before = current.drag, before.valueKind != "none", before.valueKind != "cornerRadius", before.value != drag.value {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        handleDrag = (current.stroke, current.id, drag)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionContentLayer.isHidden = true
        previewLayer.strokeColor = fillColor(current.stroke.style, opacity: 1)
        previewLayer.lineWidth = CGFloat(current.stroke.style.width)
        let outline = frame.pageOutline(drag.fit)
        let path = CGMutablePath()
        if outline.count >= 4 { path.addLines(between: InkGeometry.points(outline)) }
        previewLayer.path = path
        CATransaction.commit()
        updateSelectionBox()
        if let label = drag.label { showHandleValue(label, near: point) }
    }

    /// "60 % · 40 %" or "Corner 40" next to the pen, in the selection's tag.
    private func showHandleValue(_ text: String, near point: CGPoint) {
        let label = selectionTag
        label.text = text
        label.accessibilityLabel = text
        let font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 12, weight: .medium), maximumPointSize: 17)
        label.font = font
        let size = (text as NSString).size(withAttributes: [.font: font])
        let tagSize = CGSize(width: ceil(size.width) + 20, height: ceil(size.height) + 10)
        let scale = 1 / max(zoom, 0.01)
        label.transform = .identity
        label.bounds = CGRect(origin: .zero, size: tagSize)
        label.transform = CGAffineTransform(scaleX: scale, y: scale)
        label.center = CGPoint(x: point.x, y: point.y - (32 + tagSize.height / 2) * scale)
        label.isHidden = false
        if label.superview == nil { addSubview(label) }
        bringSubviewToFront(label)
        UIAccessibility.post(notification: .announcement, argument: text)
    }

    /// The handle let go: the new shape in one undo step, and the shape stays selected.
    private func endHandleDrag(commit: Bool) {
        let ended = handleDrag
        handleDrag = nil
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        previewLayer.path = nil
        selectionContentLayer.isHidden = false
        CATransaction.commit()
        guard commit, let ended, let fit = ended.drag?.fit, let delegate else {
            updateSelectionBox()
            return
        }
        let change = delegate.canvasReshape(ended.stroke.id, fit: fit)
        selection = .empty  // keep apply() from clearing and notifying
        apply(change)
        select(InkSelection(strokes: strokes[ended.stroke.id] == nil ? [] : [ended.stroke.id]))
    }

    private func setPath(_ layer: CAShapeLayer, _ path: CGPath?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.path = path
        CATransaction.commit()
    }

    // MARK: Eraser

    /// Moves the eraser on. Only the new samples are drawn and tested (#190).
    private func updateErase(at location: CGPoint) {
        guard let delegate else { return }
        let radius = CGFloat(delegate.eraserRadius)
        let fresh = samples.dropFirst(trailSent).map(\.point)
        trailSent = samples.count
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        cursorLayer.path = CGPath(ellipseIn: CGRect(x: location.x - radius, y: location.y - radius,
                                                    width: 2 * radius, height: 2 * radius), transform: nil)
        if delegate.eraserMode == .precise {
            trailLayer.add(fresh)
        }
        CATransaction.commit()

        if delegate.eraserMode == .wholeStroke, !fresh.isEmpty {
            // Preview: strokes the eraser touched disappear right away; the core
            // erases them all in one step when the pen lifts. The filter (PEN-11)
            // is checked here too, so the preview matches.
            let filter = CanvasSettings.shared.eraserFilter
            let reach = fresh.reduce(CGRect.null) { $0.union(CGRect(origin: $1, size: .zero)) }.insetBy(dx: -radius, dy: -radius)
            var newlyHit = false
            for (id, stroke) in strokes where !erasedPreview.contains(id) && !hiddenIDs.contains(id) {
                // The box holds the stroke's centerline; its edge can be up
                // to 2.2 widths out (a tilted pencil).
                let edge = CGFloat(stroke.style.width) * 2.2
                guard stroke.bbox.insetBy(dx: -edge, dy: -edge).intersects(reach) else { continue }
                guard Self.passes(stroke, filter) else { continue }
                if fresh.contains(where: { InkGeometry.outline(stroke.outline, isWithin: radius, of: $0) }) {
                    erasedPreview.insert(id)
                    newlyHit = true
                }
            }
            if newlyHit { setHidden(erasedPreview.union(selection.ids)) }
        }
    }

    static func passes(_ stroke: InkStroke, _ filter: InkEraseFilter) -> Bool {
        if let color = filter.color, InkColor.normalized(stroke.style.color) != InkColor.normalized(color) { return false }
        if let layer = filter.layer, stroke.layer != layer { return false }
        if stroke.style.tool == .tape { return filter.tape }
        if stroke.shape != nil { return filter.shapes }
        if stroke.style.tool == .highlighter { return filter.highlights }
        return filter.ink
    }

    // MARK: Laser (PEN-23)

    private func startLaser() {
        guard laserLink == nil else { return }
        LaserLook.style(trail: laserLayer, dot: laserDotLayer, color: laserColor, zoom: zoom)
        let link = CADisplayLink(target: self, selector: #selector(laserTick))
        link.add(to: .main, forMode: .common)
        laserLink = link
    }

    /// The laser's color, a lighter tint on a dark page (Laser T7).
    private var laserColor: CGColor {
        let color = CanvasRenderer.cgColor(CanvasSettings.shared.laserColor, fallback: UIColor.systemRed.cgColor) // ink-content: the laser's default red when the setting is unreadable
        return LaserLook.tint(color, darkPage: appearance.page.isDarkColor)
    }

    /// The dot follows the hovering pen, without a trail (Laser T5): a preview, never a mark.
    private func hoverLaser(at point: CGPoint?) {
        guard laserLink == nil else { return }
        let width = 4 / max(zoom, 0.1)
        guard let dot = LaserLook.hoverDot(at: point, width: width) else {
            setPath(laserLayer, nil)
            setPath(laserDotLayer, nil)
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        LaserLook.style(trail: laserLayer, dot: laserDotLayer, color: laserColor, zoom: zoom)
        laserLayer.opacity = 1
        laserLayer.path = nil
        laserDotLayer.path = dot
        CATransaction.commit()
    }

    private func addLaserPoint(_ point: CGPoint) {
        laserPoints.append((point, CACurrentMediaTime(), laserTouch))
    }

    @objc private func laserTick() {
        let now = CACurrentMediaTime()
        let settings = CanvasSettings.shared
        let fade = settings.laserFade
        laserPoints.removeAll { now - $0.time > fade }
        let down = gesture == .laser
        guard !laserPoints.isEmpty || down else {
            laserLink?.invalidate()
            laserLink = nil
            setPath(laserLayer, nil)
            setPath(laserDotLayer, nil)
            return
        }
        let width = 4 / max(zoom, 0.1)
        let showDot = down || now - (laserPoints.last?.time ?? 0) < fade
        let paths = LaserLook.paths(points: laserPoints.map(\.point), touches: laserPoints.map(\.touch),
                                    trail: settings.laserTrail, dot: showDot, width: width)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        laserLayer.lineWidth = width
        laserLayer.path = paths.trail
        laserDotLayer.path = paths.dot
        let newest = laserPoints.last?.time ?? now
        laserLayer.opacity = down ? 1 : Float(max(0, 1 - (now - newest) / fade))
        CATransaction.commit()
    }

    // MARK: Insert space (PEN-25)

    private func updateSpace() {
        let y = location.y
        let width = whiteboard ? (canvas?.visiblePageRect.width ?? pageSize.width) : pageSize.width
        let minX = whiteboard ? (canvas?.visiblePageRect.minX ?? 0) : 0
        let band = CGRect(x: minX, y: min(startPoint.y, y), width: width, height: abs(y - startPoint.y))
        let path = CGMutablePath()
        path.addRect(band)
        previewLayer.strokeColor = appearance.lasso.cgColor
        previewLayer.lineWidth = 1.5 / max(zoom, 0.01)
        setPath(previewLayer, path)
    }

    // MARK: Finger taps

    @objc private func fingerTapped(_ tap: UITapGestureRecognizer) {
        guard tap.state == .ended, gesture == .none, let delegate else { return }
        let point = pagePoint(fromView: tap.location(in: self))
        if delegate.canvasAudioTaps, delegate.canvasAudioTap(at: point) { return }
        guard !delegate.fingerDraws || delegate.canvasReadOnly || delegate.canvasAudioTaps else { return }
        if hasTapTarget(at: point) {
            // A tap on an object is the touch model's (#193); in replay the
            // audio had it first, and the object only when it wanted none.
            if delegate.canvasAudioTaps { tapObjectWithFinger(at: point) }
            return
        }
        paperTap(at: point)
    }

    /// A finger tap that is no object's: the editor's tap first, then the tool's. An open sticky
    /// note is no tap target (its double tap types, #423), so this is where a tap on it follows its
    /// link, and where a tap anywhere folds back the note a tap opened (PAG-26 T4).
    func paperTap(at point: CGPoint) {
        guard let delegate else { return }
        if handleTap(at: point) { return }
        guard !delegate.canvasReadOnly else { return }
        toolTap(at: point)
    }

    /// What a finger tap does with the text tool or the lasso.
    private func toolTap(at point: CGPoint) {
        guard let delegate else { return }
        switch delegate.activeTool {
        case .text:
            delegate.canvasTextTap(at: point, hit: delegate.canvasHit(at: point, radius: 10 / max(zoom, 0.25)), width: nil)
        case .lasso:
            let hit = delegate.canvasHit(at: point, radius: 10 / max(zoom, 0.25))
            if !hit.isEmpty {
                select(hit)
            } else if !selection.isEmpty {
                clearSelection(notify: true)
            }
        default:
            // A tap on empty paper ends a selection with any tool, as it does with the lasso
            // (a new table or image is selected while the pen is in hand).
            if !selection.isEmpty { clearSelection(notify: true) }
        }
    }

    /// A finger resting still (#194): on an empty spot a menu to paste or
    /// insert there, on an object that object's menu. The core says whether
    /// it counts: one finger on its own, with the pen away. It never starts
    /// a stroke or a scroll.
    @objc private func fingerPressed(_ press: UILongPressGestureRecognizer) {
        switch press.state {
        case .began:
            stopPressPoll()
            guard let delegate else { return }
            if delegate.canvasAudioTaps, let canvas,
               delegate.canvasAudioPress(at: pagePoint(fromView: press.location(in: self)), viewPoint: press.location(in: canvas)) {
                return
            }
            guard !delegate.canvasReadOnly, !askLongPress(press) else { return }
            // The core may not agree yet: the finger still settling after a slight move (#247) or
            // the pen just lifted. Ask again, as Android does, until twice the press time.
            let downMS = (CACurrentMediaTime() - press.minimumPressDuration) * 1000
            pressPoll = Timer.scheduledTimer(withTimeInterval: PageTouches.longPressPollMS / 1000, repeats: true) { [weak self, weak press] _ in
                guard let self else { return }
                guard let press, press.state == .began || press.state == .changed,
                      PageTouches.asksLongPressAgain(sinceDownMS: CACurrentMediaTime() * 1000 - downMS),
                      !self.askLongPress(press) else {
                    self.stopPressPoll()
                    return
                }
            }
        case .ended, .cancelled, .failed:
            stopPressPoll()
        default:
            break
        }
    }

    private func stopPressPoll() {
        pressPoll?.invalidate()
        pressPoll = nil
    }

    /// Asks the core once; when it agrees, the press opens its menu.
    private func askLongPress(_ press: UILongPressGestureRecognizer) -> Bool {
        guard let delegate, !delegate.canvasReadOnly, touchState.model.longPress(atMS: CACurrentMediaTime() * 1000) else { return false }
        // A finger that draws started a stroke: the press is none.
        if activeTouch?.type == .direct { cancelInput() }
        guard gesture == .none else { return true }
        let viewPoint = press.location(in: self)
        let point = pagePoint(fromView: viewPoint)
        let hit = objectHit(at: point)
        if !selection.isEmpty, selectionBounds.applying(selectionTransform).contains(point) {
            showEditMenu(at: point)
        } else if let object = hit.objects.last {
            select(InkSelection(objects: [object]))
            showEditMenu(at: point)
        } else {
            clearSelection(notify: true)
            showPasteMenu(at: viewPoint)
        }
        return true
    }

    // MARK: Hover (PEN-06)

    @objc private func hovered(_ hover: UIHoverGestureRecognizer) {
        let point = pagePoint(fromView: hover.location(in: self))
        hoverPoint = point
        presence?.presencePointer(hover.state == .ended || hover.state == .cancelled ? nil : point, tool: nil)
        if delegate?.activeTool == .laser, gesture == .none {
            let over = hover.state == .began || hover.state == .changed
            hoverLaser(at: over ? point : nil)
            if !over { hoverPoint = nil }
            return
        }
        guard CanvasSettings.shared.hoverPreview, let delegate, gesture == .none, !delegate.canvasReadOnly else {
            if gesture == .none { setPath(cursorLayer, nil) }
            return
        }
        switch hover.state {
        case .began, .changed:
            guard let radius = HoverPreview.radius(tool: delegate.activeTool, width: delegate.activeStyle.width,
                                                   eraserRadius: delegate.eraserRadius, altitude: hover.altitudeAngle) else {
                setPath(cursorLayer, nil)
                return
            }
            if case .pen = delegate.activeTool {
                cursorLayer.strokeColor = fillColor(delegate.activeStyle, opacity: 0.9)
            } else {
                cursorLayer.strokeColor = appearance.lasso.cgColor
            }
            setPath(cursorLayer, CGPath(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius), transform: nil))
        default:
            setPath(cursorLayer, nil)
            hoverPoint = nil
        }
    }

    // MARK: Ruler and mirror

    /// The tool's body in page points, as the core gives it (#168): the
    /// edges on screen are the edges strokes snap to.
    private func rulerOutline(_ pose: InkRulerPose) -> [CGPoint] {
        delegate?.canvasRulerOutline(pose) ?? []
    }

    private func rulerShape(_ pose: InkRulerPose) -> CGPath {
        let path = CGMutablePath()
        let body = rulerOutline(pose)
        guard body.count >= 3 else { return path }
        path.addLines(between: body)
        path.closeSubpath()
        return path
    }

    func rulerContains(_ point: CGPoint) -> Bool {
        guard let pose = delegate?.rulerPose else { return false }
        return rulerShape(pose).contains(point)
    }

    func drawRuler() {
        // VoiceOver learns that the ruler came or went (it is an element of the page), not of
        // every move of it.
        let shown = delegate?.rulerPose != nil
        if shown != rulerShown {
            rulerShown = shown
            postLayoutChanged()
        }
        if let pose = delegate?.rulerPose, let element = rulerAXElement {
            update(element, to: pose)
            // Once the ruler rests, VoiceOver learns where it went (not on every frame of a drag):
            // a fresh element, as accessibility clients keep an element's frame by its identity.
            rulerSettle?.cancel()
            let settle = DispatchWorkItem { [weak self] in
                self?.rulerAXElement = nil
                self?.postLayoutChanged()
            }
            rulerSettle = settle
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3, execute: settle)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let pose = delegate?.rulerPose else {
            rulerLayer.path = nil
            rulerTicksLayer.path = nil
            rulerTicksLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
            return
        }
        rulerLayer.path = rulerShape(pose)
        let settings = CanvasSettings.shared
        let t = CGAffineTransform(translationX: CGFloat(pose.x), y: CGFloat(pose.y))
            .rotated(by: CGFloat(pose.angleDeg) * .pi / 180)
        let ticks = CGMutablePath()
        rulerTicksLayer.sublayers?.forEach { $0.removeFromSuperlayer() }
        // In the tool's own frame: the measuring edge runs from the pose
        // along x, the body lies at positive y.
        let body = rulerOutline(pose)
        let edge = body.count >= 2 ? hypot(body[1].x - body[0].x, body[1].y - body[0].y) : 0
        if pose.kind == "protractor" {
            let r = edge / 2
            for degree in stride(from: 0, through: 180, by: 5) {
                let a = .pi - CGFloat(degree) * .pi / 180
                let long: CGFloat = degree % 10 == 0 ? 12 : 6
                ticks.move(to: CGPoint(x: cos(a) * r, y: sin(a) * r))
                ticks.addLine(to: CGPoint(x: cos(a) * (r - long), y: sin(a) * (r - long)))
                if degree % 30 == 0 {
                    addRulerLabel(RulerLabels.number(degree, eastern: settings.easternDigits) + "°",
                                  at: CGPoint(x: cos(a) * (r - 24), y: sin(a) * (r - 24)), transform: t)
                }
            }
        } else {
            // A tick per millimetre (or sixteenth of an inch), a number per centimetre (or inch),
            // from the zero mark at the pose.
            let imperial = settings.rulerImperial
            let unit: CGFloat = imperial ? 72 / 16 : CGFloat(Units.pointsPerMM)
            let perLabel = imperial ? 16 : 10
            let count = Int(edge / unit + 0.001)
            for i in 0...max(count, 0) {
                let x = CGFloat(i) * unit
                let long: CGFloat = i % perLabel == 0 ? 14 : (i % (perLabel / 2) == 0 ? 9 : 5)
                ticks.move(to: CGPoint(x: x, y: 0))
                ticks.addLine(to: CGPoint(x: x, y: long))
                if i % perLabel == 0, i > 0 {
                    let value = Double(i / perLabel) * settings.rulerScale
                    let text = value >= 100 ? RulerLabels.number(Int(value), eastern: settings.easternDigits)
                        : RulerLabels.decimal(value, eastern: settings.easternDigits)
                    addRulerLabel(text, at: CGPoint(x: x, y: 24), transform: t)
                }
            }
            // The angle of the ruler, at its middle.
            var shown = Double(pose.angleDeg).truncatingRemainder(dividingBy: 360)
            if shown < 0 { shown += 360 }
            addRulerLabel(RulerLabels.decimal(shown, eastern: settings.easternDigits) + "°", at: CGPoint(x: edge / 2, y: 44), transform: t, bold: true)
        }
        rulerTicksLayer.path = ticks.copy(using: [t])
    }

    private func addRulerLabel(_ text: String, at point: CGPoint, transform: CGAffineTransform, bold: Bool = false) {
        let label = CATextLayer()
        label.string = text
        label.fontSize = bold ? 11 : 9
        label.font = UIFont.monospacedDigitSystemFont(ofSize: 9, weight: bold ? .semibold : .regular)
        label.foregroundColor = UIColor(white: 0.2, alpha: 1).cgColor // ink-content: the numbers printed on the ruler, as its ticks
        label.alignmentMode = .center
        label.contentsScale = 4
        label.bounds = CGRect(x: 0, y: 0, width: 60, height: 14)
        label.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        label.position = point.applying(transform)
        label.setAffineTransform(CGAffineTransform(rotationAngle: atan2(transform.b, transform.a)))
        label.actions = ["position": NSNull(), "transform": NSNull(), "contents": NSNull()]
        rulerTicksLayer.addSublayer(label)
    }

    func drawMirrorAxis() {
        guard let mirror = delegate?.mirrorAxis else {
            setPath(mirrorLayer, nil)
            return
        }
        let reach: CGFloat = whiteboard ? 4000 : max(pageSize.width, pageSize.height) * 1.5
        let path = CGMutablePath()
        let center = CGPoint(x: CGFloat(mirror.x), y: CGFloat(mirror.y))
        let angle = CGFloat(mirror.angleDeg) * .pi / 180
        func axis(_ a: CGFloat) {
            path.move(to: CGPoint(x: center.x - cos(a) * reach, y: center.y - sin(a) * reach))
            path.addLine(to: CGPoint(x: center.x + cos(a) * reach, y: center.y + sin(a) * reach))
        }
        if mirror.kind == "vertical" || mirror.kind == "both" { axis(angle + .pi / 2) }
        if mirror.kind == "horizontal" || mirror.kind == "both" { axis(angle) }
        setPath(mirrorLayer, path)
    }

    // MARK: Zoom window box

    func zoomWindowChanged() {
        updateZoomBox()
    }

    private func updateZoomBox() {
        guard let box = canvas?.zoomWindow?.sourceRect else {
            setPath(zoomBoxLayer, nil)
            return
        }
        setPath(zoomBoxLayer, CGPath(rect: box, transform: nil))
    }

    /// The page bitmap for the zoom window: the dry image and the page rect it shows.
    var dryImage: (image: CGImage?, rect: CGRect) {
        (dryImageCache, renderRect)
    }

    /// The stroke in progress, for the zoom window: the wet pencil with its grain's blocks (pencil T3),
    /// tagged with the stroke they belong to.
    var wetPath: (path: CGPath?, color: CGColor?, grain: [(rect: CGRect, image: CGImage)], stroke: Int) {
        if fillStroke != nil {
            let none: [(rect: CGRect, image: CGImage)] = []
            return (wetLayer.path, wetLayer.fillColor, none, wetInk.generation)
        }
        return (wetInk.path, wetInk.color, wetInk.grainTiles, wetInk.generation)
    }

    // MARK: Lasso and selection

    private var lassoRect: CGRect {
        let p = location
        return CGRect(x: min(startPoint.x, p.x), y: min(startPoint.y, p.y), width: abs(p.x - startPoint.x), height: abs(p.y - startPoint.y))
    }

    private func updateLasso() {
        let path = CGMutablePath()
        if CanvasSettings.shared.lassoRectangle {
            path.addRect(lassoRect)
        } else if let first = samples.first {
            path.move(to: first.point)
            for s in samples.dropFirst() { path.addLine(to: s.point) }
        }
        setPath(lassoLayer, path)
    }

    /// Selects the given items (from the lasso, a tap or the editor).
    func select(_ picked: InkSelection) {
        let present = InkSelection(
            strokes: picked.strokes.filter { strokes[$0] != nil },
            objects: picked.objects.filter { objects[$0] != nil },
            lockedSkipped: picked.lockedSkipped
        )
        guard !present.isEmpty else {
            clearSelection(notify: true)
            delegate?.canvasSelectionChanged(present, bounds: nil)
            return
        }
        selection = present
        selectionTransform = .identity
        let boxes = present.strokes.compactMap { strokes[$0]?.bbox } + present.objects.compactMap { objects[$0].map { itemBounds(of: $0) } }
        selectionBounds = InkGeometry.union(boxes)
        shapeHandleFrame = present.objects.isEmpty && present.strokes.count == 1
            ? strokes[present.strokes[0]].flatMap { delegate?.canvasShapeHandles(for: $0) } : nil
        setHidden(Set(present.ids))
        renderSelectionContent()
        updateSelectionBox()
        delegate?.canvasSelectionChanged(present.strokes + present.objects, bounds: selectionBounds)
        delegate?.canvasSelectionChanged(present, bounds: selectionBounds)
    }

    func clearSelection(notify: Bool) {
        let had = !selection.isEmpty
        selection = .empty
        shapeHandleFrame = nil
        circleSelection = false
        selectionBounds = .null
        selectionTransform = .identity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        selectionContentLayer.contents = nil
        selectionContentLayer.setAffineTransform(.identity)
        selectionBoxLayer.path = nil
        selectionTag.isHidden = true
        CATransaction.commit()
        if had {
            setHidden(erasedPreview)
            if notify {
                delegate?.canvasSelectionChanged([], bounds: nil)
                delegate?.canvasSelectionChanged(InkSelection.empty, bounds: nil)
            }
        }
    }

    /// The selected items as one image, moved, scaled and turned as a unit while dragging.
    private func renderSelectionContent() {
        guard !selectionBounds.isNull else { return }
        let box = selectionBounds.insetBy(dx: -2, dy: -2).integral
        let scale = min(max(renderScale, whiteboard ? renderScale : wantedScale), 4096 / max(box.width, box.height, 1))
        guard let ctx = makeContext(size: box.size, scale: scale, opaque: false) else { return }
        ctx.translateBy(x: -box.minX, y: -box.minY)
        let chosenStrokes = Dictionary(uniqueKeysWithValues: selection.strokes.compactMap { id in strokes[id].map { (id, $0) } })
        let chosenObjects = Dictionary(uniqueKeysWithValues: selection.objects.compactMap { id in objects[id].map { (id, $0) } })
        let groups = CanvasRenderer.groups(strokes: chosenStrokes, objects: chosenObjects, sequence: sequence, layers: layers, hidden: [])
        CanvasRenderer.draw(groups, in: ctx, context: renderContext)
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
        let r = selectionBounds
        return [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)].map { $0.applying(selectionTransform) }
    }

    /// The rotate handle sits above the middle of the top edge.
    private var rotateHandle: CGPoint {
        let r = selectionBounds
        return CGPoint(x: r.midX, y: r.minY - 26 / max(zoom, 0.01)).applying(selectionTransform)
    }

    private func updateSelectionBox() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard !selection.isEmpty, !selectionBounds.isNull else {
            selectionBoxLayer.path = nil
            selectionTag.isHidden = true
            return
        }
        let path = CGMutablePath()
        let corners = selectionCorners
        placeSelectionTag(top: CGPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2))
        path.addLines(between: corners + [corners[0]])
        let r = handleRadius
        let locked = selection.objects.contains { objects[$0]?.locked == true }
        if !locked {
            for corner in corners {
                path.addEllipse(in: CGRect(x: corner.x - r, y: corner.y - r, width: 2 * r, height: 2 * r))
            }
            let top = CGPoint(x: (corners[0].x + corners[1].x) / 2, y: (corners[0].y + corners[1].y) / 2)
            let handle = rotateHandle
            path.move(to: top)
            path.addLine(to: handle)
            path.addEllipse(in: CGRect(x: handle.x - r, y: handle.y - r, width: 2 * r, height: 2 * r))
            // The selected shape's own handles, as small squares (PEN-33, shapes T11).
            if let frame = shapeHandleFrame, selectionTransform.isIdentity, handleDrag == nil {
                let side = r * 1.4
                for h in frame.handles {
                    let p = frame.pagePoint(h)
                    path.addRect(CGRect(x: p.x - side / 2, y: p.y - side / 2, width: side, height: side))
                }
            }
        }
        selectionBoxLayer.path = path
    }

    /// "14 strokes" as a dark tag over the selection's top edge, above the
    /// rotate handle (flow 2, Lasso A3); the same size at every zoom.
    private func placeSelectionTag(top: CGPoint) {
        let label = selectionTag
        let count = selection.strokes.count + selection.objects.count
        label.text = selection.objects.isEmpty
            ? CanvasL10n.format("%lld strokes", selection.strokes.count)
            : CanvasL10n.format("%lld items", count)
        label.accessibilityLabel = label.text
        let font = UIFontMetrics(forTextStyle: .caption1).scaledFont(for: .systemFont(ofSize: 12, weight: .medium), maximumPointSize: 17)
        label.font = font
        let text = (label.text ?? "") as NSString
        let size = text.size(withAttributes: [.font: font])
        let tagSize = CGSize(width: ceil(size.width) + 20, height: ceil(size.height) + 10)
        let scale = 1 / max(zoom, 0.01)
        label.transform = .identity
        label.bounds = CGRect(origin: .zero, size: tagSize)
        label.transform = CGAffineTransform(scaleX: scale, y: scale)
        // Above the rotate handle, or above the top edge for a locked selection.
        let gap = (selectionIsLocked ? 8 : 26 + 7 + 8) * scale
        label.center = CGPoint(x: top.x, y: top.y - gap - tagSize.height * scale / 2)
        label.isHidden = false
        if label.superview == nil { addSubview(label) }
        bringSubviewToFront(label)
    }

    /// The pen on a selection's handle or inside its box: rotate, scale or move, as with the lasso.
    private func beginOnSelection() -> Bool {
        if rotateHandleHit(startPoint) {
            gesture = .rotate
            rotateCenter = CGPoint(x: selectionBounds.midX, y: selectionBounds.midY)
            rotateStartAngle = atan2(startPoint.y - rotateCenter.y, startPoint.x - rotateCenter.x)
            rotateStep = 0
        } else if let handle = cornerHandle(at: startPoint) {
            gesture = .scale
            scaleAnchor = handle
            dragStart = startPoint
        } else if selectionBounds.applying(selectionTransform).insetBy(dx: -8, dy: -8).contains(startPoint) {
            gesture = .move
            dragStart = startPoint
            snapOffset = .zero
        } else {
            return false
        }
        return true
    }

    /// The corner opposite the handle under `point`, which stays put while scaling.
    private func cornerHandle(at point: CGPoint) -> CGPoint? {
        guard !selectionIsLocked else { return nil }
        let corners = selectionCorners
        let reach = max(handleRadius * 3, 22 / max(zoom, 0.01))
        for (i, corner) in corners.enumerated() where hypot(point.x - corner.x, point.y - corner.y) <= reach {
            return corners[(i + 2) % 4]
        }
        return nil
    }

    /// How far (pt) the nearest corner or rotation handle within reach is from `point`; nil when none is.
    private func boxHandleDistance(_ point: CGPoint) -> CGFloat? {
        guard !selection.isEmpty, !selectionIsLocked else { return nil }
        let reach = max(handleRadius * 3, 22 / max(zoom, 0.01))
        return (selectionCorners + [rotateHandle])
            .map { hypot(point.x - $0.x, point.y - $0.y) }
            .filter { $0 <= reach }
            .min()
    }

    private func rotateHandleHit(_ point: CGPoint) -> Bool {
        guard !selectionIsLocked else { return false }
        let handle = rotateHandle
        return hypot(point.x - handle.x, point.y - handle.y) <= max(handleRadius * 3, 22 / max(zoom, 0.01))
    }

    private var selectionIsLocked: Bool {
        selection.objects.contains { objects[$0]?.locked == true }
    }

    private func showGuides(_ guides: [Float]) {
        let path = CGMutablePath()
        var i = 0
        while i + 3 < guides.count {
            path.move(to: CGPoint(x: CGFloat(guides[i]), y: CGFloat(guides[i + 1])))
            path.addLine(to: CGPoint(x: CGFloat(guides[i + 2]), y: CGFloat(guides[i + 3])))
            i += 4
        }
        setPath(guidesLayer, guides.isEmpty ? nil : path)
    }

    private func hideGuides() {
        setPath(guidesLayer, nil)
    }

    // MARK: Edit menu

    private func showEditMenu(at point: CGPoint) {
        let viewPoint = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
        editMenu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: viewPoint))
    }

    func editMenuInteraction(
        _ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration, suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        guard let delegate else { return nil }
        let point = pagePoint(fromView: configuration.sourcePoint)
        let locked = selectionIsLocked
        var actions: [CanvasMenuAction] = locked ? [.copy, .unlock] : [.cut, .copy, .duplicate, .delete, .bringToFront, .sendToBack, .lock]
        // One object on its own: the menu for its kind.
        if !locked, selection.strokes.isEmpty, selection.objects.count == 1,
           let kind = selection.objects.first.flatMap({ objects[$0]?.kind }), let own = CanvasMenuAction.forObject(kind) {
            actions = own
        }
        if selection.isEmpty {
            // An empty spot: paste when there is something, or insert there.
            let pasteboard = UIPasteboard.general
            let canPaste = pasteboard.hasStrings || pasteboard.hasImages
                || pasteboard.contains(pasteboardTypes: [CanvasPasteboard.fragmentType])
            actions = (canPaste ? [.paste] : []) + [.textBox, .image, .table]
        }
        return UIMenu(children: actions.map { action in
            UIAction(title: action.title, image: UIImage(systemName: action.symbol),
                     attributes: action == .delete ? .destructive : []) { [weak delegate] _ in
                delegate?.canvasMenu(action, at: point)
            }
        })
    }

    /// Long press with a finger on an empty spot: paste or insert there.
    func showPasteMenu(at viewPoint: CGPoint) {
        editMenu.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil, sourcePoint: viewPoint))
    }

    // MARK: Text editing (PAG-15, PAG-16)

    func beginTextEditing(object: InkObject, cell: String?, text: String, frame: CGRect, rightToLeft: Bool) {
        endTextEditing(notify: true)
        clearSelection(notify: true)
        editingID = object.id
        editingCell = cell
        renderContext.editingObject = cell == nil ? object.id : nil
        renderAll()
        let editor = TextBoxEditorView(object: object, cell: cell, text: text, rightToLeft: rightToLeft)
        editor.frame = frame.offsetBy(dx: -origin.x, dy: -origin.y)
        editor.contentScaleFactor = max(traitCollection.displayScale, 1) * max(zoom, 1)
        editor.onEdit = { [weak self] range, replacement in
            guard let self, let id = self.editingID else { return }
            self.delegate?.canvasTextEdited(id, cell: self.editingCell, range: range, text: replacement)
            // A box that grows with its text stays above the keyboard.
            DispatchQueue.main.async { self.canvas?.revealTextEditor() }
        }
        editor.onEnd = { [weak self] in
            self?.endTextEditing(notify: true)
        }
        if let cell {
            let id = object.id
            editor.onTableAction = { [weak self] op in
                self?.delegate?.canvasTableAction(op, id: id, cell: cell)
            }
        }
        editor.onSearchWeb = { [weak self] text in
            self?.delegate?.canvasSearchWeb(text)
        }
        if cell == nil {
            let id = object.id
            let current = FontNames.current((object.fields["style"] as? [String: Any])?["font"] as? String ?? "system")
            editor.onFont = { [weak self, weak editor] in
                self?.delegate?.canvasPickFont(id, current: current) { name in editor?.applyFont(name) }
            }
        }
        addSubview(editor)
        textEditor = editor
        editor.becomeFirstResponder()
        // With the keyboard already up (from the box before), keep this one in view too.
        canvas?.revealTextEditor()
    }

    func endTextEditing(notify: Bool) {
        guard let editor = textEditor, let id = editingID else { return }
        let cell = editingCell
        textEditor = nil
        editingID = nil
        editingCell = nil
        editor.onEnd = nil
        editor.resignFirstResponder()
        editor.removeFromSuperview()
        renderContext.editingObject = nil
        renderAll()
        if notify { delegate?.canvasTextEditingEnded(id, cell: cell) }
    }
}

/// The canvas scroll view. Finger scrolling and zooming wait whenever the touch
/// model says so (the pen is down or just lifted, a palm rests or a finger is
/// held; PEN-04). A finger on the ruler moves the ruler instead.
extension InkPageView {
    /// The selection's box in window points, moved, scaled and turned as it is shown; nil without a selection or
    /// while the page is off a window. For a popover that points at the selection (flow 14, A14-1).
    var selectionFrameInWindow: CGRect? {
        guard !selection.isEmpty, !selectionBounds.isNull, window != nil else { return nil }
        let box = selectionBounds.applying(selectionTransform)
        return convert(contentLayer.convert(box, to: layer), to: nil)
    }
}

final class InkScrollView: UIScrollView {
    weak var pageView: InkPageView?

    /// A palm that comes down during a pinch or scroll never joins it, so the
    /// pinch's centre and scale don't jump (#181). UIScrollView answers this
    /// itself; its answer is kept for every other touch.
    @objc func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        if gestureRecognizer === panGestureRecognizer || gestureRecognizer === pinchGestureRecognizer,
           touch.type == .direct, pageView?.touchState.model.isPalmSized(radius: touch.majorRadius) == true {
            return false
        }
        let selector = NSSelectorFromString("gestureRecognizer:shouldReceiveTouch:")
        guard UIScrollView.instancesRespond(to: selector) else { return true }
        typealias Answer = @convention(c) (AnyObject, Selector, UIGestureRecognizer, UITouch) -> Bool
        return unsafeBitCast(UIScrollView.instanceMethod(for: selector), to: Answer.self)(self, selector, gestureRecognizer, touch)
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGestureRecognizer || gestureRecognizer === pinchGestureRecognizer {
            if pageView?.blocksFingerScrolling == true { return false }
            if gestureRecognizer === panGestureRecognizer, let pageView,
               pageView.fingerBelongsToRuler(gestureRecognizer.location(in: pageView)) {
                return false
            }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
}

/// Numbers on the ruler and in measurements, with Eastern Arabic digits when chosen (Q-PEN-15).
enum RulerLabels {
    private static let eastern: [Character] = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"]

    static func digits(_ text: String, eastern: Bool) -> String {
        guard eastern else { return text }
        return String(text.map { c in
            if let v = c.wholeNumberValue, c.isASCII { return Self.eastern[v] }
            if c == "." { return "٫" }
            return c
        })
    }

    static func number(_ value: Int, eastern: Bool) -> String {
        digits(String(value), eastern: eastern)
    }

    static func decimal(_ value: Double, eastern: Bool) -> String {
        let text = value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)
        return digits(text, eastern: eastern)
    }
}

// MARK: - Audio (M5)

extension InkPageView {
    /// Dotted underlines under stamped ink while the audio panel is open
    /// (AUD-02). Items on one line share one underline.
    /// Boxes around the words a search hit found on this page, in page
    /// points; empty clears them (AUD-14).
    /// `current` is the match Find in notebook is on (flow 5): yellow with
    /// an accent ring, as the prototype draws it.
    func setSearchBoxes(_ boxes: [CGRect], current: [CGRect] = []) {
        func path(_ rects: [CGRect], radius: CGFloat) -> CGPath? {
            guard !rects.isEmpty else { return nil }
            let path = CGMutablePath()
            for box in rects {
                path.addRoundedRect(in: box.insetBy(dx: -3, dy: -2), cornerWidth: radius, cornerHeight: radius)
            }
            return path
        }
        searchLayer.path = path(boxes.filter { box in !current.contains(box) }, radius: 3)
        currentSearchLayer.strokeColor = audioAccent.cgColor
        currentSearchLayer.path = path(current, radius: 5)
    }

    /// Draws a small pair of cards at the top trailing corner of each box.
    func setCardMarks(_ boxes: [CGRect]) {
        assert(Thread.isMainThread, "the card icons change the page view, which is UIKit")
        guard !boxes.isEmpty else {
            cardMarksLayer.path = nil
            return
        }
        let path = CGMutablePath()
        for box in boxes {
            let back = CGRect(x: box.maxX + 4, y: box.minY - 10, width: 14, height: 10)
            path.addRoundedRect(in: back, cornerWidth: 2, cornerHeight: 2)
            path.addRoundedRect(in: back.offsetBy(dx: -3, dy: 3), cornerWidth: 2, cornerHeight: 2)
        }
        cardMarksLayer.path = path
    }

    func setAudioMarks(_ ids: [String]) {
        audioMarkIDs = ids
        drawAudioMarks()
    }

    private func drawAudioMarks() {
        var boxes: [CGRect] = []
        for id in audioMarkIDs where !replayHidden.contains(id) {
            if let stroke = strokes[id] {
                boxes.append(stroke.bbox)
            } else if let object = objects[id] {
                boxes.append(itemBounds(of: object))
            }
        }
        let lines = Self.underlines(boxes)
        guard !lines.isEmpty else {
            audioMarksLayer.path = nil
            return
        }
        let path = CGMutablePath()
        for line in lines {
            path.move(to: CGPoint(x: line.minX, y: line.maxY + 3))
            path.addLine(to: CGPoint(x: line.maxX, y: line.maxY + 3))
        }
        audioMarksLayer.strokeColor = audioAccent.withAlphaComponent(0.55).cgColor
        audioMarksLayer.lineWidth = 1.5 / max(zoom, 0.5)
        audioMarksLayer.path = path
    }

    /// Joins boxes that sit on one line of writing: they overlap vertically
    /// by half the smaller height and are at most a word gap apart.
    static func underlines(_ boxes: [CGRect]) -> [CGRect] {
        var lines: [CGRect] = []
        for box in boxes.sorted(by: { $0.minX < $1.minX }) where box.width > 0 || box.height > 0 {
            if let index = lines.firstIndex(where: { line in
                let overlap = min(line.maxY, box.maxY) - max(line.minY, box.minY)
                let gap = box.minX - line.maxX
                return overlap >= min(line.height, box.height) * 0.5 && gap < max(24, line.height * 1.5)
            }) {
                lines[index] = lines[index].union(box)
            } else {
                lines.append(box)
            }
        }
        return lines
    }

    /// How items look at the playback time (AUD-03), or nil to show the page as it is.
    func setReplay(_ looks: [InkItemReplay]?) {
        let list = looks ?? []
        let hidden = Set(list.filter { !$0.visible }.map(\.id))
        var opacity: [String: Float] = [:]
        for look in list where look.visible && look.opacity < 0.999 { opacity[look.id] = look.opacity }
        if hidden != replayHidden || opacity != renderContext.replayOpacity {
            let hiddenChanged = hidden != replayHidden
            replayHidden = hidden
            renderContext.replayOpacity = opacity
            renderAll()
            if hiddenChanged, !audioMarkIDs.isEmpty { drawAudioMarks() }
        }
        replayLooks = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        drawHighlights(list.filter { $0.visible && $0.highlight > 0.01 })
    }

    private func drawHighlights(_ looks: [InkItemReplay]) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        var layers: [CALayer] = []
        for look in looks {
            let shape = CAShapeLayer()
            shape.anchorPoint = .zero
            shape.position = .zero
            let alpha = CGFloat(min(1, max(0, look.highlight)))
            if let stroke = strokes[look.id], stroke.outline.count >= 6 {
                shape.path = InkGeometry.path(outline: stroke.outline)
                if look.outline {
                    shape.fillColor = nil
                    shape.strokeColor = audioAccent.withAlphaComponent(alpha).cgColor
                    shape.lineWidth = 1.5
                } else {
                    shape.fillColor = audioAccent.withAlphaComponent(alpha).cgColor
                    shape.fillRule = .nonZero
                }
            } else if let object = objects[look.id] {
                let box = itemBounds(of: object).insetBy(dx: -3, dy: -3)
                shape.path = CGPath(roundedRect: box, cornerWidth: 4, cornerHeight: 4, transform: nil)
                shape.fillColor = audioAccent.withAlphaComponent(alpha * 0.12).cgColor
                shape.strokeColor = audioAccent.withAlphaComponent(alpha).cgColor
                shape.lineWidth = 1.5
            } else {
                continue
            }
            layers.append(shape)
        }
        audioLayer.sublayers = layers.isEmpty ? nil : layers
        CATransaction.commit()
    }
}

/// How the laser pointer looks (PEN-23, #170): the trail is a glowing line
/// along the pen, stroked and never filled (a filled path turned a straight
/// move into a triangle and a loop into a disc); only the dot at the tip is
/// filled. The dot is a sublayer of the trail, so both fade together.
enum LaserLook {
    static func style(trail: CAShapeLayer, dot: CAShapeLayer, color: CGColor, zoom: CGFloat) {
        trail.strokeColor = color
        trail.fillColor = nil
        trail.lineCap = .round
        trail.lineJoin = .round
        trail.shadowColor = color
        trail.shadowOpacity = 0.8
        trail.shadowRadius = 6 / max(zoom, 0.1)
        trail.shadowOffset = .zero
        dot.fillColor = color
        dot.strokeColor = nil
    }

    /// On a dark page the laser shows in a lighter tint of its color, halfway to white, so it
    /// stands out (Laser T7). On a light page it is the color itself.
    static func tint(_ color: CGColor, darkPage: Bool) -> CGColor {
        guard darkPage, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let c = color.converted(to: space, intent: .defaultIntent, options: nil)?.components, c.count >= 4 else { return color }
        return CGColor(srgbRed: c[0] + (1 - c[0]) / 2, green: c[1] + (1 - c[1]) / 2, blue: c[2] + (1 - c[2]) / 2, alpha: c[3])
    }

    /// The dot under a hovering pen, `width` thick, or nil when the pen left (Laser T5).
    static func hoverDot(at point: CGPoint?, width: CGFloat) -> CGPath? {
        guard let point else { return nil }
        return paths(points: [point], trail: false, dot: true, width: width).dot
    }

    /// The trail through `points` (empty when the trail is off or too short)
    /// and the dot at the last point, `width` thick.
    static func paths(points: [CGPoint], trail: Bool, dot: Bool, width: CGFloat) -> (trail: CGPath, dot: CGPath?) {
        paths(points: points, touches: Array(repeating: 0, count: points.count), trail: trail, dot: dot, width: width)
    }

    /// The same, with each point's touch: one line per touch, so a second touch within the fade starts its own
    /// trail instead of a line jumping from where the first one ended (#170).
    static func paths(points: [CGPoint], touches: [Int], trail: Bool, dot: Bool, width: CGFloat) -> (trail: CGPath, dot: CGPath?) {
        let line = CGMutablePath()
        if trail, points.count > 1 {
            var start = 0
            for index in 1...points.count where index == points.count || touches[index] != touches[start] {
                if index - start > 1 { line.addLines(between: Array(points[start..<index])) }
                start = index
            }
        }
        guard dot, let last = points.last else { return (line, nil) }
        let r = width * 1.5
        return (line, CGPath(ellipseIn: CGRect(x: last.x - r, y: last.y - r, width: r * 2, height: r * 2), transform: nil))
    }
}

/// Tape strips (PEN-22): how a drawn strip is kept and how it is read out.
enum TapeStrip {
    /// A straight strip keeps only where the pen went down and where it lifted (Tape T5);
    /// freehand keeps every point.
    static func points(_ points: [InkSample], freehand: Bool) -> [InkSample] {
        guard !freehand, let first = points.first, let last = points.last, points.count > 2 else { return points }
        return [first, last]
    }

    /// What VoiceOver says after "Tape": covered or revealed.
    static func state(open: Bool) -> String {
        open ? CanvasL10n.tr("Revealed") : CanvasL10n.tr("Covered")
    }
}

/// A tape strip for VoiceOver; activating it reveals or covers it.
/// An element that does something when activated: tape strips and live math answers.
/// The ruler for VoiceOver: adjustable, each step turns it 15°.
final class RulerElement: UIAccessibilityElement {
    var onTurn: ((Double) -> Void)?

    /// Worked out from the page each time it is read: the ruler moves, and a frame kept from
    /// an earlier read would point VoiceOver at where it was.
    override var accessibilityFrame: CGRect {
        get {
            guard let page = accessibilityContainer as? UIView, page.window != nil else { return super.accessibilityFrame }
            return UIAccessibility.convertToScreenCoordinates(accessibilityFrameInContainerSpace, in: page)
        }
        set { super.accessibilityFrame = newValue }
    }

    override func accessibilityIncrement() { onTurn?(15) }

    override func accessibilityDecrement() { onTurn?(-15) }
}

final class TapeElement: UIAccessibilityElement {
    var onActivate: (() -> Void)?

    override func accessibilityActivate() -> Bool {
        guard let onActivate else { return false }
        onActivate()
        return true
    }
}
