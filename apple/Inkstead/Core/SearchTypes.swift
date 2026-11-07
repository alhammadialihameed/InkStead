// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for search in handwriting, scans, PDF text and transcripts
// (AUD-14, ORG-09 in M5). CoreLibraryBackend and StubLibraryBackend conform
// to SourceSearchBackend.

/// Where a hit was found.
enum InkHitSource: String, CaseIterable, Hashable {
    /// An item's name.
    case title
    /// Typed text in a note.
    case text
    case handwriting
    /// Recognized text of a scan, a photo or a scanned PDF page.
    case scan
    /// A PDF's own text.
    case pdf
    /// Spoken words in a transcript.
    case transcript
}

/// A matched word on the page: pt for a page, px for an image.
struct InkBox: Hashable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    var rect: CGRect { CGRect(x: x, y: y, width: width, height: height) }
}

/// One hit, with the place to open.
struct InkSourceHit: Hashable, Identifiable {
    var path: String
    var title: String
    var kind: EntryKind
    var source: InkHitSource
    /// The matched words sit between U+0002 and U+0003.
    var snippet: String
    /// Typed text: the line in the note, from 0.
    var line: Int
    /// From 0: the notebook page in order, or the PDF page.
    var page: Int?
    /// The notebook page to open.
    var pageID: String?
    /// The recording id of a transcript in a notebook, or a notebook image.
    var target: String?
    /// When the first matched word was said, in ms.
    var atMs: Int64?
    var endMs: Int64?
    var speaker: String?
    var boxes: [InkBox]
    /// Found through another reading of a word, or inside a longer word.
    var likely: Bool

    var id: String { "\(path)#\(source.rawValue)#\(page ?? -1)#\(atMs ?? -1)#\(line)#\(snippet.hashValue)" }
}

struct InkSearchResults {
    var hits: [InkSourceHit]
    /// Notebook pages with ink that are not recognized yet.
    var pendingPages: Int

    static let empty = InkSearchResults(hits: [], pendingPages: 0)
}

/// The M5 search calls on a library.
protocol SourceSearchBackend: AnyObject {
    /// Names, typed text, handwriting, scans, PDF text and transcripts,
    /// best first; `in:handwriting` and the like pick one source.
    func searchAll(_ query: String, limit: Int) throws -> InkSearchResults
    /// "Search this book": the hits in one item, in page order.
    func searchIn(_ path: String, query: String, limit: Int) throws -> InkSearchResults
    /// Call after writing a `.text.json`, `.ocr.json` or `.vtt`.
    func refreshSearchSources(_ path: String)
    /// Notebook pages with handwriting still waiting for recognition.
    func pendingPages() -> Int
}

extension SourceSearchBackend {
    func pendingPages() -> Int { 0 }
}

extension InkSearchResults {
    /// Hits from the name and text search of M2, for backends without the
    /// M5 sources.
    init(textHits: [SearchResult]) {
        self.init(
            hits: textHits.map { hit in
                InkSourceHit(
                    path: hit.path, title: hit.title, kind: hit.kind, source: hit.kind == .note ? .text : .title,
                    snippet: hit.snippet, line: hit.line, page: nil, pageID: nil, target: nil, atMs: nil,
                    endMs: nil, speaker: nil, boxes: [], likely: false
                )
            },
            pendingPages: 0
        )
    }
}
