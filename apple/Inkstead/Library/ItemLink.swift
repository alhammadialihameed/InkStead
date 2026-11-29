// SPDX-License-Identifier: GPL-3.0-or-later

import UIKit
import UniformTypeIdentifiers

/// Flow 13, share menu: a link that opens an item of the library from anywhere (Notes, Messages, a note's link),
/// `inkstead://open?path=<library path>`, with `&page=<page id>` for a notebook's page (a page number from 0 for a
/// PDF) and `&line=<n>` for a note's line. The same `open?path=` as the reading view's resolved wiki links
/// (ReadingView), so a copied link pasted into a note opens there too.
enum ItemLink {
    /// The link to `path`; nil only for an empty path.
    static func url(path: String, pageID: String? = nil, line: Int? = nil) -> URL? {
        guard !path.isEmpty else { return nil }
        var text = "inkstead://open?path=\(encode(path))"
        if let pageID, !pageID.isEmpty { text += "&page=\(encode(pageID))" }
        if let line { text += "&line=\(line)" }
        return URL(string: text)
    }

    /// What an `inkstead://open?path=` link asks for: nil for any other link, and for the reading view's
    /// `open?create=` (a note still to be made).
    static func target(of url: URL) -> (path: String, pageID: String?, line: Int?)? {
        guard url.scheme == "inkstead", url.host() == "open" else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard let path = value("path"), !path.isEmpty else { return nil }
        let page = value("page").flatMap { $0.isEmpty ? nil : $0 }
        return (path, page, value("line").flatMap { Int($0) })
    }

    /// Copy link: the link on the pasteboard, as a URL and as text, said aloud for VoiceOver. The caller shows the
    /// "Link copied" toast where it shows its toasts.
    @MainActor
    @discardableResult
    static func copy(path: String, pageID: String? = nil, line: Int? = nil) -> Bool {
        guard let url = url(path: path, pageID: pageID, line: line) else { return false }
        // One item with both: apps that take a link get the URL, a text field the text.
        UIPasteboard.general.items = [[UTType.url.identifier: url, UTType.utf8PlainText.identifier: url.absoluteString]]
        Announcer.say(copiedMessage)
        return true
    }

    static var copiedMessage: String { XKL.tr("Link copied") }

    /// Percent-encodes everything but ASCII letters, digits and `-._~/`, as the core's links do (`&`, `=`, `+`, `#`
    /// and `?` too), so a name with any of them comes back whole.
    private static func encode(_ value: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}

extension NotebookEditorModel {
    /// Flow 13, share menu: Copy link to this notebook at the page on screen.
    @MainActor
    func copyLink() {
        if ItemLink.copy(path: notebookPath, pageID: currentPage?.id) {
            toast = EditorToast(message: ItemLink.copiedMessage)
        }
    }
}
