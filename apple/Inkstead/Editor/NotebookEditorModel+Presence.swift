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
