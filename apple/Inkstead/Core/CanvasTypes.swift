// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// App-side types for the M4 canvas API of the core (objects, layers, shapes,
// tools, outline, links, stickers, planners and handwriting blocks). Like
// InkTypes.swift they mirror the UniFFI records under their own names (all
// start with `Ink`), so the app builds the same way with the real core and
// with the stub. CoreAdapter+Canvas.swift converts; StubCanvas.swift fakes.
//
// The canvas protocols are separate from the M1 ones: a page, notebook or
// library backend that can do M4 also conforms to the Canvas protocol, and the
// editor reaches it with `as?`.

// MARK: - Pens

enum InkLineStyle: String, CaseIterable, Identifiable, Hashable, Codable {
    case solid, dashed, dotted
    var id: String { rawValue }

    var title: String {
        switch self {
        case .solid: CanvasL10n.tr("Solid")
        case .dashed: CanvasL10n.tr("Dashed")
        case .dotted: CanvasL10n.tr("Dotted")
        }
    }
}

/// The full pen of M4. `InkStyle` (tool, color, width) stays the input of the
/// M1 calls; this carries the rest (PEN-08, PEN-19, PEN-22, PEN-28).
struct InkPenStyle: Equatable, Hashable, Codable {
    var tool: InkTool
    var color: String
    var width: Float
    var lineStyle: InkLineStyle = .solid
    var opacity: Float = 1
    /// Calligraphy nib angle in degrees, 0 to 90 (PEN-28).
    var nibAngle: Float = 30
    /// Thick to thin ratio of the calligraphy nib.
    var ratio: Float = 6
    /// Shape fill, `#RRGGBBAA`, nil for none.
    var fill: String?
    /// Arrowheads: none, start, end, both.
    var heads: String = "none"
    /// Tape pattern: solid, stripes, dots, checks, washi.
    var pattern: String = "solid"
    /// Watercolor (PEN-34): how wet, 0 (Dry) to 1 (Wet), and the paper texture.
    var wetness: Float = 0.5
    var texture: Bool = true

    init(
        tool: InkTool, color: String, width: Float, lineStyle: InkLineStyle = .solid, opacity: Float = 1,
        nibAngle: Float = 30, ratio: Float = 6, fill: String? = nil, heads: String = "none", pattern: String = "solid",
        wetness: Float = 0.5, texture: Bool = true
    ) {
        self.tool = tool
        self.color = color
        self.width = width
        self.lineStyle = lineStyle
        self.opacity = opacity
        self.nibAngle = nibAngle
        self.ratio = ratio
        self.fill = fill
        self.heads = heads
        self.pattern = pattern
        self.wetness = wetness
        self.texture = texture
    }

    init(_ style: InkStyle) {
        self.init(tool: style.tool, color: style.color, width: style.width)
    }

    var inkStyle: InkStyle { InkStyle(tool: tool, color: color, width: width) }
}

// MARK: - Shapes, rulers and mirror

/// A recognized or panel shape: kind, the `.inkj` shape field and its outline.
struct InkShapeFit: Equatable {
    var kind: String
    /// JSON, the `.inkj` shape field.
    var params: String
    /// x0, y0, x1, y1, ... the shape's center line in page points.
    var outline: [Float]
}

/// The shapes of the shape panel (PEN-19, PEN-33). The raw values are the app's own
/// (kebab case, kept for saved choices); `coreName` is the core's.
enum InkShapeKind: String, CaseIterable, Identifiable {
    case line, arrow, doubleArrow = "double-arrow", curvedArrow = "curved-arrow"
    case rectangle, roundedRectangle = "rounded-rectangle", square, circle, ellipse
    case triangle, rightTriangle = "right-triangle", diamond, parallelogram, trapezoid
    case pentagon, hexagon, octagon, star, heart, cloud, speechBubble = "speech-bubble"
    case cylinder, cube, axes
    // M12 (PEN-33).
    case polyline, polygon, curve, arc, sine, pie, brace, callout

    var id: String { rawValue }

    /// The core's name: camel case (`doubleArrow`).
    var coreName: String {
        let parts = rawValue.split(separator: "-")
        return parts.enumerated().map { i, part in i == 0 ? String(part) : part.prefix(1).uppercased() + part.dropFirst() }.joined()
    }

    /// The kind for a core name (or one of the app's own spellings); nil for one this app doesn't know.
    init?(coreName: String) {
        if let kind = InkShapeKind.allCases.first(where: { $0.coreName == coreName || $0.rawValue == coreName }) {
            self = kind
        } else {
            return nil
        }
    }

    /// Polyline, closed polyline and curve are made tap by tap (PEN-33, shapes T10).
    var isPointKind: Bool { [.polyline, .polygon, .curve].contains(self) }

    /// The shapes new in M12, ringed in the panel (shapes T9). The core's `shape_new_kinds` says
    /// the same; this is the stub's answer.
    static let newInM12: [InkShapeKind] = [.polyline, .polygon, .curve, .arc, .sine, .pie, .brace, .callout]

    var title: String {
        switch self {
        case .line: CanvasL10n.tr("Line")
        case .arrow: CanvasL10n.tr("Arrow")
        case .doubleArrow: CanvasL10n.tr("Double arrow")
        case .curvedArrow: CanvasL10n.tr("Curved arrow")
        case .rectangle: CanvasL10n.tr("Rectangle")
        case .roundedRectangle: CanvasL10n.tr("Rounded rectangle")
        case .square: CanvasL10n.tr("Square")
        case .circle: CanvasL10n.tr("Circle")
        case .ellipse: CanvasL10n.tr("Ellipse")
        case .triangle: CanvasL10n.tr("Triangle")
        case .rightTriangle: CanvasL10n.tr("Right triangle")
        case .diamond: CanvasL10n.tr("Diamond")
        case .parallelogram: CanvasL10n.tr("Parallelogram")
        case .trapezoid: CanvasL10n.tr("Trapezoid")
        case .pentagon: CanvasL10n.tr("Pentagon")
        case .hexagon: CanvasL10n.tr("Hexagon")
        case .octagon: CanvasL10n.tr("Octagon")
        case .star: CanvasL10n.tr("Star")
        case .heart: CanvasL10n.tr("Heart")
        case .cloud: CanvasL10n.tr("Cloud")
        case .speechBubble: CanvasL10n.tr("Speech bubble")
        case .cylinder: CanvasL10n.tr("Cylinder")
        case .cube: CanvasL10n.tr("Cube")
        case .axes: CanvasL10n.tr("Coordinate axes")
        case .polyline: CanvasL10n.tr("Polyline")
        case .polygon: CanvasL10n.tr("Closed polyline")
        case .curve: CanvasL10n.tr("Curve")
        case .arc: CanvasL10n.tr("Arc")
        case .sine: CanvasL10n.tr("Wave")
        case .pie: CanvasL10n.tr("Pie")
        case .brace: CanvasL10n.tr("Braces")
        case .callout: CanvasL10n.tr("Callout")
        }
    }

    /// Lines are drawn start to end; the others corner to corner.
    var isLine: Bool { [.line, .arrow, .doubleArrow, .curvedArrow].contains(self) }
}

/// A group of the shape panel (shapes T9): `basic`, `lines` or `marks`, its shapes in panel order.
struct InkShapePanelGroup: Equatable, Identifiable {
    var id: String
    var kinds: [InkShapeKind]

    var title: String {
        switch id {
        case "basic": CanvasL10n.tr("Basic")
        case "lines": CanvasL10n.tr("Lines and curves")
        case "marks": CanvasL10n.tr("Marks")
        default: id
        }
    }

    /// The groups as the core has them (`shapes::PANEL_GROUPS`), for the stub.
    static let standard: [InkShapePanelGroup] = [
        InkShapePanelGroup(id: "basic", kinds: [
            .line, .arrow, .doubleArrow, .curvedArrow, .rectangle, .roundedRectangle, .square, .circle, .ellipse,
            .triangle, .rightTriangle, .diamond, .parallelogram, .trapezoid, .pentagon, .hexagon, .octagon,
            .star, .heart, .cloud, .cylinder, .cube,
        ]),
        InkShapePanelGroup(id: "lines", kinds: [.polyline, .polygon, .curve, .arc, .sine, .axes]),
        InkShapePanelGroup(id: "marks", kinds: [.pie, .brace, .callout, .speechBubble]),
    ]
}

/// A polyline, closed polyline or curve made tap by tap, and whether its points were thinned
/// (over 500: said once).
struct InkPointShape: Equatable {
    var fit: InkShapeFit
    var thinned: Bool
}

/// What a tap does while a shape is made point by point (shapes T10).
enum InkPointTap: String {
    case add, close, finish
}

/// One handle of a shape, in the shape's own coordinates (before the stroke's transform).
struct InkShapeHandle: Equatable {
    var id: String
    var x: Float
    var y: Float

    var point: CGPoint { CGPoint(x: CGFloat(x), y: CGFloat(y)) }
}

/// A shape after a handle drag, and what to show next to the pen (shapes T11, T12).
struct InkShapeHandleDrag: Equatable {
    var fit: InkShapeFit
    /// none, percent (a pie), cornerRadius or periods (a wave).
    var valueKind: String
    var value: Float

    /// "60 % · 40 %", "Corner 40"; nil when there is nothing to show.
    var label: String? {
        switch valueKind {
        case "percent":
            let part = Int(value.rounded())
            return CanvasL10n.format("%lld %% · %lld %%", part, 100 - part)
        case "cornerRadius":
            return CanvasL10n.format("Corner %lld", Int(value.rounded()))
        default:
            return nil
        }
    }
}

/// Mirrored ink (PEN-29): the axis through (x, y), turned by `angleDeg`.
struct InkMirror: Equatable, Hashable, Codable {
    /// vertical, horizontal or both.
    var kind: String
    var x: Float
    var y: Float
    var angleDeg: Float
}

/// Where the ruler, set square or protractor lies (PEN-21).
struct InkRulerPose: Equatable, Hashable, Codable {
    /// ruler, setsquare or protractor.
    var kind: String
    var x: Float
    var y: Float
    var angleDeg: Float
    /// Drawing scale: 100 means 1:100.
    var scale: Float
}

struct InkCommitOptions: Equatable {
    var scribble: Bool
    var mirror: InkMirror?
    var ruler: InkRulerPose?
    /// The new stroke's id, made at pen-down (pencil T3); nil: the core makes one.
    var strokeId: String? = nil
}

struct InkCommitResult: Equatable {
    var change: InkPageChange
    /// stroke, scribble or ruled.
    var kind: String
    /// The length of a ruled line, for the label next to the pen.
    var lengthPt: Float
}

struct InkMeasurement: Equatable {
    /// length, angle, area or perimeter.
    var kind: String
    var value: Float
    /// Ready to show, in the user's unit and digits.
    var label: String
}

// MARK: - Objects

/// Where ink written while a video played was in the video (PAG-27).
struct InkVideoTime: Equatable {
    var media: String
    var atMs: UInt64
}

enum InkObjectKind: String, CaseIterable, Hashable {
    case text, table, image, sticker, link, linkCard, frame, connector, checkbox, unknown
}

/// An object on a page (PAG-19). The shared base fields are typed; the whole
/// object is in `json` for the type-specific fields.
struct InkObject: Identifiable, Equatable {
    let id: String
    var kind: InkObjectKind
    var layer: String
    var z: String
    var x: Float
    var y: Float
    var w: Float
    /// Below zero the height grows with the content (text boxes).
    var h: Float
    /// Degrees, clockwise.
    var rot: Float
    var locked: Bool
    var group: String?
    var link: String?
    /// The whole object as JSON.
    var json: String
    /// Computed geometry: the connector route, x0, y0, x1, y1, ...
    var path: [Float]

    var rect: CGRect {
        CGRect(x: CGFloat(x), y: CGFloat(y), width: CGFloat(max(w, 0)), height: CGFloat(max(h, 0)))
    }

    /// The object's own fields, parsed from `json`.
    var fields: [String: Any] {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [:] }
        return object
    }

    func string(_ key: String) -> String? { fields[key] as? String }

    func number(_ key: String) -> Double? { (fields[key] as? NSNumber)?.doubleValue }

    func bool(_ key: String) -> Bool? { (fields[key] as? NSNumber)?.boolValue }

    /// A nested field, `style.color` style.
    func value(at path: String) -> Any? {
        var current: Any? = fields
        for part in path.split(separator: ".") {
            current = (current as? [String: Any])?[String(part)]
        }
        return current
    }

    /// The transform from object space (origin at x, y) to the page, with rotation around the center.
    var transform: CGAffineTransform {
        let r = rect
        let center = CGPoint(x: r.midX, y: r.midY)
        return CGAffineTransform(translationX: center.x, y: center.y)
            .rotated(by: CGFloat(rot) * .pi / 180)
            .translatedBy(x: -center.x, y: -center.y)
    }

    /// The axis-aligned box around the rotated object.
    var bounds: CGRect {
        rot == 0 ? rect : rect.applying(transform)
    }
}

/// A connection point on a shape or object (PAG-21).
struct InkAnchor: Equatable, Hashable {
    var name: String
    var x: Float
    var y: Float

    var point: CGPoint { CGPoint(x: CGFloat(x), y: CGFloat(y)) }
}

struct InkConnectorEnd: Equatable {
    var objectID: String?
    var anchor: String
    var x: Float
    var y: Float
}

/// What the lasso picks up (PEN-13).
struct InkSelectKinds: Equatable, Hashable, Codable {
    var ink = true
    var highlights = true
    var shapes = true
    var tape = true
    var images = true
    var text = true
    var stickers = true

    static let all = InkSelectKinds()
}

/// Strokes and objects picked by the lasso, a tap or a filter.
struct InkSelection: Equatable, Hashable {
    var strokes: [String] = []
    var objects: [String] = []
    /// Locked items the lasso left out (PAG-20).
    var lockedSkipped: Int = 0

    var isEmpty: Bool { strokes.isEmpty && objects.isEmpty }
    var count: Int { strokes.count + objects.count }
    var ids: [String] { strokes + objects }

    static let empty = InkSelection()
}

/// Smart alignment (PEN-24): the corrected move and the guides to draw.
struct InkSnap: Equatable {
    var dx: CGFloat
    var dy: CGFloat
    /// x1, y1, x2, y2, ... one segment per guide.
    var guides: [Float]
    /// Equal spacing between three or more items, in points.
    var spacing: Float?
}

/// Erase only some kinds (PEN-11).
struct InkEraseFilter: Equatable, Hashable, Codable {
    var ink = true
    var highlights = true
    var shapes = true
    var tape = true
    var color: String?
    var layer: String?

    static let none = InkEraseFilter()

    /// Whether anything is filtered out.
    var isActive: Bool { !(ink && highlights && shapes && tape) || color != nil || layer != nil }
}

// MARK: - Layers and outline

/// A layer of the notebook, seen from one page (PEN-20).
struct InkLayer: Identifiable, Equatable, Hashable {
    let id: String
    var name: String
    var order: Int
    var visible: Bool
    var locked: Bool
    var opacity: Float
    /// Hidden on the page the list was made for, but visible elsewhere.
    var hiddenOnPage: Bool
    /// Set for layers in "Deleted layers".
    var deletedAtMs: Int64?

    var isDeleted: Bool { deletedAtMs != nil }
    /// Drawn on this page.
    var isShown: Bool { visible && !hiddenOnPage && !isDeleted }

    /// Days left before a deleted layer is gone for good (30-day soft delete).
    func daysLeft(now: Date = Date()) -> Int {
        guard let deletedAtMs else { return 30 }
        let deleted = Date(timeIntervalSince1970: Double(deletedAtMs) / 1000)
        let days = now.timeIntervalSince(deleted) / 86_400
        return max(0, 30 - Int(days.rounded(.down)))
    }
}

/// An outline item (PAG-11).
struct InkOutlineItem: Identifiable, Equatable, Hashable {
    let id: String
    var title: String
    var pageID: String
    var y: Float
    /// "" at the top level.
    var parent: String
    /// Fractional index among its siblings.
    var order: String
    var pageDeleted: Bool
}

// MARK: - Links

/// Where an ink link goes (PAG-12).
struct InkLinkTarget: Equatable {
    /// page, note, document, web or missing.
    var kind: String
    var path: String
    var pageID: String?
    var heading: String?
    var page: Int?
    var url: String?
}

// MARK: - Stickers

struct InkStickerPack: Identifiable, Equatable, Hashable {
    let id: String
    var name: String
    var builtin: Bool
    var hidden: Bool
}

struct InkSticker: Identifiable, Equatable, Hashable {
    let id: String
    var name: String
    var keywords: [String]
    /// png, svg or inkj.
    var kind: String
    /// The file, absolute or relative to the library root.
    var path: String
}

// MARK: - Planners

/// What the planner builder asks the core to make (PAG-22, LRN-15).
struct InkPlannerSpec: Equatable {
    var title: String
    /// `2027-01`
    var from: String
    /// `2027-12`
    var to: String
    /// year, month, week, day
    var pages: [String]
    /// monday, sunday or saturday
    var weekStart: String
    /// en, nl or ar
    var locale: String
    var hijri: Bool
    /// light, calm or colorful
    var style: String
    /// a4, letter, a5
    var paper: String
    /// columns or rows
    var weekLayout: String
}

/// A computed template (planners): drawn by the app under the ink.
struct InkTemplateArt: Equatable {
    var paths: [InkArtPath]
    var texts: [InkArtText]
    var hotspots: [InkHotspot]
    var slots: [InkDaySlot]
}

struct InkArtPath: Equatable {
    var outline: [Float]
    var color: String
    var fill: Bool
}

struct InkArtText: Equatable {
    var x: Float
    var y: Float
    var size: Float
    var text: String
    var weight: Int
    /// start, center or end.
    var align: String
    var rtl: Bool
}

/// A tap area that opens another planner page.
struct InkHotspot: Equatable {
    var rect: CGRect
    var pageID: String
}

/// The area of one day on a week or day page, for calendar events.
struct InkDaySlot: Equatable {
    var date: String
    var rect: CGRect
}

// MARK: - Handwriting blocks

/// A new handwriting block's files (MD-18).
struct InkBlockFile: Equatable {
    var svgPath: String
    var inkjPath: String
    /// The line to put in the note.
    var embed: String
    var width: Float
    var height: Float
}

// MARK: - Backends

/// The M4 calls on a library. CoreLibraryBackend and StubLibraryBackend conform.
protocol CanvasLibraryBackend: AnyObject {
    func recognizeShape(style: InkPenStyle, points: [InkSample], always: Bool) -> InkShapeFit?
    func adjustShape(_ fit: InkShapeFit, x: Float, y: Float) -> InkShapeFit
    func panelShape(kind: String, rect: CGRect) -> InkShapeFit
    /// The watercolor brush (PEN-34): the paper tile, the wetness steps (Dry, Medium, Wet) and the
    /// share of pixels that differ between two RGBA images.
    func watercolorTile() -> InkWatercolorTile
    func watercolorWetnessSteps() -> [Float]
    func watercolorImageDiff(_ a: Data, _ b: Data, tolerance: UInt8) -> Float
    /// The shape panel's groups and the shapes it rings as new (PEN-33).
    func shapePanelGroups() -> [InkShapePanelGroup]
    func shapeNewKinds() -> [InkShapeKind]
    /// What a tap at (x, y) does to a shape made point by point (`points` x0, y0, ...).
    func pointShapeTap(points: [Float], x: Float, y: Float, doubleTap: Bool) -> InkPointTap
    /// The polyline, closed polyline or curve through `points`; nil for fewer than two points.
    func pointShape(kind: InkShapeKind, points: [Float], closed: Bool) -> InkPointShape?
    /// A shape's handles (its `params` JSON), in its own coordinates.
    func shapeHandles(params: String) -> [InkShapeHandle]
    func shapeHandle(params: String, at point: CGPoint, radius: Float) -> String?
    /// Handle `id` moved to `point`; `all`: a held finger gives every corner the radius.
    func dragShapeHandle(params: String, id: String, to point: CGPoint, all: Bool) -> InkShapeHandleDrag?
    func snapRulerAngle(_ degrees: Float) -> Float
    /// The ruler's body in page points; its edges are the ones strokes snap to (#168).
    func rulerOutline(_ pose: InkRulerPose) -> [CGPoint]
    /// The pose turned to `degrees` around the middle of the tool.
    func rulerTurned(_ pose: InkRulerPose, to degrees: Float) -> InkRulerPose
    /// The ruled centerline of a stroke drawn so far, empty when it is not along an edge.
    func rulerStroke(_ points: [CGPoint], along pose: InkRulerPose) -> [CGPoint]

    func resolveInkLink(_ target: String, from path: String) throws -> InkLinkTarget
    func pageBacklinks(notebookPath: String, pageID: String) throws -> [Mention]
    func createWhiteboard(in parent: String, title: String) throws -> LibraryEntry

    func stickerPacks() throws -> [InkStickerPack]
    func stickers(packID: String, query: String, language: String) throws -> [InkSticker]
    func setPackHidden(_ id: String, hidden: Bool) throws
    func exportPack(_ id: String, to destination: String) throws
    func importPack(zip: String) throws -> InkStickerPack
    func stickerFromSelection(
        notebookID: String, pageID: String, selection: InkSelection, name: String, packID: String
    ) throws -> InkSticker
    func stickerFromImage(png: Data, name: String, packID: String) throws -> InkSticker

    func createPlanner(in parent: String, spec: InkPlannerSpec) throws -> LibraryEntry

    func createInkBlock(notePath: String, width: Float, height: Float, background: String) throws -> InkBlockFile
    func openInkBlock(inkjPath: String) throws -> PageBackend
    func setInkBlockSize(inkjPath: String, width: Float, height: Float) throws
}

/// The M4 calls on a notebook.
protocol CanvasNotebookBackend: AnyObject {
    func layers(pageID: String) throws -> [InkLayer]
    @discardableResult func addLayer(name: String, above: String?, pageID: String) throws -> InkLayer?
    func updateLayer(_ layer: InkLayer, pageID: String) throws
    func setLayerHidden(_ id: String, on pageID: String, hidden: Bool) throws
    func moveLayer(_ id: String, to index: Int) throws
    @discardableResult func duplicateLayer(_ id: String, pageID: String) throws -> InkLayer?
    func deleteLayer(_ id: String) throws
    func restoreLayer(_ id: String) throws
    func mergeLayerDown(_ id: String) throws

    func moveItems(from pageID: String, selection: InkSelection, to targetPageID: String, by transform: CGAffineTransform) throws
    func insertSpace(pageID: String, y: Float, dy: Float, pushToNext: Bool) throws -> [String]
    func setPageLocked(_ pageID: String, locked: Bool) throws
    func opensInRead() -> Bool
    func setOpensInRead(_ read: Bool) throws
    func pageFlow() -> FlowDirection
    func setPageFlow(_ flow: FlowDirection) throws
    func addWhiteboardPage(at index: Int) throws -> InkPageInfo

    func outline() throws -> [InkOutlineItem]
    @discardableResult func addOutline(title: String, pageID: String, y: Float, parent: String) throws -> InkOutlineItem?
    func updateOutline(_ item: InkOutlineItem) throws
    func deleteOutline(_ id: String) throws
    func sortOutlineByPage() throws

    func addAsset(_ data: Data, ext: String) throws -> String
    /// The absolute file path for an object's `src`.
    func assetPath(_ src: String) -> String
    func exportPDF(to destination: String, pageIDs: [String], layerIDs: [String], tape: Bool) throws

    func plannerPage(date: String) -> String?
    func templateArt(pageID: String) -> InkTemplateArt?
    func placeSticker(packID: String, stickerID: String) throws -> String
}

/// The M4 calls on a page.
protocol CanvasPageBackend: AnyObject {
    func commit(style: InkPenStyle, points: [InkSample], options: InkCommitOptions) throws -> InkCommitResult
    func addShape(style: InkPenStyle, fit: InkShapeFit) throws -> InkPageChange
    /// A panel shape fitted to the page: a wave started on coordinate axes runs along them (PEN-33).
    func fitShapeToPage(_ fit: InkShapeFit) -> InkShapeFit
    /// How to draw watercolor stroke `id`; nil for any other stroke (PEN-34).
    func watercolorPaint(_ id: String, darkPage: Bool, eInk: Bool) throws -> InkWatercolorPaint?
    /// The core's reference render of a watercolor stroke on white paper: RGBA, top row first.
    func watercolorReference(_ id: String, origin: CGPoint, width: Int, height: Int, scale: Float, darkPage: Bool) throws -> Data?
    /// A shape stroke's new shape after a handle drag. One undo step.
    func reshape(_ id: String, fit: InkShapeFit) throws -> InkPageChange
    func measure(ids: [String], scale: Float) throws -> InkMeasurement?

    func objects() throws -> [InkObject]
    func objects(in rect: CGRect) throws -> [InkObject]
    func strokes(in rect: CGRect) throws -> [InkStroke]
    func addObject(json: String) throws -> InkObject
    func updateObject(_ id: String, patch: String) throws -> InkPageChange
    func objectText(_ id: String, cell: String?) throws -> String
    /// One typed edit of a text box, table cell, sticky note, label or frame name (PAG-15): the
    /// object as it is now, so the page, VoiceOver and other views follow the typing.
    func editObjectText(_ id: String, cell: String?, start: Int, length: Int, text: String) throws -> InkPageChange
    /// Ticks or clears a checkbox (PAG-21). One undo step.
    func toggleCheckbox(_ id: String) throws -> InkPageChange
    /// Ungroup on a sticky note (PAG-26): its text and pictures become loose objects, its ink
    /// loose ink. One undo step.
    func ungroupSticky(_ id: String) throws -> InkPageChange
    /// A video on the page plays from `atMs`, or nothing plays (nil): ink written meanwhile is tied
    /// to its time (PAG-27).
    func setVideoPlaying(_ media: String?, atMs: UInt64) throws
    /// The video time of the ink at a page point: the video and where to play from (PAG-27).
    func videoTime(at point: CGPoint, radius: CGFloat) -> InkVideoTime?
    func tableEdit(_ id: String, op: String, index: Int, to: Int) throws -> InkPageChange
    func tableMarkdown(_ id: String) throws -> String
    func tableTSV(_ id: String) throws -> String
    func anchors(_ id: String) throws -> [InkAnchor]
    func connect(from: InkConnectorEnd, to: InkConnectorEnd, route: String, heads: String) throws -> InkObject
    func mermaid(_ selection: InkSelection) throws -> String

    func select(polygon: [Float], mostly: Bool, kinds: InkSelectKinds) throws -> InkSelection
    func selectRect(_ rect: CGRect, mostly: Bool, kinds: InkSelectKinds) throws -> InkSelection
    func hit(x: Float, y: Float, radius: Float) throws -> InkSelection
    /// Circle to lasso (PEN-35): at the hold of a stroke, what its loop holds by the lasso's rule
    /// (`points` x0, y0, ... in page points); nil when it is no closed loop around something, or
    /// `tool` never selects (tape, the highlighter while it fills).
    func circleToLasso(tool: InkTool, fillMode: Bool, points: [Float], mostly: Bool, kinds: InkSelectKinds) -> InkSelection?
    func mirrorGroup(_ id: String) throws -> InkSelection

    func transformItems(_ selection: InkSelection, by transform: CGAffineTransform) throws -> InkPageChange
    func reorder(_ selection: InkSelection, op: String) throws -> InkPageChange
    func group(_ selection: InkSelection) throws -> String
    func ungroup(_ id: String) throws -> InkPageChange
    func setLocked(_ selection: InkSelection, locked: Bool) throws -> InkPageChange
    func setStyle(_ selection: InkSelection, color: String?, width: Float?) throws -> InkPageChange
    func moveToLayer(_ selection: InkSelection, layerID: String) throws -> InkPageChange
    func setActiveLayer(_ layerID: String) throws

    func snap(_ selection: InkSelection, dx: Float, dy: Float, grid: Bool, objects: Bool) throws -> InkSnap
    func align(_ selection: InkSelection, how: String) throws -> InkPageChange
    func distribute(_ selection: InkSelection, axis: String) throws -> InkPageChange
    func straighten(_ selection: InkSelection) throws -> InkPageChange
    func reflow(_ selection: InkSelection, width: Float, rtl: Bool?) throws -> InkPageChange
    func restyle(_ selection: InkSelection, amount: Float) throws -> InkPageChange
    func restoreOriginal(_ selection: InkSelection) throws -> InkPageChange
    func restylePreview(_ selection: InkSelection, amount: Float) throws -> [InkStroke]

    func eraseStrokesFiltered(along path: [InkSample], radius: Float, filter: InkEraseFilter) throws -> InkPageChange
    func erasePartialFiltered(along path: [InkSample], radius: Float, filter: InkEraseFilter) throws -> InkPageChange
    func eraseAll(_ filter: InkEraseFilter) throws -> InkPageChange
    func countMatching(_ filter: InkEraseFilter) throws -> Int

    func copy(_ selection: InkSelection) throws -> String
    func paste(_ fragment: String, x: Float, y: Float) throws -> InkPageChange
    func fragmentSVG(_ fragment: String) throws -> String
    func contentBounds() throws -> CGRect
    func minimapSVG() throws -> String
}

// MARK: - Helpers

extension InkObject {
    /// A new object's JSON with the PAG-19 base fields. The core assigns `id`,
    /// `layer` and `z` when they are missing.
    static func json(type: String, rect: CGRect, extra: [String: Any] = [:]) -> String {
        var object: [String: Any] = [
            "type": type,
            "x": Double(rect.minX), "y": Double(rect.minY),
            "w": Double(rect.width), "h": Double(rect.height),
            "rot": 0, "locked": false,
        ]
        for (key, value) in extra { object[key] = value }
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }

    /// An RFC 7386 merge patch from a dictionary.
    static func patch(_ fields: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys]) else { return "{}" }
        return String(decoding: data, as: UTF8.self)
    }
}

extension CGRect {
    /// x0, y0, x1, y1 of the four corners, for lasso polygons.
    var polygon: [Float] {
        [Float(minX), Float(minY), Float(maxX), Float(minY), Float(maxX), Float(maxY), Float(minX), Float(maxY)]
    }
}
