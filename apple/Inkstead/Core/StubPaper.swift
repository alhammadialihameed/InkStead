// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics
import Foundation

// Paper options, notebook settings and handwriting headings without the
// core, following the core's rules (`paper.rs`).

/// What the stub keeps per notebook for the paper options.
final class StubNotebookPaper {
    var defaults: PagePaperInfo?
    var direction = "ltr"
    /// Headings the tests and the demo give a notebook.
    var headings: [HandwritingHeadingInfo] = []
}

extension StubNotebookBackend: NotebookPaperBackend {
    static let endlessRoom: CGFloat = 841.89 / 2

    private static func paper(of store: StubPageStore) -> PagePaperInfo {
        PagePaperInfo(template: store.template, size: store.sizeName, orientation: store.orientation, color: store.paperColor)
    }

    func pagePapers() -> [String: PagePaperInfo] {
        locked { Dictionary(uniqueKeysWithValues: order.map { ($0.id, Self.paper(of: $0)) }) }
    }

    func pageDefaults() -> PagePaperInfo? {
        locked { paperState.defaults }
    }

    func setPageDefaults(_ paper: PagePaperInfo?) throws {
        locked {
            paperState.defaults = paper.map {
                var p = $0
                p.color = PaperColors.normalized(p.color)
                if p.isEndless { p.orientation = "portrait" }
                return p
            }
        }
    }

    func newPagePaper(at index: Int) -> PagePaperInfo {
        locked {
            if let defaults = paperState.defaults { return defaults }
            let at = min(max(0, index), order.count)
            let neighbor = at > 0 ? order[at - 1] : order.first
            return neighbor.map(Self.paper(of:)) ?? PagePaperInfo()
        }
    }

    func addPage(at index: Int, paper: PagePaperInfo) throws -> InkPageInfo {
        guard PagePaperInfo.sizes.contains(paper.size) else { throw StubError.invalid("unknown paper size \(paper.size)") }
        return locked {
            let at = min(max(0, index), order.count)
            let store = StubPageStore(template: paper.template)
            store.sizeName = paper.size
            store.orientation = paper.isEndless ? "portrait" : paper.orientation
            store.paperColor = PaperColors.normalized(paper.color)
            store.size = paper.pointSize
            order.insert(store, at: at)
            return store.info(index: at)
        }
    }

    func setPagePaper(pageID: String, template: String, color: String) throws {
        try locked {
            let page = try store(pageID)
            page.template = template
            page.paperColor = PaperColors.normalized(color)
            page.touch()
        }
    }

    var direction: String { locked { paperState.direction } }

    func setDirection(_ direction: String) throws {
        guard direction == "ltr" || direction == "rtl" else { throw StubError.invalid("unknown direction \(direction)") }
        locked { paperState.direction = direction }
    }

    func fitEndlessPage(id: String, trim: Bool) throws -> InkPageInfo? {
        try locked {
            let page = try store(id)
            guard page.sizeName == PagePaperInfo.endless else { return nil }
            let bottom = page.strokes.map { $0.view.bbox.maxY }.max() ?? 0
            let want = max(Units.a4.height, bottom + Self.endlessRoom)
            let height = page.size.height
            if want > height + 0.5 {
                let steps = max(1, ((want - height) / Self.endlessRoom).rounded(.up))
                page.size.height = height + steps * Self.endlessRoom
            } else if trim, want < height - 0.5 {
                page.size.height = want
            } else {
                return nil
            }
            return page.info(index: index(of: page))
        }
    }

    func handwritingHeadings() -> [HandwritingHeadingInfo] {
        locked {
            paperState.headings.compactMap { heading in
                guard let at = order.firstIndex(where: { $0.id == heading.pageID }) else { return nil }
                var h = heading
                h.pageIndex = at
                return h
            }
        }
    }
}
