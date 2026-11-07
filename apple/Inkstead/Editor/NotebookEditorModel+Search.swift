// SPDX-License-Identifier: GPL-3.0-or-later

import CoreGraphics

// M5 search (AUD-14): a handwriting hit opens its page with the matched
// words boxed, until another page is shown.

extension NotebookEditorModel {
    /// Boxes `boxes` (page points) while the page `pageID` is open.
    func showSearchBoxes(pageID: String, boxes: [CGRect]) {
        searchBoxes = (pageID: pageID, boxes: boxes)
        refreshSearchBoxes()
    }

    func clearSearchBoxes() {
        searchBoxes = nil
        refreshSearchBoxes()
    }

    func refreshSearchBoxes() {
        // Find in notebook (flow 5): every handwriting match on this page,
        // the one that is on ringed.
        if find.isOpen {
            let here = findInkHits.filter { hit in
                (hit.source == .handwriting || hit.source == .scan)
                    && NotebookFind.pageIndex(hit, pageIDs: findPageIDs).map { pages[$0].id } == currentPage?.id
            }
            let current = findCurrent.map { hit in here.contains(hit) ? hit.boxes.map(\.rect) : [] } ?? []
            canvas?.pageView.setSearchBoxes(here.flatMap { $0.boxes.map(\.rect) }, current: current)
            return
        }
        var boxes: [CGRect] = []
        if let request = searchBoxes, request.pageID == currentPage?.id {
            boxes = request.boxes
        }
        canvas?.pageView.setSearchBoxes(boxes)
    }
}
