// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Flow 13, share menu: a link that opens an item of the library from anywhere (Notes, Messages, a note's link),
/// `inkstead://open?path=<library path>`, with `&page=<page id>` for a notebook's page (a page number from 0 for a
/// PDF) and `&line=<n>` for a note's line. The same `open?path=` as the reading view's resolved wiki links
/// (ReadingView), so a copied link pasted into a note opens there too.
enum ItemLink {
    /// What a link opens: the item, and where in it. Kept while the link waits for the app lock's unlock.
    struct Target: Codable, Equatable {
        var path: String
        var pageID: String?
        var line: Int?
    }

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
    static func target(of url: URL) -> Target? {
        guard url.scheme == "inkstead", url.host() == "open" else { return nil }
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard let path = value("path"), !path.isEmpty else { return nil }
        let page = value("page").flatMap { $0.isEmpty ? nil : $0 }
        return Target(path: path, pageID: page, line: value("line").flatMap { Int($0) })
    }

    /// Whether `path` is a file inside a notebook (`Physics.ink/book.json`): the library never lists those, so a link
    /// doesn't open them either.
    static func isInsideNotebook(_ path: String) -> Bool {
        path.split(separator: "/").dropLast().contains { $0.lowercased().hasSuffix(".ink") }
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

/// An item a link from outside the app asked for, while the app asks whether to open it.
struct LinkedItem: Equatable {
    var entry: LibraryEntry
    var place: OpenPlace
}

extension LibraryStore {
    /// Opens what a link from outside the app asks for. Anyone can send a link, so a locked notebook that only needs
    /// Face ID or the passcode asks first: with Face ID, one look would open it. One that needs the password goes
    /// straight to the password screen.
    func open(link target: ItemLink.Target) {
        guard !ItemLink.isInsideNotebook(target.path), let backend, let entry = try? backend.item(target.path) else {
            show(L10n.tr("This item is no longer in the library"))
            return
        }
        if entry.kind == .notebook, entry.encrypted || entry.locked,
           backend.notebookAccess(entry.path) == .authenticate {
            linkedItem = LinkedItem(entry: entry, place: OpenPlace(line: target.line, pageID: target.pageID))
            return
        }
        open(entry, line: target.line, pageID: target.pageID)
    }

    /// The open items cover the library (a Quick Look file doesn't).
    var coversLibrary: Bool {
        if case .file = presented { return false }
        return presented != nil
    }
}

/// Provisional, until the owner has seen it: "Open this locked notebook?" for a link, over the open items when they cover the library. It never names the
/// notebook, whose title may be hidden.
private struct LinkedItemPrompt: ViewModifier {
    let store: LibraryStore
    let isCovering: Bool

    func body(content: Content) -> some View {
        content.inkAlert(
            Text(exportKept: "Open this locked notebook?"),
            isPresented: Binding(
                get: { store.linkedItem != nil && isCovering == store.coversLibrary },
                set: { if !$0 { store.linkedItem = nil } }
            ),
            message: Text(exportKept: "A link asks to open it. Open it only if you expected this."),
            actions: [
                InkAlertAction(Text(exportKept: "Cancel"), role: .cancel),
                // The dialog clears `linkedItem` before Open runs, so Open keeps the one it was drawn for.
                InkAlertAction(Text(exportKept: "Open")) { [item = store.linkedItem] in
                    if let item { store.authenticateThenOpen(item.entry, at: item.place) }
                },
            ]
        )
    }
}

extension View {
    /// See LinkedItemPrompt. `isCovering` for the open items over the library.
    func linkedItemPrompt(_ store: LibraryStore, isCovering: Bool = false) -> some View {
        modifier(LinkedItemPrompt(store: store, isCovering: isCovering))
    }
}
