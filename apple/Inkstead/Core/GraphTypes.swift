// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// The local graph of a note (MD-22, M9): the note, what it links to and
// what links to it. The core lays it out; the app only draws it.

enum NoteGraphNodeKind: Hashable {
    case note, notebook, file
    /// A link to a note that doesn't exist yet.
    case missing
}

struct NoteGraphNode: Hashable, Identifiable {
    /// Item path; for a missing note the link target.
    var path: String
    var title: String
    var kind: NoteGraphNodeKind
    /// 0 for the note itself.
    var depth: Int
    var encrypted: Bool
    /// Encrypted and locked: its links are not shown.
    var locked: Bool
    /// Edges at this node.
    var links: Int
    /// The note is at (0, 0); about one point per unit.
    var position: CGPoint
    /// A locked notebook whose title is hidden: show `shownTitle`.
    var titleHidden = false

    var shownTitle: String { titleHidden ? EL.tr("Locked notebook") : title }

    var id: String { path }
}

struct NoteGraphEdge: Hashable {
    /// Indexes into `NoteGraph.nodes`.
    var from: Int
    var to: Int
    /// The two link to each other.
    var both: Bool
}

struct NoteGraph: Equatable {
    /// The note first.
    var nodes: [NoteGraphNode] = []
    var edges: [NoteGraphEdge] = []
    /// What the filter menu offers, before filtering.
    var tags: [String] = []
    /// What the filter menu offers, before filtering; "" is the root.
    var folders: [String] = []
    var truncated = false
    /// Nodes left out by the node limit.
    var hidden = 0
}

struct NoteGraphOptions: Equatable, Codable {
    /// Links away from the note, 1 to 3.
    var depth = 1
    var showMissing = true
    /// Show daily notes.
    var showDailyNotes = true
    /// Show notebooks and handwriting pages.
    var showHandwritingPages = true
    /// Show PDFs, EPUBs and other files.
    var showPDFsAndFiles = true
    /// Only items with one of these tags (or below); empty for all.
    var tags: [String] = []
    /// Only items in one of these folders (or below); empty for all.
    var folders: [String] = []

    /// The synced setting (SYN-10) that keeps depth, dead links and type
    /// filters; the tag and folder filters stay with the panel.
    static let settingKey = "graph.local"

    private struct Stored: Codable {
        var depth: Int
        var showMissing: Bool
        var showDailyNotes: Bool?
        var showHandwritingPages: Bool?
        var showPDFsAndFiles: Bool?
    }

    static func load(from backend: SyncBackend) -> NoteGraphOptions {
        var options = NoteGraphOptions()
        if let json = backend.setting(settingKey), let data = json.data(using: .utf8),
           let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            options.depth = min(max(stored.depth, 1), 3)
            options.showMissing = stored.showMissing
            options.showDailyNotes = stored.showDailyNotes ?? true
            options.showHandwritingPages = stored.showHandwritingPages ?? true
            options.showPDFsAndFiles = stored.showPDFsAndFiles ?? true
        }
        return options
    }

    func save(to backend: SyncBackend) {
        let stored = Stored(
            depth: depth,
            showMissing: showMissing,
            showDailyNotes: showDailyNotes,
            showHandwritingPages: showHandwritingPages,
            showPDFsAndFiles: showPDFsAndFiles
        )
        guard let data = try? JSONEncoder().encode(stored), let json = String(data: data, encoding: .utf8) else { return }
        try? backend.setSetting(Self.settingKey, value: json)
    }
}

/// The local graph. Implemented by the core adapter and by the stub; reach
/// it through `LibraryBackend.graph`. May be called from a background thread.
protocol LinkGraphBackend: AnyObject {
    func localGraph(_ path: String, options: NoteGraphOptions) throws -> NoteGraph
}

extension LibraryBackend {
    var graph: LinkGraphBackend? { self as? LinkGraphBackend }
}

/// Fits the graph into a view and maps between graph and view points, with
/// the person's zoom and pan on top.
struct GraphViewport: Equatable {
    var size: CGSize
    /// Bounds of the node positions.
    var bounds: CGRect
    var zoom: CGFloat = 1
    var pan: CGSize = .zero

    static let margin: CGFloat = 48
    static let zoomRange: ClosedRange<CGFloat> = 0.3...6

    init(size: CGSize, nodes: [NoteGraphNode], zoom: CGFloat = 1, pan: CGSize = .zero) {
        self.size = size
        var rect = CGRect.null
        for node in nodes {
            rect = rect.union(CGRect(origin: node.position, size: .zero))
        }
        bounds = rect.isNull ? .zero : rect
        self.zoom = zoom
        self.pan = pan
    }

    /// Graph units to points before zooming: the whole graph fits, never
    /// larger than 1.6.
    var fitScale: CGFloat {
        let w = max(bounds.width, 1), h = max(bounds.height, 1)
        let sx = (size.width - 2 * Self.margin) / w
        let sy = (size.height - 2 * Self.margin) / h
        return max(0.05, min(sx, sy, 1.6))
    }

    var scale: CGFloat { fitScale * zoom }

    func point(_ p: CGPoint) -> CGPoint {
        CGPoint(
            x: size.width / 2 + (p.x - bounds.midX) * scale + pan.width,
            y: size.height / 2 + (p.y - bounds.midY) * scale + pan.height
        )
    }

    /// Zooms by `factor` keeping `anchor` (a view point) in place.
    func zoomed(by factor: CGFloat, at anchor: CGPoint) -> GraphViewport {
        var next = self
        let newZoom = min(max(zoom * factor, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        let applied = newZoom / zoom
        let cx = size.width / 2 + pan.width, cy = size.height / 2 + pan.height
        next.pan = CGSize(
            width: pan.width + (anchor.x - cx) * (1 - applied),
            height: pan.height + (anchor.y - cy) * (1 - applied)
        )
        next.zoom = newZoom
        return next
    }
}
