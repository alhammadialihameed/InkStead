// SPDX-License-Identifier: GPL-3.0-or-later

#if canImport(InksteadCore)
import CoreGraphics
import Foundation
import InksteadCore

// Paper options, notebook settings and handwriting headings through the core.

extension PagePaperInfo {
    init(_ p: PagePaper) {
        self.init(template: p.template, size: p.size, orientation: p.orientation, color: p.color)
    }

    var core: PagePaper {
        PagePaper(template: template, size: size, orientation: orientation, color: color)
    }
}

extension CoreNotebookBackend: NotebookPaperBackend {
    func pagePapers() -> [String: PagePaperInfo] {
        Dictionary(notebook.pagePapers().map { ($0.pageId, PagePaperInfo($0.paper)) }, uniquingKeysWith: { a, _ in a })
    }

    func pageDefaults() -> PagePaperInfo? {
        notebook.pageDefaults().map(PagePaperInfo.init)
    }

    func setPageDefaults(_ paper: PagePaperInfo?) throws {
        try notebook.setPageDefaults(paper: paper?.core)
    }

    func newPagePaper(at index: Int) -> PagePaperInfo {
        PagePaperInfo(notebook.newPagePaper(at: UInt32(max(0, index))))
    }

    func addPage(at index: Int, paper: PagePaperInfo) throws -> InkPageInfo {
        try InkPageInfo(notebook.addPageWith(at: UInt32(max(0, index)), paper: paper.core))
    }

    func setPagePaper(pageID: String, template: String, color: String) throws {
        try notebook.setPagePaper(pageId: pageID, template: template, color: color)
    }

    var direction: String { notebook.direction() }

    func setDirection(_ direction: String) throws {
        try notebook.setDirection(direction: direction)
    }

    func fitEndlessPage(id: String, trim: Bool) throws -> InkPageInfo? {
        try notebook.fitEndlessPage(pageId: id, trim: trim).map(InkPageInfo.init)
    }

    func handwritingHeadings() -> [HandwritingHeadingInfo] {
        notebook.handwritingHeadings().map {
            HandwritingHeadingInfo(pageID: $0.pageId, pageIndex: Int($0.pageIndex), y: CGFloat($0.y), title: $0.title, level: Int($0.level))
        }
    }
}
#endif
