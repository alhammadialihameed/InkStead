// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// The stub core recognizes nothing and has no transcripts, so "search
// everything" is its name and text search.

extension StubLibraryBackend: SourceSearchBackend {
    func searchAll(_ query: String, limit: Int) throws -> InkSearchResults {
        try InkSearchResults(textHits: search(query, limit: limit))
    }

    func searchIn(_ path: String, query: String, limit: Int) throws -> InkSearchResults {
        try InkSearchResults(textHits: search(query, limit: limit).filter { $0.path == path })
    }

    func refreshSearchSources(_ path: String) {}
}
