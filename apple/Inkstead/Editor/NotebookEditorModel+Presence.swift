// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

// Presence in a notebook (M8, SYN-26): this device reports the page and its
// pen, and the page shows where other people's pens are and the strokes
// they are drawing.

extension NotebookEditorModel {
    /// Tells others which page is open.
    func reportPresence() {
        guard !notebookPath.isEmpty else { return }
        library.presenceView(item: notebookPath, page: currentPage?.id)
        canvas?.pageView.presence = library
    }

    /// Tells others which part of the page is on screen, so people who
    /// follow see the same part.
    func reportViewport(_ rect: CGRect) {
        library.presenceViewport(rect)
    }

    /// While following: the page the other person has open, then the part
    /// of it they see.
    func follow(_ target: CollabFollowTarget) {
        guard target.item == notebookPath else { return }
        if let page = target.page, page != currentPage?.id, pages.contains(where: { $0.id == page }) {
            go(toPage: page)
        }
        if let rect = target.viewport, target.page == nil || target.page == currentPage?.id {
            canvas?.show(pageRect: rect)
        }
    }

    /// "Show authors": strokes in each person's color, or as drawn.
    func showAuthors(_ show: Bool) {
        guard let canvas else { return }
        guard show, let page = currentPage?.id else {
            canvas.pageView.authorColors = [:]
            return
        }
        canvas.pageView.authorColors = library.strokeAuthorColors(pageID: page)
    }

    /// Draws the pens of the people on this page.
    func showPeers(_ peers: [CollabPeer]) {
        let page = currentPage?.id
        let here = peers.filter { $0.item == notebookPath && $0.page == page && page != nil }
        canvas?.pageView.showPeers(here)
    }
}

extension InkStyle {
    /// The color as ARGB, from `#RRGGBBAA`.
    var argb: UInt32 {
        let hex = color.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard hex.count >= 6, let value = UInt32(hex.prefix(8), radix: 16) else { return 0xff1a_1a1a }
        if hex.count >= 8 {
            let rgb = value >> 8
            let alpha = value & 0xff
            return (alpha << 24) | rgb
        }
        return 0xff00_0000 | value
    }
}
