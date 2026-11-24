// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit

#if DEBUG
extension DemoContent {
    /// For LiveMathUITests (`-demo.liveMath`): a notebook whose first page has
    /// live math on, a value, a formula that uses it and one that uses a name
    /// that isn't on the page. The page is read once here.
    static func seedLiveMath(_ backend: LibraryBackend) {
        guard (try? backend.item("Live math.ink")) == nil,
              let entry = try? backend.createNotebook(in: "", title: "Live math"),
              let id = entry.notebookID,
              let notebook = try? backend.openNotebook(id: id),
              let info = try? notebook.pages().first,
              let page = try? notebook.openPage(id: info.id) else { return }
        try? (notebook as? InkToolsNotebookBackend)?.setLiveMathMode(pageID: info.id, mode: .page)
        let style = InkStyle(tool: .ballpoint, color: "#1A1A1AFF", width: 2.2)
        for (text, y) in Self.liveMathLines {
            for row in inkRows(text, at: CGPoint(x: 72, y: y), size: 48) {
                _ = try? page.addStroke(style: style, points: row)
            }
        }
        try? page.save()
        _ = try? page.recognizePage()
    }

    /// The lines of the live math page, in page points from the top.
    /// The lines are set in a bold system font, and the page is read by the system's text reader, so the
    /// letters are ones it can't take for a digit: a "q" read as "9+1=" gave 10 instead of "?" on an iPad.
    static let liveMathLines: [(String, CGFloat)] = [("x = 7", 120), ("m = x + 4 =", 200), ("n + 1 =", 280)]
}
#endif
