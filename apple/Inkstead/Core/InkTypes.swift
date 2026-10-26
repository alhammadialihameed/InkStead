// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// App-side value types for the ink API of the core. They mirror the UniFFI
// records (InkPoint, StrokeStyle, StrokeView, PageSummary, PenPreset,
// PageChange, Affine) under their own names, so the app builds the same way
// with the real core and with the in-memory stub. Only CoreAdapter.swift
// converts between the two.

/// The four pens of PEN-07.
enum InkTool: String, CaseIterable, Identifiable, Hashable, Codable {
    case ballpoint, fountain, pencil, highlighter

    var id: String { rawValue }

    var name: String {
        switch self {
        case .ballpoint: L10n.tr("Ballpoint")
        case .fountain: L10n.tr("Fountain pen")
        case .pencil: L10n.tr("Pencil")
        case .highlighter: L10n.tr("Highlighter")
        }
    }

    /// Width range in points (PEN-08: 0.1 to 20 mm for pens, 1 to 30 mm for the highlighter).
    var widthRange: ClosedRange<Double> {
        self == .highlighter ? Units.mm(1)...Units.mm(30) : Units.mm(0.1)...Units.mm(20)
    }

    /// The width quick buttons, in millimetres.
    var quickWidthsMM: [Double] {
        switch self {
        case .ballpoint: [0.3, 0.5, 0.8, 1.2, 2]
        case .fountain: [0.5, 0.7, 1, 1.5, 2.5]
        case .pencil: [0.4, 0.6, 1, 1.5, 3]
        case .highlighter: [3, 5, 8, 12, 20]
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
}

struct InkPageInfo: Identifiable, Equatable, Hashable {
    let id: String
    var index: Int
    var template: String
    var width: CGFloat
    var height: CGFloat
    var bookmarked: Bool
    var modifiedMs: Int64

    var size: CGSize { CGSize(width: width, height: height) }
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

    var isEmpty: Bool { added.isEmpty && removed.isEmpty }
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
/// SyncTypes.swift, the other ways to sync in SyncTransports.swift.
protocol LibraryBackend: FolderBackend, SyncBackend, SyncTransportBackend {
    var isStub: Bool { get }
    func listNotebooks() throws -> [NotebookItem]
    func createNotebook(title: String) throws -> NotebookItem
    func openNotebook(id: String) throws -> NotebookBackend
    func penPresets() throws -> [InkPreset]
    func setPenPresets(_ presets: [InkPreset]) throws
    /// The outline polygon for a stroke in progress.
    func strokeOutline(style: InkStyle, points: [InkSample]) -> [Float]
    func builtinTemplates() -> [String]
}

protocol NotebookBackend: AnyObject {
    var id: String { get }
    var title: String { get }
    func pages() throws -> [InkPageInfo]
    func addPage(at index: Int, template: String) throws -> InkPageInfo
    func movePage(from: Int, to: Int) throws
    func duplicatePage(id: String) throws -> InkPageInfo
    func deletePage(id: String) throws
    func setTemplate(pageID: String, template: String) throws
    func setBookmark(pageID: String, bookmarked: Bool) throws
    func openPage(id: String) throws -> PageBackend
    /// The saved SVG preview of a page.
    func pageSVG(pageID: String) throws -> String
}

protocol PageBackend: AnyObject {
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
