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
        var boxes: [CGRect] = []
        if let request = searchBoxes, request.pageID == currentPage?.id {
            boxes = request.boxes
        }
        canvas?.pageView.setSearchBoxes(boxes)
    }
}
