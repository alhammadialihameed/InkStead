// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the local graph API of the UniFFI module `InksteadCore` to
// GraphTypes.swift (MD-22). Compiled only when the core is linked.

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

extension NoteGraph {
    init(_ g: LocalGraph) {
        self.init(
            nodes: g.nodes.map { n in
                let kind: NoteGraphNodeKind = switch n.kind {
                case .note: .note
                case .notebook: .notebook
                case .file: .file
                case .missing: .missing
                }
                return NoteGraphNode(
                    path: n.path, title: n.title, kind: kind, depth: Int(n.depth), encrypted: n.encrypted,
                    locked: n.locked, links: Int(n.links), position: CGPoint(x: CGFloat(n.x), y: CGFloat(n.y)),
                    titleHidden: n.titleHidden
                )
            },
            edges: g.edges.map { NoteGraphEdge(from: Int($0.from), to: Int($0.to), both: $0.both) },
            tags: g.tags, folders: g.folders, truncated: g.truncated, hidden: Int(g.hidden)
        )
    }
}

extension CoreLibraryBackend: LinkGraphBackend {
    func localGraph(_ path: String, options: NoteGraphOptions) throws -> NoteGraph {
        let core = GraphOptions(
            depth: UInt32(options.depth),
            showMissing: options.showMissing,
            tags: options.tags,
            folders: options.folders,
            maxNodes: 0,
            showDailyNotes: options.showDailyNotes,
            showHandwritingPages: options.showHandwritingPages,
            showPdfsAndFiles: options.showPDFsAndFiles
        )
        return NoteGraph(try library.localGraph(path: path, options: core))
    }
}
#endif
