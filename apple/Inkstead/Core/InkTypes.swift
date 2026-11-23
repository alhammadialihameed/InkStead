// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// App-side value types for the ink API of the core. They mirror the UniFFI
// records (InkPoint, StrokeStyle, StrokeView, PageSummary, PenPreset,
// PageChange, Affine) under their own names, so the app builds the same way
// with the real core and with the in-memory stub. Only CoreAdapter.swift
// converts between the two.

/// The four pens of PEN-07, and the M4 pens and tape (PEN-22, PEN-28).
enum InkTool: String, CaseIterable, Identifiable, Hashable, Codable {
    case ballpoint, fountain, pencil, highlighter
    case calligraphy, softpaint, brush, tape
    /// The watercolor brush (PEN-34, M12).
    case watercolor

    var id: String { rawValue }

    /// The four pens of M1. The PDF reader and the M1 pen box list these;
    /// `allCases` stays at these four so they keep doing that.
    static var allCases: [InkTool] { [.ballpoint, .fountain, .pencil, .highlighter] }

    /// Every pen the notebook editor offers (PEN-07 and PEN-28). Tape has its own tool.
    static let notebookPens: [InkTool] = [.ballpoint, .fountain, .pencil, .highlighter, .calligraphy, .softpaint, .brush, .watercolor]

    var name: String {
        switch self {
        case .ballpoint: L10n.tr("Ballpoint")
        case .fountain: L10n.tr("Fountain pen")
        case .pencil: L10n.tr("Pencil")
        case .highlighter: L10n.tr("Highlighter")
        case .calligraphy: CanvasL10n.tr("Calligraphy pen")
        case .softpaint: CanvasL10n.tr("SoftPaint")
        case .brush: CanvasL10n.tr("Brush")
        case .tape: CanvasL10n.tr("Tape")
        case .watercolor: CanvasL10n.tr("Watercolor")
        }
    }

    /// Width range in points (PEN-08: 0.1 to 20 mm for pens, 1 to 30 mm for the highlighter).
    var widthRange: ClosedRange<Double> {
        switch self {
        case .highlighter, .tape: Units.mm(1)...Units.mm(30)
        default: Units.mm(0.1)...Units.mm(20)
        }
    }

    /// The width quick buttons, in millimetres.
    var quickWidthsMM: [Double] {
        switch self {
        case .ballpoint: [0.3, 0.5, 0.8, 1.2, 2]
        case .fountain: [0.5, 0.7, 1, 1.5, 2.5]
        case .pencil: [0.4, 0.6, 1, 1.5, 3]
        case .highlighter: [3, 5, 8, 12, 20]
        case .calligraphy: [1, 2, 3, 4.5, 6]
        case .softpaint: [2, 4, 6, 10, 16]
        case .brush: [1, 2, 4, 6, 10]
        case .tape: [3, 5, 8, 12, 20]
        case .watercolor: [4, 8, 10, 14, 20]
        }
    }
}

/// One input sample, in page points. Pressure is 0...1, altitude and azimuth
/// in radians, time in milliseconds since the stroke started. A value the
/// device can't measure is negative (pressure, altitude) or NaN (azimuth).
struct InkSample: Equatable {
    var x: Float
    var y: Float
    var pressure: Float
    var altitude: Float
    var azimuth: Float
    var tMs: UInt32

    var point: CGPoint { CGPoint(x: CGFloat(x), y: CGFloat(y)) }
}

struct InkStyle: Equatable, Hashable, Codable {
    var tool: InkTool
    /// `#RRGGBBAA`, sRGB.
    var color: String
    /// Base width in points.
    var width: Float
}

/// A committed stroke as the core returns it: the closed outline polygon to fill.
struct InkStroke: Identifiable, Equatable {
    let id: String
    var style: InkStyle
    var bbox: CGRect
    /// x0, y0, x1, y1, ... in page points.
    var outline: [Float]
    var opacity: Float

    // M4 fields (output only; an M1 core leaves them at these defaults).
    /// The layer, "" for the notebook's first layer.
    var layer: String = ""
    /// Fractional index, shared with objects (PAG-19).
    var z: String = ""
    /// The `.inkj` shape field as JSON, for recognized and panel shapes (PEN-18, PEN-19).
    var shape: String?
    /// The filled interior of a shape, drawn under the outline.
    var fillOutline: [Float] = []
    var fillColor: String?
    /// Tape pattern: solid, stripes, dots, checks, washi (PEN-22).
    var pattern: String?
    var mirrorOf: String?
    var group: String?
}

struct InkPageInfo: Identifiable, Equatable, Hashable {
    let id: String
    var index: Int
    var template: String
    var width: CGFloat
    var height: CGFloat
    var bookmarked: Bool
    var modifiedMs: Int64
    /// "paper" or "whiteboard" (PAG-13).
    var kind: String = "paper"
    var locked: Bool = false
    /// `2027`, `2027-03`, `2027-W11` or `2027-03-15` on planner pages (PAG-22).
    var plannerDate: String?
    /// How the page is shown, clockwise: 0, 90, 180 or 270 (PAG-28). `width` and `height`
    /// stay the page's own size.
    var rotation: Int = 0

    var size: CGSize { CGSize(width: width, height: height) }
    var isWhiteboard: Bool { kind == "whiteboard" }
    /// The page as shown: width and height swap at 90 and 270 (a turned A4 portrait page
    /// shows as landscape).
    var shownSize: CGSize { InkPageTurn(rotation: rotation, size: size).shownSize }
}

/// How a turned page is shown (PAG-28), the core's `turn::PageTurn` for UIKit. The page view
/// keeps the page's own size and turns about its center, so UIKit sends every touch through
/// the turn: the core only ever sees page coordinates.
struct InkPageTurn: Equatable {
    /// 0, 90, 180 or 270.
    let rotation: Int
    let size: CGSize

    init(rotation: Int, size: CGSize) {
        self.rotation = ((Int((Double(rotation) / 90).rounded()) % 4 + 4) % 4) * 90
        self.size = size
    }

    var isTurned: Bool { rotation != 0 }

    var shownSize: CGSize {
        rotation % 180 == 0 ? size : CGSize(width: size.height, height: size.width)
    }

    /// The turn about the page's center, for `UIView.transform`.
    var viewTransform: CGAffineTransform {
        CGAffineTransform(rotationAngle: CGFloat(rotation) * .pi / 180)
    }

    /// From page coordinates to the turned page as shown, origin top left.
    var toView: CGAffineTransform {
        let (w, h) = (size.width, size.height)
        switch rotation {
        case 90: return CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: h, ty: 0)
        case 180: return CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: w, ty: h)
        case 270: return CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: w)
        default: return .identity
        }
    }

    /// From the turned page as shown back to page coordinates: where a touch lands.
    var toPage: CGAffineTransform { toView.inverted() }

    /// The rotation after `quarters` quarter turns, clockwise when positive.
    static func turned(_ rotation: Int, by quarters: Int) -> Int {
        ((((rotation / 90) + quarters) % 4 + 4) % 4) * 90
    }
}

/// A page in the notebook's Deleted pages (PAG-08), kept 30 days.
struct InkDeletedPage: Identifiable, Equatable, Hashable {
    /// The page; its `index` is where it comes back when restored now.
    var page: InkPageInfo
    var deletedMs: Int64
    /// Whole days until it is removed for good; 0 when due.
    var daysLeft: Int

    var id: String { page.id }
    var number: Int { page.index + 1 }
}

struct InkPreset: Identifiable, Equatable, Hashable, Codable {
    let id: String
    var name: String
    var style: InkStyle
}

/// What to redraw after an edit, undo or redo.
struct InkPageChange: Equatable {
    var added: [InkStroke] = []
    var removed: [String] = []
    /// Objects added or changed (M4).
    var addedObjects: [InkObject] = []
    var removedObjects: [String] = []

    var isEmpty: Bool { added.isEmpty && removed.isEmpty && addedObjects.isEmpty && removedObjects.isEmpty }

    /// Both changes, this one first.
    func merged(with other: InkPageChange) -> InkPageChange {
        InkPageChange(
            added: added.filter { !other.removed.contains($0.id) } + other.added,
            removed: removed + other.removed,
            addedObjects: addedObjects.filter { !other.removedObjects.contains($0.id) } + other.addedObjects,
            removedObjects: removedObjects + other.removedObjects
        )
    }
}

/// The notebook a library lists.
struct NotebookItem: Identifiable, Hashable {
    let id: String
    let title: String
    let kind: String
    let modified: Date
}

enum Units {
    /// Points per millimetre (1 pt = 1/72 inch).
    static let pointsPerMM = 72.0 / 25.4

    static func mm(_ value: Double) -> Double { value * pointsPerMM }
    static func toMM(_ points: Double) -> Double { points / pointsPerMM }

    /// A4 portrait in points, the default page size.
    static let a4 = CGSize(width: 595.28, height: 841.89)
}

// MARK: - Backends

/// The library the app works in. Implemented by the core adapter and by the stub.
/// The folder, Markdown and search part is in LibraryTypes.swift, sync in
/// SyncTypes.swift, the other ways to sync in SyncTransports.swift, backups in
/// BackupTypes.swift, encryption in EncryptionTypes.swift, folder looks and
/// pins in LooksTypes.swift.
protocol LibraryBackend: FolderBackend, SyncBackend, SyncTransportBackend, BackupBackend, EncryptionBackend, LockedNotebookBackend, CollabBackend, WorkspaceBackend, LooksBackend {
    var isStub: Bool { get }
    func listNotebooks() throws -> [NotebookItem]
    func createNotebook(title: String) throws -> NotebookItem
    func openNotebook(id: String) throws -> NotebookBackend
    func movePages(from: String, pageIDs: [String], to: String) throws -> [String]
    func undoMovePages(from: String, pageIDs: [String], to: String, copies: [String]) throws
    func penPresets() throws -> [InkPreset]
    func setPenPresets(_ presets: [InkPreset]) throws
    /// The outline polygon for a stroke in progress.
    func strokeOutline(style: InkStyle, points: [InkSample]) -> [Float]
    /// The stroke the pen is drawing, as wet ink (#190).
    func wetStroke(style: InkStyle) -> WetInkStroke
    func builtinTemplates() -> [String]
}

extension LibraryBackend {
    /// Moves pages to the end of another notebook (PAG-08, Move to); returns the copies' ids. The
    /// pages wait in this notebook's Deleted pages, so Undo can put them back.
    func movePages(from: String, pageIDs: [String], to: String) throws -> [String] {
        throw CocoaError(.featureUnsupported)
    }

    func undoMovePages(from: String, pageIDs: [String], to: String, copies: [String]) throws {
        throw CocoaError(.featureUnsupported)
    }

    func wetStroke(style: InkStyle) -> WetInkStroke {
        WholeOutlineWetStroke(style: style) { [weak self] style, points in
            self?.strokeOutline(style: style, points: points) ?? []
        }
    }
}

/// What changed in the wet ink since the last touch event (#190). Polygons
/// as from `strokeOutline`, filled with the nonzero rule.
struct WetInkUpdate: Equatable {
    /// Drop the pieces received so far. Rare.
    var restart = false
    /// A new piece that no longer changes, or empty: keep it until the pen lifts.
    var piece: [Float] = []
    /// The rest of the stroke, replacing the previous live polygon.
    var live: [Float] = []
}

/// The stroke the pen is drawing (#190). Each event costs the same however
/// long the stroke is: finished pieces come once, then only the tail
/// changes. The pieces and the live polygon overlap a little, so they are
/// filled in one opaque color with the stroke's opacity on the group.
protocol WetInkStroke: AnyObject {
    /// Adds the samples since the last call; `predicted` ones are drawn this once.
    func add(_ samples: [InkSample], predicted: [InkSample]) -> WetInkUpdate
}

/// Wet ink from the whole outline on every event: for a backend without
/// the core's incremental outline (the stub).
final class WholeOutlineWetStroke: WetInkStroke {
    private let style: InkStyle
    private let outline: (InkStyle, [InkSample]) -> [Float]
    private var samples: [InkSample] = []

    init(style: InkStyle, outline: @escaping (InkStyle, [InkSample]) -> [Float]) {
        self.style = style
        self.outline = outline
    }

    func add(_ samples: [InkSample], predicted: [InkSample]) -> WetInkUpdate {
        self.samples += samples
        return WetInkUpdate(live: outline(style, self.samples + predicted))
    }
}

protocol NotebookBackend: AnyObject {
    var id: String { get }
    var title: String { get }
    func pages() throws -> [InkPageInfo]
    func addPage(at index: Int, template: String) throws -> InkPageInfo
    func movePage(from: Int, to: Int) throws
    func duplicatePage(id: String) throws -> InkPageInfo
    func deletePage(id: String) throws
    /// The pages in Deleted pages, the most recently deleted first.
    func deletedPages() -> [InkDeletedPage]
    /// Puts a deleted page back in its old place (PAG-08).
    func restorePage(id: String) throws -> InkPageInfo
    func setTemplate(pageID: String, template: String) throws
    func setBookmark(pageID: String, bookmarked: Bool) throws
    /// Turns pages `quarters` quarter turns, clockwise when positive (PAG-28); returns them.
    /// Turning back the other way undoes it. Whiteboards don't turn.
    func rotatePages(ids: [String], quarters: Int) throws -> [InkPageInfo]
    func openPage(id: String) throws -> PageBackend
    /// The saved SVG preview of a page.
    func pageSVG(pageID: String) throws -> String
    /// Pages whose recognized handwriting is missing or out of date, for
    /// search (flow 5, Find in notebook).
    func pagesToRecognize() -> [String]
}

extension NotebookBackend {
    func pagesToRecognize() -> [String] { [] }
    func deletedPages() -> [InkDeletedPage] { [] }
    func restorePage(id: String) throws -> InkPageInfo { throw CocoaError(.featureUnsupported) }
}

protocol PageBackend: AnyObject {
    func recognizedText() -> String?
    /// Recognizes the whole page and stores the result next to it, as the
    /// background recognition for search does. Slow: call off the main thread.
    func recognizePage() throws -> String?
    func summary() throws -> InkPageInfo
    func strokes() throws -> [InkStroke]
    func addStroke(style: InkStyle, points: [InkSample]) throws -> InkStroke
    func eraseStrokes(along path: [InkSample], radius: Float) throws -> InkPageChange
    func erasePartial(along path: [InkSample], radius: Float) throws -> InkPageChange
    func selectLasso(polygon: [Float]) throws -> [String]
    func transform(ids: [String], by transform: CGAffineTransform) throws -> InkPageChange
    func delete(ids: [String]) throws -> InkPageChange
    func undo() throws -> InkPageChange
    func redo() throws -> InkPageChange
    func canUndo() -> Bool
    func canRedo() -> Bool
    func save() throws
    /// Strokes other devices added or removed since the last call (M2b).
    func takeRemoteChange() -> InkPageChange
}

/// A word the core recognized on a page, with the strokes it was written
/// with (AUD-12).
struct RecognizedWordInfo: Hashable {
    var text: String
    /// Page points.
    var rect: CGRect
    var line: Int
    var strokes: [String]
}

/// The recognized words of a page and "Correct" under "Read as" (flow 9):
/// a correction is kept by the word's strokes, so a new recognition of the
/// page keeps it while that ink is unchanged.
protocol RecognizedWordsBackend: AnyObject {
    /// The words of the page's last recognition; empty when it was never read.
    func recognizedWords() -> [RecognizedWordInfo]
    /// Stores `text` for the word written with `strokes`; an empty `text`
    /// takes the correction off. False when no word has those strokes.
    @discardableResult func correctRecognizedWord(strokes: [String], text: String) throws -> Bool
    /// Reads the strokes `ids` on their own; nothing is stored. Slow: call
    /// off the main thread.
    func readStrokes(_ ids: [String]) throws -> String
}

extension PageBackend {
    /// The handwriting the core recognized on this page (AUD-12), when it
    /// is still current; nil when nothing was recognized.
    func recognizedText() -> String? { nil }
    func recognizePage() throws -> String? { nil }
}
