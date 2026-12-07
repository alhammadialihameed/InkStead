// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// The local graph without the core: the same walk over links both ways,
// with the nodes on rings by depth instead of the core's force layout.

extension StubLibraryBackend: LinkGraphBackend {
    func localGraph(_ path: String, options: NoteGraphOptions) throws -> NoteGraph {
        let center = try item(path)
        var tagsOf: [String: [String]] = [:]
        for tag in try tags() {
            for entry in try items(withTag: tag.tag) {
                tagsOf[entry.path, default: []].append(tag.tag)
            }
        }
        let wantTags = options.tags.map { $0.lowercased() }
        func isDailyNote(_ entry: LibraryEntry) -> Bool {
            guard entry.kind == .note else { return false }
            let stem = entry.name
            guard stem.count == 10 else { return false }
            let chars = Array(stem)
            guard chars[4] == "-", chars[7] == "-" else { return false }
            let digits = [0, 1, 2, 3, 5, 6, 8, 9]
            return digits.allSatisfy { chars[$0].isASCII && chars[$0].isNumber }
        }
        func kept(_ entry: LibraryEntry) -> Bool {
            if isDailyNote(entry), !options.showDailyNotes { return false }
            if entry.kind == .notebook, !options.showHandwritingPages { return false }
            if entry.kind == .file, !options.showPDFsAndFiles { return false }
            let tagOK = wantTags.isEmpty || (tagsOf[entry.path] ?? []).contains { tag in
                wantTags.contains { tag.lowercased() == $0 || tag.lowercased().hasPrefix($0 + "/") }
            }
            let folderOK = options.folders.isEmpty || options.folders.contains { LibraryPath.isInside(entry.path, folder: $0) }
            return tagOK && folderOK
        }

        var nodes: [NoteGraphNode] = []
        var index: [String: Int] = [:]
        var edges: Set<[Int]> = []
        var allTags: Set<String> = []
        var allFolders: Set<String> = []
        func add(_ entry: LibraryEntry, depth: Int) -> Int {
            if let i = index[entry.path] { return i }
            let kind: NoteGraphNodeKind = switch entry.kind {
            case .note: .note
            case .notebook: .notebook
            default: .file
            }
            nodes.append(NoteGraphNode(
                path: entry.path, title: entry.name, kind: kind, depth: depth, encrypted: entry.encrypted,
                locked: false, links: 0, position: .zero
            ))
            index[entry.path] = nodes.count - 1
            return nodes.count - 1
        }
        _ = add(center, depth: 0)
        var frontier = [0]
        let depth = min(max(options.depth, 1), 3)
        for level in 0..<depth {
            var next: [Int] = []
            for i in frontier where nodes[i].kind != .missing {
                let from = nodes[i].path
                var linked: [(Int, Bool)] = []
                if nodes[i].kind == .note, let text = try? openNote(from).text() {
                    for (link, _) in StubMarkdown.links(text) where !link.target.isEmpty {
                        if let target = try resolveLink(link.target, from: from) {
                            if target == from { continue }
                            let entry = try item(target)
                            if link.isEmbed && entry.kind == .file { continue }
                            allTags.formUnion(tagsOf[entry.path] ?? [])
                            allFolders.insert(entry.parent)
                            guard kept(entry) else { continue }
                            linked.append((add(entry, depth: level + 1), true))
                        } else if options.showMissing {
                            let key = "?" + link.target.lowercased()
                            if index[key] == nil {
                                nodes.append(NoteGraphNode(
                                    path: link.target, title: LibraryPath.lastComponent(link.target), kind: .missing,
                                    depth: level + 1, encrypted: false, locked: false, links: 0, position: .zero
                                ))
                                index[key] = nodes.count - 1
                            }
                            linked.append((index[key]!, true))
                        }
                    }
                }
                for mention in try backlinks(from) {
                    let entry = try item(mention.sourcePath)
                    allTags.formUnion(tagsOf[entry.path] ?? [])
                    allFolders.insert(entry.parent)
                    guard kept(entry) else { continue }
                    linked.append((add(entry, depth: level + 1), false))
                }
                for (j, outgoing) in linked where j != i {
                    edges.insert(outgoing ? [i, j] : [j, i])
                    if nodes[j].depth == level + 1, !next.contains(j), !frontier.contains(j) { next.append(j) }
                }
            }
            frontier = next
        }

        var merged: [NoteGraphEdge] = []
        for pair in edges.sorted(by: { ($0[0], $0[1]) < ($1[0], $1[1]) }) {
            if let k = merged.firstIndex(where: { $0.from == pair[1] && $0.to == pair[0] }) {
                merged[k].both = true
            } else {
                merged.append(NoteGraphEdge(from: pair[0], to: pair[1], both: false))
            }
        }
        for edge in merged {
            nodes[edge.from].links += 1
            nodes[edge.to].links += 1
        }
        // Rings by depth.
        for d in 1...depth {
            let ring = nodes.indices.filter { nodes[$0].depth == d }
            for (k, i) in ring.enumerated() {
                let angle = 2 * Double.pi * Double(k) / Double(max(ring.count, 1)) + Double(d) * 0.4
                nodes[i].position = CGPoint(x: cos(angle) * 90 * Double(d), y: sin(angle) * 90 * Double(d))
            }
        }
        return NoteGraph(
            nodes: nodes, edges: merged, tags: allTags.sorted(), folders: allFolders.sorted(),
            truncated: false, hidden: 0
        )
    }
}
