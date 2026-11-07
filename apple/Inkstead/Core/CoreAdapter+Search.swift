// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M5 search API of the UniFFI module `InksteadCore` to
// SourceSearchBackend in SearchTypes.swift. Compiled only when the core is
// linked.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

extension InkHitSource {
    init(_ source: HitSource) {
        switch source {
        case .title: self = .title
        case .text: self = .text
        case .handwriting: self = .handwriting
        case .scan: self = .scan
        case .pdf: self = .pdf
        case .transcript: self = .transcript
        }
    }
}

extension InkSearchResults {
    init(_ results: SearchResults) {
        self.init(
            hits: results.hits.map { hit in
                InkSourceHit(
                    path: hit.path, title: hit.title, kind: EntryKind(hit.kind), source: InkHitSource(hit.source),
                    snippet: hit.snippet, line: Int(hit.line), page: hit.page.map { Int($0) }, pageID: hit.pageId,
                    target: hit.target, atMs: hit.atMs, endMs: hit.endMs, speaker: hit.speaker,
                    boxes: hit.boxes.map {
                        InkBox(x: Double($0.x), y: Double($0.y), width: Double($0.width), height: Double($0.height))
                    },
                    likely: hit.likely
                )
            },
            pendingPages: Int(results.pendingPages)
        )
    }
}

extension CoreLibraryBackend: SourceSearchBackend {
    func searchAll(_ query: String, limit: Int) throws -> InkSearchResults {
        try InkSearchResults(library.searchAll(query: query, limit: UInt32(clamping: max(0, limit))))
    }

    func searchIn(_ path: String, query: String, limit: Int) throws -> InkSearchResults {
        try InkSearchResults(library.searchIn(path: path, query: query, limit: UInt32(clamping: max(0, limit))))
    }

    func refreshSearchSources(_ path: String) {
        library.refreshSearchSources(path: path)
    }

    func pendingPages() -> Int {
        Int(library.searchPendingPages())
    }
}
#endif
