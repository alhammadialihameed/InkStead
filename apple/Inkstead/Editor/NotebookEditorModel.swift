// SPDX-License-Identifier: GPL-3.0-or-later

import ImageIO
import Observation
import SwiftUI
import UIKit

enum EditorTool: Equatable, Hashable {
    case pen(InkTool)
    case eraser
    case lasso
    // M4: panel shapes, text boxes, the laser, insert space and connectors.
    case shape
    case text
    case laser
    case space
    case connector

    var pen: InkTool? {
        if case .pen(let tool) = self { return tool }
        return nil
    }
}

enum EraserMode: String, CaseIterable, Identifiable {
    case precise, wholeStroke

    var id: String { rawValue }

    var title: String {
        switch self {
        case .precise: L10n.tr("Precise")
        case .wholeStroke: L10n.tr("Whole stroke")
        }
    }
}

/// Where a new page goes (PAG-07).
enum PagePosition: String, CaseIterable, Identifiable {
    /// In the order the Add page sheet shows them: Before, After, At the end (e2-addpage).
    case beforeCurrent, afterCurrent, atEnd

    var id: String { rawValue }

    var title: String {
        switch self {
        case .afterCurrent: L10n.tr("After this page")
        case .beforeCurrent: L10n.tr("Before this page")
        case .atEnd: L10n.tr("At the end")
        }
    }
}

struct EditorToast: Identifiable, Equatable {
    let id = UUID()
    var message: String
    var actionTitle: String?
    /// What the action does; without it the action is Redo.
    var perform: (() -> Void)?

    static func == (a: EditorToast, b: EditorToast) -> Bool { a.id == b.id }
}

/// How large a touch must be to count as a resting palm (PEN-04): Small,
/// Medium (40 pt, the default) or Large. The radius is the core's.
enum PalmSize: String, CaseIterable, Identifiable {
    case small, medium, large

    var id: String { rawValue }

    /// Touches at least this wide (major radius, points) are a palm.
    var radius: CGFloat { PageTouches.palmRadius(self) }

    var title: String {
        switch self {
        case .small: L10n.tr("Small")
        case .medium: L10n.tr("Medium")
        case .large: L10n.tr("Large")
        }
    }

    /// A stored value, also from before palm size had its name (palm
    /// sensitivity: high was the small palm).
    init?(stored: String) {
        switch stored {
        case "small", "high": self = .small
        case "medium", "normal": self = .medium
        case "large", "low": self = .large
        default: return nil
        }
    }
}

/// Device settings for pen input, kept in app storage (PEN-04, PEN-06).
enum PenInputSettings {
    static let seenPencilKey = "pen.seenPencil"
    static let fingerDrawingKey = "pen.fingerDrawing"  // automatic, always, never

    /// Small, medium or large; on this device only. Values from before
    /// were low, normal and high.
    static let palmSizeKey = "pen.palmSensitivity"

    static var fingerDrawing: String {
        get { UserDefaults.standard.string(forKey: fingerDrawingKey) ?? "automatic" }
        set {
            if newValue == "automatic" {
                UserDefaults.standard.removeObject(forKey: fingerDrawingKey)
            } else {
                UserDefaults.standard.set(newValue, forKey: fingerDrawingKey)
            }
        }
    }

    static var palmSize: PalmSize {
        get { PalmSize(stored: UserDefaults.standard.string(forKey: palmSizeKey) ?? "") ?? .medium }
        set {
            if newValue == .medium {
                UserDefaults.standard.removeObject(forKey: palmSizeKey)
            } else {
                UserDefaults.standard.set(newValue.rawValue, forKey: palmSizeKey)
            }
        }
    }

    static var seenPencil: Bool {
        get { UserDefaults.standard.bool(forKey: seenPencilKey) }
        set { UserDefaults.standard.set(newValue, forKey: seenPencilKey) }
    }

    /// Whether one finger draws on the canvas. Automatic: until a pencil has
    /// been seen, or the system prefers pencil-only drawing.
    static var fingerDraws: Bool {
        switch fingerDrawing {
        case "always": true
        case "never": false
        default: !seenPencil && !UIPencilInteraction.prefersPencilOnlyDrawing
        }
    }
}

/// State and actions of the notebook editor. Talks to the core (or the stub)
/// through the backend protocols and drives the canvas.
@Observable
final class NotebookEditorModel {
    let notebookID: String
    private(set) var title: String
    var pages: [InkPageInfo] = [] { didSet { syncPageTraits() } }
    var currentIndex = 0 { didSet { syncPageTraits(); visiblePageIndex = nil } }
    /// While the page flow scrolls, the page in view when it isn't the live one: the title bar's "Page N of M" and the
    /// corner chip name the same page (nil: the live page).
    var visiblePageIndex: Int?
    /// The open page's lock and kind, kept apart from the page list so a view
    /// that only needs them (the editor's frame, through `isReadOnly`) is not
    /// rebuilt on every page change, only when they change.
    private(set) var currentPageLocked = false
    private(set) var currentPageIsWhiteboard = false
    private(set) var templates: [String]

    // Tools.
    private(set) var tool: EditorTool = .pen(.ballpoint) {
        // VoiceOver hears the tool when it changes (UI-20 item 11).
        didSet {
            let (next, previous) = (tool, oldValue)
            Task { @MainActor in Announcer.tool(next, previous: previous) }
        }
    }
    var previousTool: EditorTool = .eraser
    var styles: [InkTool: InkStyle]
    var eraserMode: EraserMode = .precise
    var eraserSizeMM: Double = 5
    private(set) var presets: [InkPreset] = []
    var activePresetID: String?

    // Page state.
    private(set) var canUndo = false
    /// "Recognize this page" is running.
    @ObservationIgnored var isRecognizingPage = false
    private(set) var canRedo = false
    var selection: [String] = []
    var strokeCount = 0
    /// Something on the pages changed since the notebook opened (flow 11:
    /// the first-open hint goes away).
    private(set) var hasEdits = false
    private(set) var fingerDraws = PenInputSettings.fingerDraws

    // Presentation the pencil can trigger.
    var showsPenBox = false
    var toast: EditorToast?
    /// Called once at the next edit, then cleared: the views' Copy to notes toast goes then, so its Undo only ever
    /// takes back the copy (flow 14).
    @ObservationIgnored var onNextEdit: (() -> Void)?
    /// The sticky note a tap opened: the next tap elsewhere folds it back (PAG-26).
    var stickyOpenedByTap: String?
    /// The video playing in place on this page (PAG-27).
    var videoPlayback: VideoPlayback?
    /// Deleted pages, kept 30 days (PAG-08); the newest first.
    private(set) var deletedPages: [InkDeletedPage] = []
    var errorMessage: String?

    // M10 state (NotebookEditorModel+InkTools.swift).
    /// The highlighter's panel: Stroke or Fill within lines (PEN-32).
    var highlighterFills = UserDefaults.standard.bool(forKey: "pen.highlighterFill") {
        didSet { UserDefaults.standard.set(highlighterFills, forKey: "pen.highlighterFill") }
    }
    /// Gap closing for fill, mm (synced).
    var fillGapMM: Float = InkTools.defaultGapMM
    @ObservationIgnored var fingerModifierSettings = FingerModifierSettings()
    /// The page menu's Live math switch for the current page (AUD-21).
    var liveMathMode: LiveMathMode = .off
    var liveMath = LiveMathReading()
    @ObservationIgnored var hiddenAnswers: Set<Int> = []
    @ObservationIgnored var liveMathTask: Task<Void, Never>?
    /// When the page was last read for the one-time live math tip (at most every five seconds).
    @ObservationIgnored var liveMathTipCheckedAt = Date.distantPast
    /// Pages where "Couldn't read the sum" was said since the notebook opened.
    @ObservationIgnored var liveMathUnreadSaid: Set<String> = []

    // M7 state (NotebookEditorModel+Study.swift).
    var cardDraft: CardDraft?
    var occlusionDraft: OcclusionDraft?
    var quickCards = 0
    /// The cards quick mode made since it started, newest first (Make A2).
    var madeHere: [MadeHereCard] = []
    /// What the page's tape last became, for "Study them now" (Tape A3).
    var tapeMade: MadeCardInfo?
    /// A session of just the cards the tape made.
    var tapeSession: StudySessionRequest?
    var pageCardMarks: [PageCardMarkEntry] = []
    var tapeStrips = 0
    /// "Lasso picks cards" (flow 6, Make A1): each lasso opens the card panel.
    var lassoPicksCards = false
    /// The tape card beside the page (flow 6, Tape A2).
    var showsTapeCard = false
    /// Cards just made from the page's tape, for the card's second state.
    var tapeCardsMade: Int?
    /// Tape strips peeled on this page (they are never stored, PEN-22).
    var peeledTape = 0

    // M4 state (NotebookEditorModel+Canvas.swift).
    var canvasSelection = InkSelection.empty
    var selectionBounds: CGRect?
    var layers: [InkLayer] = []
    var activeLayerID = ""
    var outline: [InkOutlineItem] = []
    /// Paper of each page and headings found in the handwriting
    /// (NotebookEditorModel+Paper.swift).
    var pagePapers: [String: PagePaperInfo] = [:]
    var handwritingHeadings: [HandwritingHeadingInfo] = []
    var notebookDirection = "ltr"
    var templateArt: InkTemplateArt?
    var linkedFrom: [Mention] = []
    var readMode = false
    var opensInRead = false
    /// How the pages follow each other (PAG-09, #199): a notebook setting.
    var flowDirection: FlowDirection = .vertical
    var shapeKind: InkShapeKind = .rectangle {
        didSet {
            canvas?.pageView.currentShapeKind = shapeKind
            guard shapeKind != oldValue else { return }
            // Another shape finishes the one made point by point, never discards it (shapes T10).
            if !pointShapePoints.isEmpty { finishPointShape(kind: oldValue) }
            // The last styling of each shape comes back with it (PEN-19).
            shapeStylings[oldValue] = shapeStyling
            shapeStyling = shapeStylings[shapeKind] ?? .standard
        }
    }
    /// The points of the polyline, closed polyline or curve being made tap by tap (PEN-33).
    var pointShapePoints: [CGPoint] = []
    /// "Very many points, thinned" was said this session.
    var pointShapeThinnedSaid = false
    var shapeFill: String?
    var shapeHeads = "none"
    var shapeLineStyle: InkLineStyle = .solid
    /// The last styling of each shape kind drawn this session.
    var shapeStylings: [InkShapeKind: ShapeStyling] = [:]

    /// The panel's styling of the shape in hand.
    var shapeStyling: ShapeStyling {
        get { ShapeStyling(fill: shapeFill, heads: shapeHeads, lineStyle: shapeLineStyle) }
        set {
            shapeFill = newValue.fill
            shapeHeads = newValue.heads
            shapeLineStyle = newValue.lineStyle
        }
    }
    var connectorRoute = "straight"
    var penExtras: [InkTool: InkPenStyle] = [:]
    var mirror: InkMirror?
    var ruler: InkRulerPose?
    var showsZoomWindow = false
    var canvasSheet: CanvasSheet?
    var showsMoreTools = false
    var showsSqueezePalette = false
    var squeezePoint: CGPoint?
    var measurement: InkMeasurement?
    var pendingEvent: PlannerEventChip?
    var openRequest: CanvasOpenRequest?
    /// The notebook's library path, for links; set by the editor view.
    var notebookPath = ""
    var viewport: CGRect = .zero
    @ObservationIgnored var newTextBoxID: String?

    // M5 audio state (NotebookEditorModel+Audio.swift).
    var audio = EditorAudioState()
    @ObservationIgnored var audioMoments: [InkPageMoment] = []
    @ObservationIgnored var audioMomentsRec: String?
    @ObservationIgnored var replayLink: CADisplayLink?
    /// Replay strokes (flow 2 `e2-replay`): nil when not replaying.
    var strokeReplay: StrokeReplayState?
    @ObservationIgnored var strokeReplayLink: CADisplayLink?
    @ObservationIgnored var lastReplayKey: String?
    /// M5 search: the words to box on one page (NotebookEditorModel+Search.swift).
    @ObservationIgnored var searchBoxes: (pageID: String, boxes: [CGRect])?
    /// Flow 5: search inside this notebook, the bar under the title bar (NotebookFind.swift).
    var find = NotebookFindState()
    /// Flow 5: the recording moment of the lasso, worked out once per selection (SelectionAudio.swift).
    @ObservationIgnored var selectionMomentCache: (selection: InkSelection, recordings: [String], moment: SelectionMoment?)?

    @ObservationIgnored let library: LibraryBackend
    @ObservationIgnored let notebook: NotebookBackend
    @ObservationIgnored var page: PageBackend?
    @ObservationIgnored weak var canvas: InkCanvasView?
    @ObservationIgnored private(set) var appearance: CanvasAppearance?
    @ObservationIgnored private var saveWork: DispatchWorkItem?
    @ObservationIgnored private var dirty = false
    /// Page saves sent to the save queue whose result hasn't come back to the main thread yet.
    @ObservationIgnored private var savesInFlight = 0
    @ObservationIgnored let thumbnails = ThumbnailCache()
    /// Pictures of the pages around the one being edited (PAG-09 page flow):
    /// a few at a time, so memory stays flat in a long notebook.
    @ObservationIgnored let flowImages = ThumbnailCache(countLimit: 12)
    /// The page the page flow is heading for, opened and read off the main
    /// thread while a scroll moves (`canvasPrefetchFlowPage`).
    @ObservationIgnored var readAhead: ReadAheadPage?
    /// The page being read ahead now, and the one wanted next.
    @ObservationIgnored var readingAhead: String?
    @ObservationIgnored var wantedAhead: String?
    /// Strokes read ahead for the page `open(index:)` is opening; used once.
    @ObservationIgnored var strokesReadAhead: [InkStroke]?
    /// The strokes read while no canvas was attached yet (the editor opening):
    /// attaching shows these instead of reading them again (#183). Only the
    /// attaching canvas takes them, and any edit drops them: they are the page
    /// as it was then, not as it is.
    @ObservationIgnored private var strokesWithoutCanvas: (pageID: String, strokes: [InkStroke])?
    @ObservationIgnored private var windowObserver: NSObjectProtocol?
    @ObservationIgnored private var defaultsObserver: NSObjectProtocol?
    @ObservationIgnored private var windowFollow: DispatchWorkItem?
    private static let saveQueue = DispatchQueue(label: "org.inkstead.save", qos: .utility)

    init(library: LibraryBackend, notebookID: String) throws {
        self.library = library
        self.notebookID = notebookID
        notebook = try library.openNotebook(id: notebookID)
        title = notebook.title
        // Text in a font the library keeps shows in that font (UI-27).
        if let fonts = library.fonts { CatalogFonts.register(fonts.keptFonts()) }
        let builtin = library.builtinTemplates()
        templates = builtin.isEmpty ? PaperTemplate.fallbackNames : builtin
        let m1Styles: [InkTool: InkStyle] = [
            .ballpoint: InkStyle(tool: .ballpoint, color: InkPalette.pens[0].hex, width: Float(Units.mm(0.5))),
            .fountain: InkStyle(tool: .fountain, color: InkPalette.pens[0].hex, width: Float(Units.mm(0.7))),
            .pencil: InkStyle(tool: .pencil, color: InkPalette.pens[1].hex, width: Float(Units.mm(0.6))),
            .highlighter: InkStyle(tool: .highlighter, color: InkPalette.highlighters[0].hex, width: Float(Units.mm(5))),
        ]
        styles = m1Styles.merging(Self.m4Styles()) { m1, _ in m1 }
        presets = (try? library.penPresets()) ?? []
        if let first = presets.first {
            applyPreset(first)
        }
        try reloadPages()
        // While this editor is open, nothing else writes this notebook's pages (a waiting photo waits).
        openToken = OpenNotebooks.Token(notebookID)
        // M4: read mode on open (PAG-20) and the outline (PAG-11).
        opensInRead = (notebook as? CanvasNotebookBackend)?.opensInRead() ?? false
        readMode = opensInRead
        outline = (try? (notebook as? CanvasNotebookBackend)?.outline()) ?? []
        // Settings › General › Resume where you left off (flow 8).
        let remembered = AppSettings.shared.resume ? UserDefaults.standard.string(forKey: lastPageKey) : nil
        let start = pages.firstIndex { $0.id == remembered } ?? 0
        try open(index: start)
        HandwritingQueue.shared.register(self)
        // M9: the same notebook drawn in in another window.
        windowObserver = WindowSync.observe(WindowSync.pageChanged, for: self) { [weak self] info in
            guard let self, info[WindowSync.notebookKey] == self.notebookID else { return }
            self.followOtherWindow(page: info[WindowSync.pageKey] ?? "")
        }
        // Draw with finger changed in Settings while the notebook is open (#195).
        defaultsObserver = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.refreshFingerDrawing()
        }
    }

    deinit {
        if let defaultsObserver { NotificationCenter.default.removeObserver(defaultsObserver) }
    }

    /// Counts this notebook as open while the editor lives; set only once setup got that far.
    @ObservationIgnored private var openToken: OpenNotebooks.Token?

    /// Photos placed on a page whose save didn't work yet, by page: their drafts go once a later save of that page
    /// works and the photo is still on it.
    @ObservationIgnored var waitingDrafts: [String: [(draft: UUID, object: String)]] = [:]

    /// A save of `page` worked: the drafts of photos still on it go; one whose photo is gone (Undo) stays.
    func pageSaved(_ pageID: String?, _ page: PageBackend) {
        guard let pageID, let waiting = waitingDrafts.removeValue(forKey: pageID) else { return }
        let onPage = Set(((try? (page as? CanvasPageBackend)?.objects()) ?? []).map(\.id))
        for item in waiting {
            if onPage.contains(item.object) {
                CaptureDrafts.shared.finish(item.draft)
            } else {
                CaptureDrafts.shared.endSaving(item.draft)
            }
        }
    }

    private var lastPageKey: String { "editor.lastPage.\(notebookID)" }

    var currentPage: InkPageInfo? {
        pages.indices.contains(currentIndex) ? pages[currentIndex] : nil
    }

    private func syncPageTraits() {
        let page = currentPage
        let locked = page?.locked == true
        let whiteboard = page?.isWhiteboard == true
        if locked != currentPageLocked { currentPageLocked = locked }
        if whiteboard != currentPageIsWhiteboard { currentPageIsWhiteboard = whiteboard }
    }

    var bookmarkedPages: [InkPageInfo] {
        pages.filter(\.bookmarked)
    }

    var activeStyleValue: InkStyle {
        styles[tool.pen ?? lastPen] ?? InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 1.4)
    }

    /// The pen the color and width controls refer to when the eraser or lasso is active.
    private(set) var lastPen: InkTool = .ballpoint

    // MARK: - Canvas

    func attach(_ canvas: InkCanvasView, appearance: CanvasAppearance) {
        self.canvas = canvas
        self.appearance = appearance
        canvas.delegate = self
        canvas.pageView.accessibilityCommands = self
        // M9: ink, images and text dragged from the other side.
        installDropTarget(on: canvas)
        canvas.updateFingerMode()
        canvas.pageView.currentShapeKind = shapeKind
        showCurrentPage()
        canvas.rulerChanged()
        canvas.mirrorChanged()
        refreshAudioMarks()
        refreshSearchBoxes()
        refreshPageCards()
    }

    func updateAppearance(_ appearance: CanvasAppearance) {
        guard appearance != self.appearance else { return }
        self.appearance = appearance
        canvas?.updateAppearance(paperAppearance(appearance, for: currentPage))
    }

    func showCurrentPage() {
        let ahead = strokesReadAhead
        strokesReadAhead = nil
        let kept = strokesWithoutCanvas
        strokesWithoutCanvas = nil
        guard let info = currentPage, page != nil else { return }
        // Objects first: see canvasContent(for:).
        let content = Perf.measure("page: content") { canvasContent(for: info) }
        let unchanged = canvas == nil ? nil : kept.flatMap { $0.pageID == info.id ? $0.strokes : nil }
        let strokes = Perf.measure("page: strokes") { ahead ?? unchanged ?? ((try? page?.strokes()) ?? []) }
        strokeCount = strokes.count
        if canvas == nil { strokesWithoutCanvas = (info.id, strokes) }
        refreshUndoState()
        if let canvas, let appearance {
            Perf.measure("page: canvas show") { canvas.show(page: info, strokes: strokes, appearance: paperAppearance(appearance, for: info), content: content) }
            canvas.updateFingerMode()
            let recognized = Perf.measure("page: recognized text") { page?.recognizedText() }
            canvas.pageView.describe(number: currentIndex + 1, count: pages.count, recognized: recognized)
        }
        Perf.measure("page: ink tool settings") { loadInkToolSettings() }
        Perf.measure("page: live math") { refreshLiveMath(pageChanged: true) }
    }

    func apply(_ change: InkPageChange) {
        canvas?.apply(change)
        strokeCount = canvas?.strokeCount ?? max(0, strokeCount + change.added.count - change.removed.count)
        refreshUndoState()
        if !change.isEmpty { markEdited() }
    }

    func refreshUndoState() {
        canUndo = page?.canUndo() ?? false
        canRedo = page?.canRedo() ?? false
    }

    func report(_ error: Error) {
        errorMessage = error.userMessage
    }

    // MARK: - Tools

    func selectTool(_ next: EditorTool) {
        if next == tool {
            // Tapping the active eraser toggles its mode (PEN-10).
            if next == .eraser {
                eraserMode = eraserMode == .precise ? .wholeStroke : .precise
                toast = EditorToast(message: L10n.tr("Eraser: \(eraserMode.title)"))
            }
            return
        }
        if next != .lasso {
            clearSelection()
            lassoPicksCards = false
        }
        if next == .lasso, !lassoPicksCards { Tips.shared.show(.lasso) }
        // Switching tools finishes a shape made point by point at its last point (shapes T10).
        if !pointShapePoints.isEmpty { finishPointShape() }
        canvas?.endTextEditing()
        if next == .laser || tool == .laser { showsSqueezePalette = false }
        previousTool = tool
        tool = next
        if let pen = next.pen { lastPen = pen }
        activePresetID = nil
    }

    func setColor(_ hex: String) {
        // With the eraser or the lasso in hand a color takes the ballpoint in that color (the owner's choice,
        // 2026-11-24, as on Android and HarmonyOS), not the last pen.
        let pen = tool.pen ?? .ballpoint
        // The pen keeps its opacity (flow 2, Pen settings A4): only the hue changes.
        if var color = InkColor(hex: hex), let alpha = styles[pen].flatMap({ InkColor(hex: $0.color) })?.alpha {
            color.alpha = alpha
            styles[pen]?.color = color.hex
        } else {
            styles[pen]?.color = InkColor.normalized(hex)
        }
        if tool.pen == nil { tool = .pen(pen) }
        activePresetID = nil
    }

    func setWidth(_ points: Double) {
        let pen = tool.pen ?? lastPen
        let range = pen.widthRange
        styles[pen]?.width = Float(min(max(points, range.lowerBound), range.upperBound))
        activePresetID = nil
    }

    func applyPreset(_ preset: InkPreset) {
        var style = preset.style
        style.color = InkColor.normalized(style.color)
        styles[style.tool] = style
        clearSelection()
        if tool != .pen(style.tool) { previousTool = tool }
        tool = .pen(style.tool)
        lastPen = style.tool
        activePresetID = preset.id
    }

    /// Saves the current pen as a new preset (PEN-09: up to 24).
    func saveCurrentPreset() {
        guard presets.count < 24 else {
            toast = EditorToast(message: L10n.tr("The pen box holds 24 pens"))
            return
        }
        let style = activeStyleValue
        let width = String(format: "%.1f mm", Units.toMM(Double(style.width)))
        let preset = InkPreset(
            id: "pp-" + UUID().uuidString.lowercased(),
            name: "\(InkPalette.title(for: style.color)) \(width)",
            style: style
        )
        updatePresets(presets + [preset])
        activePresetID = preset.id
    }

    func deletePreset(_ preset: InkPreset) {
        updatePresets(presets.filter { $0.id != preset.id })
    }

    func movePresets(from source: IndexSet, to destination: Int) {
        var next = presets
        next.move(fromOffsets: source, toOffset: destination)
        updatePresets(next)
    }

    func updatePresets(_ next: [InkPreset]) {
        presets = next
        do {
            try library.setPenPresets(next)
        } catch {
            report(error)
        }
    }

    // MARK: - Undo

    func undo() {
        guard let page else { return }
        canvas?.endTextEditing()
        clearSelection()
        do {
            let change = try page.undo()
            apply(change)
            if !change.isEmpty { toast = EditorToast(message: L10n.tr("Undone"), actionTitle: L10n.tr("Redo")) }
        } catch {
            report(error)
        }
    }

    func redo() {
        guard let page else { return }
        canvas?.endTextEditing()
        clearSelection()
        do {
            try apply(page.redo())
        } catch {
            report(error)
        }
    }

    // MARK: - Selection

    func clearSelection() {
        guard !selection.isEmpty || !canvasSelection.isEmpty else { return }
        canvas?.clearSelection()
        selection = []
        canvasSelection = .empty
        selectionBounds = nil
    }

    func deleteSelection() {
        guard let page, !selection.isEmpty else { return }
        guard !selectionIsLocked else {
            toast = EditorToast(message: CanvasL10n.tr("Unlock it first"))
            return
        }
        let ids = selection
        canvas?.clearSelection()
        selection = []
        canvasSelection = .empty
        do {
            try apply(page.delete(ids: ids))
        } catch {
            report(error)
        }
    }

    // MARK: - Pages

    func reloadPages() throws {
        pages = try notebook.pages().sorted { $0.index < $1.index }
        deletedPages = notebook.deletedPages()
        refreshPapers()
        // Also synced from another device.
        let flow = notebookCanvas?.pageFlow() ?? .vertical
        if flow != flowDirection { flowDirection = flow }
        // Moved, added, removed or synced pages: the page flow follows.
        canvas?.refreshFlow()
    }

    private func open(index: Int) throws {
        guard !pages.isEmpty else { return }
        // Another page ends a replay of this one, and stops a video playing on it (PAG-27).
        if strokeReplay != nil { stopStrokeReplay() }
        if videoPlayback != nil { stopVideo() }
        // A shape made point by point is finished at its last point, on its own page (shapes T10).
        if !pointShapePoints.isEmpty { finishPointShape() }
        canvas?.endTextEditing()
        Perf.measure("page: save") { saveNow() }
        // Leaving an endless page trims it back to its ink.
        if page != nil, let leaving = currentPage, min(max(0, index), pages.count - 1) != currentIndex {
            Perf.measure("page: trim") { trimEndlessPage(leaving.id) }
        }
        clearSelection()
        currentIndex = min(max(0, index), pages.count - 1)
        let id = pages[currentIndex].id
        if let ahead = takeReadAhead(id) {
            page = ahead.page
            strokesReadAhead = ahead.strokes
        } else {
            page = try Perf.measure("page: core open") { try notebook.openPage(id: id) }
        }
        UserDefaults.standard.set(pages[currentIndex].id, forKey: lastPageKey)
        Perf.measure("page: show") { showCurrentPage() }
        Perf.measure("page: did open") { pageDidOpen() }
        Perf.measure("page: search boxes") { refreshSearchBoxes() }
        Perf.measure("page: cards") { refreshPageCards() }
    }

    func go(to index: Int) {
        guard index != currentIndex || page == nil else { return }
        Perf.begin(Perf.Mark.goToPage)
        defer { Perf.endAtNextFrame(Perf.Mark.goToPage) }
        do {
            try Perf.measure("page: open") { try open(index: index) }
        } catch {
            report(error)
        }
    }

    func go(toPage id: String) {
        if let index = pages.firstIndex(where: { $0.id == id }) { go(to: index) }
    }

    func addPage(template: String, position: PagePosition = .afterCurrent) {
        let at: Int
        switch position {
        case .afterCurrent: at = currentIndex + 1
        case .beforeCurrent: at = currentIndex
        case .atEnd: at = pages.count
        }
        do {
            saveNow()
            let added = try notebook.addPage(at: at, template: template)
            try reloadPages()
            try open(index: pages.firstIndex { $0.id == added.id } ?? at)
        } catch {
            report(error)
        }
    }

    func duplicatePage(_ id: String) {
        do {
            saveNow()
            let copy = try notebook.duplicatePage(id: id)
            try reloadPages()
            let index = pages.firstIndex { $0.id == copy.id } ?? currentIndex
            try open(index: index)
            // "Duplicated as page 49", Undo takes the copy away again (e2-pg-dup).
            toast = EditorToast(message: L10n.tr("Duplicated as page \(index + 1)"), actionTitle: L10n.tr("Undo")) { [weak self] in
                self?.deletePage(copy.id)
                self?.toast = nil
            }
        } catch {
            report(error)
        }
    }

    /// Moves a page to Deleted pages (PAG-08); the toast offers Undo for
    /// 4 seconds (`e2-toast`).
    func deletePage(_ id: String) {
        do {
            let wasCurrent = currentPage?.id == id
            let deletedNumber = (pages.firstIndex { $0.id == id } ?? 0) + 1
            if wasCurrent {
                // Its ink is kept with it, so it comes back as it was.
                saveNow()
                page = nil
            }
            try notebook.deletePage(id: id)
            try reloadPages()
            if pages.isEmpty {
                // A notebook always keeps one page (PAG-08).
                _ = try notebook.addPage(at: 0, template: "blank")
                try reloadPages()
            }
            let currentID = wasCurrent ? nil : currentPage?.id
            let index = currentID.flatMap { id in pages.firstIndex { $0.id == id } } ?? min(currentIndex, pages.count - 1)
            page = nil
            try open(index: index)
            toast = EditorToast(message: L10n.tr("Page \(deletedNumber) deleted"), actionTitle: L10n.tr("Undo")) { [weak self] in
                self?.restorePage(id)
            }
        } catch {
            report(error)
        }
    }

    /// Moves several pages to Deleted pages at once (the overview's Delete); Undo brings them
    /// all back in their places.
    func deletePages(_ ids: [String]) {
        guard ids.count > 1 else {
            if let id = ids.first { deletePage(id) }
            return
        }
        do {
            saveNow()
            let currentID = currentPage?.id
            if let currentID, ids.contains(currentID) { page = nil }
            // Back to front, so each page keeps its old place on Undo.
            for id in ids.reversed() { try notebook.deletePage(id: id) }
            try reloadPages()
            let index = currentID.flatMap { id in pages.firstIndex { $0.id == id } } ?? min(currentIndex, pages.count - 1)
            page = nil
            try open(index: index)
            toast = EditorToast(message: L10n.tr("\(ids.count) pages deleted"), actionTitle: L10n.tr("Undo")) { [weak self] in
                self?.restorePages(ids)
            }
        } catch {
            report(error)
        }
    }

    /// Puts several deleted pages back, front to back so each lands in its old place.
    func restorePages(_ ids: [String]) {
        do {
            for id in ids { _ = try notebook.restorePage(id: id) }
            try reloadPages()
            page = nil
            try open(index: pages.firstIndex { $0.id == ids.first } ?? currentIndex)
        } catch {
            report(error)
        }
    }

    /// The overview's Move to (PAG-08): the pages go to the end of `notebook` and wait in this
    /// notebook's Deleted pages; the toast offers Undo.
    func movePages(_ ids: [String], to notebook: NotebookItem) {
        guard !ids.isEmpty else { return }
        do {
            saveNow()
            flushSaves()
            let currentID = currentPage?.id
            if let currentID, ids.contains(currentID) { page = nil }
            let copies = try library.movePages(from: notebookID, pageIDs: ids, to: notebook.id)
            try reloadPages()
            let index = currentID.flatMap { id in pages.firstIndex { $0.id == id } } ?? min(currentIndex, pages.count - 1)
            page = nil
            try open(index: index)
            let from = notebookID
            toast = EditorToast(message: L10n.tr("Moved to \(notebook.title)"), actionTitle: L10n.tr("Undo")) { [weak self] in
                guard let self else { return }
                do {
                    try self.library.undoMovePages(from: from, pageIDs: ids, to: notebook.id, copies: copies)
                    try self.reloadPages()
                    self.page = nil
                    try self.open(index: self.pages.firstIndex { $0.id == ids.first } ?? self.currentIndex)
                } catch {
                    self.report(error)
                }
            }
        } catch {
            report(error)
        }
    }

    /// The notebooks the overview can move pages to: every other notebook, newest first.
    func otherNotebooks() -> [NotebookItem] {
        ((try? library.listNotebooks()) ?? [])
            .filter { $0.id != notebookID && $0.kind == "ink" }
            .sorted { $0.modified > $1.modified }
    }

    /// Move to › New notebook…: makes the notebook, then moves the pages there.
    func movePages(_ ids: [String], toNewNotebook title: String) {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let notebook = try library.createNotebook(title: name.isEmpty ? L10n.tr("Untitled") : name)
            movePages(ids, to: notebook)
        } catch {
            report(error)
        }
    }

    /// Copies several pages, each right after itself (the overview's Duplicate).
    func duplicatePages(_ ids: [String]) {
        do {
            saveNow()
            flushSaves()
            for id in ids.reversed() { _ = try notebook.duplicatePage(id: id) }
            try reloadPages()
        } catch {
            report(error)
        }
    }

    /// Turns pages a quarter, clockwise when `quarters` is positive (PAG-28, the overview's and
    /// the page menu's Rotate left and Rotate right). Everything on them turns with them; the
    /// toast's Undo turns them back the way they came.
    func rotatePages(_ ids: [String], quarters: Int) {
        let turnable = ids.filter { id in pages.first { $0.id == id }?.isWhiteboard == false }
        guard !turnable.isEmpty, quarters % 4 != 0 else { return }
        do {
            saveNow()
            _ = try notebook.rotatePages(ids: turnable, quarters: quarters)
            try reloadPages()
            if let current = currentPage?.id, turnable.contains(current) {
                // The live page is shown again, turned.
                page = nil
                try open(index: currentIndex)
            }
            let message = turnable.count == 1
                ? L10n.tr("Page \((pages.firstIndex { $0.id == turnable[0] } ?? 0) + 1) turned")
                : L10n.tr("\(turnable.count) pages turned")
            toast = EditorToast(message: message, actionTitle: L10n.tr("Undo")) { [weak self] in
                self?.unrotatePages(turnable, quarters: quarters)
            }
        } catch {
            report(error)
        }
    }

    /// Undo for `rotatePages`: one step back, without a new toast.
    private func unrotatePages(_ ids: [String], quarters: Int) {
        do {
            saveNow()
            _ = try notebook.rotatePages(ids: ids, quarters: -quarters)
            try reloadPages()
            if let current = currentPage?.id, ids.contains(current) {
                page = nil
                try open(index: currentIndex)
            }
        } catch {
            report(error)
        }
    }

    /// Bookmarks several pages, or removes their bookmarks (the overview's Bookmark).
    func setBookmarks(_ ids: [String], on: Bool) {
        do {
            let changed = ids.filter { id in pages.first(where: { $0.id == id })?.bookmarked != on }
            for id in changed {
                try notebook.setBookmark(pageID: id, bookmarked: on)
            }
            try reloadPages()
            guard !changed.isEmpty else { return }
            let message: String
            if changed.count == 1, let index = pages.firstIndex(where: { $0.id == changed[0] }) {
                message = on ? L10n.tr("Page \(index + 1) bookmarked") : L10n.tr("Bookmark removed from page \(index + 1)")
            } else {
                message = on ? L10n.tr("Pages bookmarked") : L10n.tr("Bookmarks removed")
            }
            toast = EditorToast(message: message, actionTitle: L10n.tr("Undo")) { [weak self] in
                self?.setBookmarks(changed, on: !on)
                self?.toast = nil
            }
        } catch {
            report(error)
        }
    }

    /// Puts a deleted page back in its old place and opens it (PAG-08).
    func restorePage(_ id: String) {
        do {
            let back = try notebook.restorePage(id: id)
            try reloadPages()
            page = nil
            try open(index: pages.firstIndex { $0.id == back.id } ?? back.index)
        } catch {
            report(error)
        }
    }

    func movePage(from: Int, to: Int) {
        guard from != to, pages.indices.contains(from) else { return }
        do {
            let currentID = currentPage?.id
            let target = min(max(0, to), pages.count - 1)
            try notebook.movePage(from: from, to: target)
            try reloadPages()
            if let currentID, let index = pages.firstIndex(where: { $0.id == currentID }) {
                currentIndex = index
            }
            // "Moved to page 47", Undo puts it back (e2-pg-up).
            toast = EditorToast(message: L10n.tr("Moved to page \(target + 1)"), actionTitle: L10n.tr("Undo")) { [weak self] in
                self?.movePage(from: target, to: from)
                self?.toast = nil
            }
        } catch {
            report(error)
        }
    }

    /// Moves the page `id` to where `target` is now.
    func movePage(_ id: String, onto target: String) {
        guard let from = pages.firstIndex(where: { $0.id == id }),
              let to = pages.firstIndex(where: { $0.id == target }) else { return }
        movePage(from: from, to: to)
    }

    func setTemplate(_ template: String, for id: String) {
        do {
            try notebook.setTemplate(pageID: id, template: template)
            try reloadPages()
            if currentPage?.id == id { showCurrentPage() }
        } catch {
            report(error)
        }
    }

    func toggleBookmark(_ id: String) {
        guard let info = pages.first(where: { $0.id == id }) else { return }
        do {
            try notebook.setBookmark(pageID: id, bookmarked: !info.bookmarked)
            try reloadPages()
            toast = EditorToast(message: L10n.tr(info.bookmarked ? "Bookmark removed" : "Bookmark added"),
                                actionTitle: L10n.tr("Undo")) { [weak self] in
                self?.toggleBookmark(id)
                self?.toast = nil
            }
        } catch {
            report(error)
        }
    }

    // MARK: - Saving

    func markEdited() {
        if let next = onNextEdit {
            onNextEdit = nil
            next()
        }
        strokesWithoutCanvas = nil
        if !hasEdits { hasEdits = true }
        dirty = true
        fitEndlessPage()
        scheduleSave()
        scheduleLiveMath()
        shareWithOtherWindows()
        // The tape on the page may have changed (flow 6, Tape A2).
        DispatchQueue.main.async { [weak self] in self?.countTape() }
    }

    // MARK: - Other windows (M9)

    /// Tells the other windows of this library that the page changed; they
    /// show the same core page and redraw it.
    func shareWithOtherWindows() {
        WindowSync.post(WindowSync.pageChanged, from: self, [
            WindowSync.notebookKey: notebookID, WindowSync.pageKey: currentPage?.id ?? "",
        ])
    }

    /// Another window changed this notebook; redraws once its edits pause
    /// for a moment (a stroke sends one change per point batch).
    func followOtherWindow(page pageID: String) {
        windowFollow?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.applyOtherWindow(page: pageID) }
        windowFollow = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
    }

    private func applyOtherWindow(page pageID: String) {
        windowFollow = nil
        if !pageID.isEmpty, pageID == currentPage?.id, let page {
            let strokes = (try? page.strokes()) ?? []
            canvas?.follow(strokes: strokes, objects: (try? board?.objects()) ?? [])
            strokeCount = strokes.count
            refreshUndoState()
        }
        if !pageID.isEmpty { thumbnails.invalidate(pageID) }
        // Pages added, moved or deleted, the title.
        pullRemoteChanges()
    }

    /// Writes the page 500 ms after the last edit (PEN-01), off the main thread.
    private func scheduleSave() {
        NotificationCenter.default.post(name: RecentActivity.editedNotification, object: nil)
        // The page's handwriting is read for search again once writing stops.
        HandwritingQueue.shared.edited(notebookID: notebookID, path: notebookPath)
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    /// Saves the open page if it has unsaved edits. Called on page changes,
    /// when the app goes to the background and when the editor closes.
    func saveNow() {
        saveWork?.cancel()
        saveWork = nil
        guard dirty, let page else { return }
        dirty = false
        let pageID = currentPage?.id
        savesInFlight += 1
        Self.saveQueue.async { [weak self] in
            do {
                try page.save()
                DispatchQueue.main.async {
                    self?.savesInFlight -= 1
                    if let pageID { self?.thumbnails.invalidate(pageID) }
                    self?.pageSaved(pageID, page)
                    try? self?.reloadPages()
                    Announcer.saved()
                }
            } catch {
                DispatchQueue.main.async {
                    self?.savesInFlight -= 1
                    self?.report(error)
                }
            }
        }
    }

    /// Saves the open page now and says whether it worked: for what may only say "added" after a proven save.
    /// After an error the page stays unsaved, so a later save tries again.
    func saveConfirmed(_ done: @escaping (Error?) -> Void) {
        saveWork?.cancel()
        saveWork = nil
        guard let page else {
            done(PhotoCapture.Failure.noCanvas)
            return
        }
        dirty = false
        let pageID = currentPage?.id
        savesInFlight += 1
        Self.saveQueue.async { [weak self] in
            let failure: Error?
            do {
                try page.save()
                failure = nil
            } catch {
                failure = error
            }
            DispatchQueue.main.async {
                guard let self else {
                    done(failure)
                    return
                }
                self.savesInFlight -= 1
                if failure == nil {
                    if let pageID { self.thumbnails.invalidate(pageID) }
                    self.pageSaved(pageID, page)
                    try? self.reloadPages()
                } else {
                    self.dirty = true
                }
                done(failure)
            }
        }
    }

    /// Waits for pending writes, for tests and for closing the editor.
    func flushSaves() {
        saveNow()
        Self.saveQueue.sync {}
    }

    /// Back: writes what is unsaved and waits only for that. With nothing unsaved it doesn't wait at all, so Back
    /// isn't held by another notebook's version checkpoint queued on the same queue (#183: Back felt slow).
    /// Returns whether it waited.
    @discardableResult
    func flushSavesForClosing() -> Bool {
        guard dirty || saveWork != nil || savesInFlight > 0 else { return false }
        flushSaves()
        return true
    }

    func pageSVG(_ id: String) -> String? {
        try? notebook.pageSVG(pageID: id)
    }

    /// A picture on a page (a scan, a photo) for its thumbnail, by its
    /// `src`; nil while it is still on its way by sync.
    func thumbnailPicture(_ src: String) -> CGImage? {
        guard let canvas = notebook as? CanvasNotebookBackend, src.hasPrefix("assets/") else { return nil }
        return ThumbnailCache.picture(at: canvas.assetPath(src))
    }

    // MARK: - Version history (ORG-12)

    /// True when the notebook keeps versions of its pages (the core does).
    var hasHistory: Bool { notebook.history != nil }

    /// A page was restored from version history: shows it, with the change.
    func pageRestored(_ id: String?) {
        guard let id else { return }
        thumbnails.invalidate(id)
        try? reloadPages()
        if currentPage?.id == id {
            pullRemoteStrokes()
        } else if let index = pages.firstIndex(where: { $0.id == id }) {
            saveNow()
            do { try open(index: index) } catch { report(error) }
        }
    }

    /// Saves a version of every page changed since its newest version, after
    /// the pending writes. Called when the editor closes.
    func checkpointVersions() {
        guard let history = notebook.history else { return }
        Self.saveQueue.async { _ = try? history.checkpointPages() }
    }

    // MARK: - Remote changes (M2b)

    /// Takes what other devices changed: strokes on the open page, and the
    /// page list (pages added, moved, deleted, new previews).
    /// Applies what other devices changed on the open page, if anything
    /// arrived. Cheap when nothing did, so the editor also calls it on a timer
    /// while sync is on, in case a document event was missed.
    /// The number of strokes that arrived, for "New content from …".
    @discardableResult
    func pullRemoteStrokes() -> Int {
        guard let page else { return 0 }
        let change = page.takeRemoteChange()
        guard !change.isEmpty else { return 0 }
        if !selection.isEmpty, !Set(change.removed).isDisjoint(with: selection) { clearSelection() }
        canvas?.apply(change)
        strokeCount = canvas?.strokeCount ?? max(0, strokeCount + change.added.count - change.removed.count)
        refreshUndoState()
        if let id = currentPage?.id { thumbnails.invalidate(id) }
        // The core gave the strokes to this window only; the others follow.
        shareWithOtherWindows()
        return change.added.count
    }

    @discardableResult
    func pullRemoteChanges() -> Int {
        // A page read ahead may have changed too.
        readAhead = nil
        let arrived = pullRemoteStrokes()
        canvas?.redrawArrivedImages()
        title = notebook.title
        let before = Dictionary(pages.map { ($0.id, $0.modifiedMs) }, uniquingKeysWith: { a, _ in a })
        let currentID = currentPage?.id
        guard (try? reloadPages()) != nil else { return arrived }
        for info in pages where before[info.id] != info.modifiedMs {
            thumbnails.invalidate(info.id)
        }
        guard !pages.isEmpty else { return arrived }
        if let currentID, let index = pages.firstIndex(where: { $0.id == currentID }) {
            currentIndex = index
        } else if currentID != nil {
            // The open page was deleted elsewhere: show the nearest one.
            saveWork?.cancel()
            dirty = false
            page = nil
            do {
                try open(index: min(currentIndex, pages.count - 1))
                toast = EditorToast(message: L10n.tr("This page was deleted on another device"))
            } catch {
                report(error)
            }
        }
        return arrived
    }

    /// The pen box changed on another device.
    func reloadPresets() {
        guard let next = try? library.penPresets(), next != presets else { return }
        presets = next
        if let active = activePresetID, !next.contains(where: { $0.id == active }) {
            activePresetID = nil
        }
    }
}

// MARK: - Canvas delegate

extension NotebookEditorModel: InkCanvasDelegate {
    var activeTool: EditorTool { tool }
    var activeStyle: InkStyle { activeStyleValue }
    var eraserRadius: Float { Float(Units.mm(eraserSizeMM)) / 2 }

    func canvasOutline(style: InkStyle, points: [InkSample]) -> [Float] {
        library.strokeOutline(style: style, points: points)
    }

    func canvasWetStroke(style: InkStyle) -> WetInkStroke {
        library.wetStroke(style: style)
    }

    func canvasCommitStroke(style: InkStyle, points: [InkSample]) -> InkStroke? {
        guard let page, !points.isEmpty else { return nil }
        do {
            let stroke = try page.addStroke(style: style, points: points)
            strokeCount += 1
            refreshUndoState()
            markEdited()
            return stroke
        } catch {
            report(error)
            return nil
        }
    }

    func canvasErase(path: [InkSample], radius: Float, partial: Bool) -> InkPageChange {
        guard let page, !path.isEmpty else { return InkPageChange() }
        do {
            // The M4 core takes the eraser filter (PEN-11); the preview on the
            // canvas applies it too, so both erase the same strokes.
            let change: InkPageChange
            if let board {
                let filter = eraserFilter
                change = try partial
                    ? board.erasePartialFiltered(along: path, radius: radius, filter: filter)
                    : board.eraseStrokesFiltered(along: path, radius: radius, filter: filter)
            } else {
                change = try partial
                    ? page.erasePartial(along: path, radius: radius)
                    : page.eraseStrokes(along: path, radius: radius)
            }
            strokeCount = max(0, strokeCount + change.added.count - change.removed.count)
            refreshUndoState()
            if !change.isEmpty {
                markEdited()
                // Flow 11: after the first eraser stroke, the undo gesture.
                if tool == .eraser, AppSettings.shared.twoFingerTap { Tips.shared.show(.twoFingerUndo) }
            }
            return change
        } catch {
            report(error)
            return InkPageChange()
        }
    }

    func canvasLasso(polygon: [Float]) -> [String] {
        (try? page?.selectLasso(polygon: polygon)) ?? []
    }

    func canvasTransform(ids: [String], by transform: CGAffineTransform) -> InkPageChange {
        guard let page else { return InkPageChange() }
        do {
            let change = try page.transform(ids: ids, by: transform)
            refreshUndoState()
            if !change.isEmpty { markEdited() }
            return change
        } catch {
            report(error)
            return InkPageChange()
        }
    }

    func canvasSelectionChanged(_ ids: [String], bounds: CGRect?) {
        selection = ids
        if !ids.isEmpty { Tips.shared.done(.lasso, message: L10n.tr("Selected. Drag it anywhere.")) }
        if ids.isEmpty {
            canvasSelection = .empty
            selectionBounds = nil
        } else if canvasSelection.isEmpty {
            // M1 path (tests, M1 core): ids are strokes.
            canvasSelection = InkSelection(strokes: ids)
            selectionBounds = bounds
        }
    }

    func canvasDidSeePencil() {
        guard !PenInputSettings.seenPencil else { return }
        PenInputSettings.seenPencil = true
        if refreshFingerDrawing() {
            // e2-pen-seen: what changed and how to turn it back.
            toast = EditorToast(message: L10n.tr("Pen found. Finger drawing is off on this device now: one finger scrolls, the pen writes."),
                                actionTitle: L10n.tr("Turn back on")) { [weak self] in self?.toggleFingerDrawing() }
        }
    }

    /// Draw with finger from the editor's bar (#195): on or off on this
    /// device, at once.
    func toggleFingerDrawing() {
        PenInputSettings.fingerDrawing = fingerDraws ? "never" : "always"
        refreshFingerDrawing()
        if fingerDraws {
            // e2-finger: one finger draws now, so say how to scroll, and how to turn it off.
            toast = EditorToast(message: L10n.tr("Finger drawing on for this device. Scroll with two fingers."),
                                actionTitle: L10n.tr("Turn off")) { [weak self] in self?.toggleFingerDrawing() }
        }
    }

    /// Follows the device's Draw with finger setting, also when Settings
    /// changes it while the notebook is open. Returns whether it changed.
    @discardableResult
    func refreshFingerDrawing() -> Bool {
        let draws = PenInputSettings.fingerDraws
        guard draws != fingerDraws else { return false }
        fingerDraws = draws
        canvas?.updateFingerMode()
        return true
    }

    func canvasUndo() {
        undo()
        Tips.shared.done(.twoFingerUndo, message: L10n.tr("Undone. Works for every tool."))
    }
    func canvasRedo() { redo() }

    func canvasFitEverything() {
        fitContent()
    }

    var canvasFlowPages: [InkPageInfo] { pages }
    var canvasFlowDirection: FlowDirection { flowDirection }
    var canvasFlowRightToLeft: Bool { isRightToLeft }

    func canvasOpenFlowPage(_ id: String) {
        go(toPage: id)
    }

    /// The flow shows page `id` while it scrolls: the title bar names it (nil when it is the live page).
    func canvasFlowVisiblePage(_ id: String) {
        let index = pages.firstIndex { $0.id == id }
        let shown = index == currentIndex ? nil : index
        if shown != visiblePageIndex { visiblePageIndex = shown }
    }

    /// A scroll is heading for page `id`: it is opened and its strokes read
    /// on another thread, so making it live when the scroll rests costs the
    /// main thread less (#180). One page at a time; the newest wish wins.
    /// Only with the core, which is safe to call from any thread.
    func canvasPrefetchFlowPage(_ id: String) {
        #if canImport(InksteadCore)
        let threadSafe = notebook is CoreNotebookBackend
        #else
        let threadSafe = false
        #endif
        guard threadSafe, id != currentPage?.id, readAhead?.id != id else { return }
        wantedAhead = id
        guard readingAhead == nil else { return }
        startReadAhead(id)
    }

    private func startReadAhead(_ id: String) {
        readingAhead = id
        let backend = UncheckedSendable(notebook)
        Self.readAheadQueue.async { [weak self] in
            let page = try? backend.value.openPage(id: id)
            let strokes = page.flatMap { try? $0.strokes() }
            let read = UncheckedSendable(page.flatMap { page in strokes.map { ReadAheadPage(id: id, page: page, strokes: $0) } })
            DispatchQueue.main.async {
                guard let self else { return }
                self.readingAhead = nil
                if let read = read.value, read.id != self.currentPage?.id { self.readAhead = read }
                if let wanted = self.wantedAhead, wanted != id, wanted != self.currentPage?.id {
                    self.startReadAhead(wanted)
                } else {
                    self.wantedAhead = nil
                }
            }
        }
    }

    /// The page read ahead, when it is `id` and was read in the last few
    /// seconds (a scroll rests soon after; an older read may be out of date,
    /// a version restored, say). Taken once.
    func takeReadAhead(_ id: String) -> ReadAheadPage? {
        defer { readAhead = nil }
        guard let readAhead, readAhead.id == id, ContinuousClock.now - readAhead.read < .seconds(3) else { return nil }
        return readAhead
    }

    static let readAheadQueue = DispatchQueue(label: "org.inkstead.readahead", qos: .userInitiated)

    func canvasFlowImage(_ page: InkPageInfo, size: CGSize, done: @escaping (UIImage) -> Void) {
        let look = appearance.map { paperAppearance($0, for: page) }
        flowImages.load(
            page, size: size, background: look?.page ?? .white, line: look?.templateLine ?? .lightGray,
            svg: { [weak self] in self?.pageSVG(page.id) },
            pictures: { [weak self] in self?.thumbnailPicture($0) },
            done: done
        )
    }

    /// Pencil double tap: the setting, or the system preference (PEN-06).
    func canvasPencilTap() {
        handleDoubleTap()
    }

    func switchToPreviousTool() {
        selectTool(previousTool)
    }

    /// Double tap as the system preference says (Pen T5); `preferred` is the person's
    /// setting in Settings > Apple Pencil, passed in by tests.
    func systemDoubleTap(preferred: UIPencilPreferredAction = UIPencilInteraction.preferredTapAction) {
        switch preferred {
        case .ignore:
            break
        case .switchPrevious:
            selectTool(previousTool)
        case .showColorPalette, .showInkAttributes:
            showsPenBox.toggle()
        default:
            selectTool(tool == .eraser ? (previousTool == .eraser ? .pen(lastPen) : previousTool) : .eraser)
        }
    }

    /// Pencil Pro squeeze: the setting (PEN-06); "Follow system" is the palette.
    func canvasPencilSqueeze() {
        handleSqueeze()
    }

    /// Squeeze as the system preference says.
    func systemSqueeze(preferred: UIPencilPreferredAction = UIPencilInteraction.preferredSqueezeAction) {
        switch preferred {
        case .ignore:
            break
        case .switchEraser:
            selectTool(tool == .eraser ? .pen(lastPen) : .eraser)
        case .switchPrevious:
            selectTool(previousTool)
        default:
            showsPenBox.toggle()
        }
    }
}

/// Page thumbnails rendered from the SVG previews the core saves, cached per
/// page, modification time and turn (rotating a page does not change its
/// modification time).
final class ThumbnailCache {
    private let cache = NSCache<NSString, UIImage>()

    /// `countLimit` 0 keeps as many as memory allows.
    init(countLimit: Int = 0) {
        cache.countLimit = countLimit
    }
    private let queue = DispatchQueue(label: "org.inkstead.thumbnails", qos: .utility, attributes: .concurrent)
    private var generation: [String: Int] = [:]

    func invalidate(_ pageID: String) {
        generation[pageID, default: 0] += 1
    }

    /// Every thumbnail is drawn again (the notebook's direction changed).
    func invalidateAll() {
        cache.removeAllObjects()
        for key in generation.keys { generation[key, default: 0] += 1 }
        epoch += 1
    }

    /// Bumped by `invalidateAll`, for pages never invalidated one by one.
    private var epoch = 0

    private func key(_ page: InkPageInfo) -> NSString {
        "\(page.id)-\(page.modifiedMs)-\(page.rotation)-\(generation[page.id] ?? 0)-\(epoch)" as NSString
    }

    func cached(_ page: InkPageInfo) -> UIImage? {
        cache.object(forKey: key(page))
    }

    /// Renders the thumbnail in the background and calls `done` on the main thread.
    func load(
        _ page: InkPageInfo, size: CGSize, background: UIColor, line: UIColor, rtl: Bool = false,
        svg: @escaping () -> String?, pictures: ((String) -> CGImage?)? = nil, done: @escaping (UIImage) -> Void
    ) {
        let key = key(page)
        if let image = cache.object(forKey: key) {
            done(image)
            return
        }
        queue.async { [cache] in
            let text = svg()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            format.opaque = true
            let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
                let ctx = context.cgContext
                background.setFill()
                context.fill(CGRect(origin: .zero, size: size))
                // The template is drawn here from its name, so a thumbnail looks
                // right even if the preview carries only the ink. A turned page's
                // paper turns with it, as the preview's ink does (PAG-28).
                let shown = page.shownSize
                let scale = min(size.width / shown.width, size.height / shown.height)
                ctx.saveGState()
                ctx.scaleBy(x: scale, y: scale)
                ctx.concatenate(InkPageTurn(rotation: page.rotation, size: page.size).toView)
                // The margin on the side the notebook starts from, as on the page (Arabic audit).
                PaperTemplate.draw(page.template, in: ctx, size: page.size, line: line.cgColor, rtl: rtl)
                ctx.restoreGState()
                if let text, let svg = SVGImage(text) {
                    // A scanned page shows its scan, not a blank page.
                    svg.draw(in: ctx, rect: CGRect(origin: .zero, size: size), pictures: pictures)
                }
            }
            cache.setObject(image, forKey: key)
            DispatchQueue.main.async { done(image) }
        }
    }

    private static let pictures = NSCache<NSString, CGImage>()

    /// A picture file, small enough for thumbnails, kept once read.
    static func picture(at path: String, maxPixels: Int = 480) -> CGImage? {
        let key = "\(path)#\(maxPixels)" as NSString
        if let cached = pictures.object(forKey: key) { return cached }
        guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        pictures.setObject(image, forKey: key)
        return image
    }
}

// MARK: - Screen reader actions on the page (UI-20)

extension NotebookEditorModel: PageAccessibilityCommands {
    var canRecognizePage: Bool { page != nil && !isRecognizingPage }

    /// "Recognize this page": the background recognition for search, run
    /// now. VoiceOver hears "Recognizing page…" and then the result.
    func recognizePage() {
        guard let page, !isRecognizingPage else { return }
        isRecognizingPage = true
        let box = UncheckedInkPage(page)
        Task { @MainActor in
            Announcer.say(AL.tr("Recognizing page…"))
            let text = await Task.detached(priority: .userInitiated) { try? box.page.recognizePage() }.value
            isRecognizingPage = false
            // Still the same page: show the result on it.
            guard self.page === box.page, let canvas else { return }
            canvas.pageView.describe(number: currentIndex + 1, count: pages.count, recognized: text)
            Announcer.say(text.map { AL.tr("Handwriting: \(PageDescription.spoken($0))") } ?? AL.tr("No handwriting recognized"))
        }
    }
}

private struct UncheckedInkPage: @unchecked Sendable {
    let page: PageBackend
    init(_ page: PageBackend) { self.page = page }
}

/// A page of the flow opened and read on another thread (#180).
struct ReadAheadPage {
    let id: String
    let page: PageBackend
    let strokes: [InkStroke]
    var read = ContinuousClock.now
}

// MARK: - Flow 14: Copy to notes

extension NotebookEditorModel {
    /// A note view went on a page (`copyViewToNote`): the core added a text box as one undo step on that page and
    /// saved it. Redraw it when the page is in view; a new page joins the pages and is shown. `onEdit` runs at the
    /// next edit after the copy (the toast with Undo goes then).
    func viewCopied(_ copy: AIViewCopy, onEdit: @escaping () -> Void) {
        thumbnails.invalidate(copy.pageId)
        if copy.newPage {
            pullRemoteChanges()
            go(toPage: copy.pageId)
        } else if copy.pageId == currentPage?.id {
            apply(copy.change)
        } else {
            go(toPage: copy.pageId)
        }
        // Set after the redraw, which counts as an edit itself.
        onNextEdit = onEdit
    }

    /// Undo in the views' toast, offered only until the next edit: the page's own undo takes the copy off again; a
    /// page made for the copy goes to Deleted pages, as on Android, so no empty page is left.
    func undoViewCopy(_ copy: AIViewCopy) {
        onNextEdit = nil
        if copy.newPage {
            deletePage(copy.pageId)
            return
        }
        if copy.pageId != currentPage?.id { go(toPage: copy.pageId) }
        guard copy.pageId == currentPage?.id else { return }
        undo()
        thumbnails.invalidate(copy.pageId)
    }
}
