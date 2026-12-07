// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import UIKit

/// Deep link to a library item (`inkstead://open?path=...&page=...`) for
/// Share › "Copy link to this item" (Flow 13).
enum ItemLink {
    struct Target: Equatable, Hashable {
        let path: String
        let page: String?
    }

    /// Builds an `inkstead://open` URL for a library path and optional page identifier.
    static func url(path: String, page: String? = nil) -> URL? {
        guard !path.isEmpty else { return nil }
        var components = URLComponents()
        components.scheme = "inkstead"
        components.host = "open"
        var items = [URLQueryItem(name: "path", value: path)]
        if let page, !page.isEmpty {
            items.append(URLQueryItem(name: "page", value: page))
        }
        components.queryItems = items
        return components.url
    }

    /// Parses an `inkstead://open?path=...` URL back into its library path and optional page.
    static func parse(_ url: URL) -> Target? {
        guard url.scheme?.lowercased() == "inkstead",
              url.host?.lowercased() == "open",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let path = components.queryItems?.first(where: { $0.name == "path" })?.value,
              !path.isEmpty else {
            return nil
        }
        let page = components.queryItems?.first(where: { $0.name == "page" })?.value
        return Target(path: path, page: (page?.isEmpty == false) ? page : nil)
    }

    /// Copies the item's deep link to the system pasteboard and returns the link text.
    @MainActor
    @discardableResult
    static func copy(path: String, page: String? = nil, pasteboard: UIPasteboard = .general) -> String? {
        guard let text = url(path: path, page: page)?.absoluteString else { return nil }
        pasteboard.string = text
        return text
    }
}
