// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// DOC-16 from Share: compiled into the app and the share extension. The extension only leaves the link in the app
// group (it never fetches anything); the app takes it when it becomes active and opens "Save this web page" with it,
// or saves it straight away when "Remember my choice" is on.

enum SharedWebPages {
    static let appGroup = "group.org.inkstead.app"
    private static let key = "share.webPages"
    /// Links older than this are dropped rather than opened out of the blue.
    static let maxAge: TimeInterval = 24 * 60 * 60

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroup) }

    /// The web address in what was shared: a URL, or the first web link in plain text ("Look: https://…").
    static func address(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = URL(string: trimmed), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
           url.host() != nil {
            return trimmed
        }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        let range = NSRange(trimmed.startIndex..., in: trimmed)
        for match in detector.matches(in: trimmed, range: range) {
            if let url = match.url, let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" {
                return url.absoluteString
            }
        }
        return nil
    }

    /// The extension's side: adds `address` to what waits for the app. False when it isn't added: there is no app
    /// group, or what waits there can't be read (see GroupSettings) and writing would lose it.
    @discardableResult
    static func leave(
        _ address: String, now: Date = Date(), in defaults: UserDefaults? = defaults,
        source: GroupSettings.Source = .group(appGroup)
    ) -> Bool {
        guard let defaults else { return false }
        var list: [[String: Any]] = []
        switch GroupSettings.read(key, from: defaults, source: source) {
        case .value(let value): list = value as? [[String: Any]] ?? []
        case .nothing: break
        case .cantTell: return false
        }
        list.append(["url": address, "at": now.timeIntervalSince1970])
        defaults.set(Array(list.suffix(20)), forKey: key)
        return true
    }

    /// The app's side: the links left since it last looked, oldest first, without the stale ones. Taking clears them.
    /// What can't be read (see GroupSettings) stays for a later start.
    static func take(
        now: Date = Date(), from defaults: UserDefaults? = defaults, source: GroupSettings.Source = .group(appGroup)
    ) -> [String] {
        guard let defaults, case .value(let value) = GroupSettings.read(key, from: defaults, source: source),
              let list = value as? [[String: Any]] else { return [] }
        defaults.removeObject(forKey: key)
        return list.compactMap { item in
            guard let url = item["url"] as? String, let at = item["at"] as? Double,
                  now.timeIntervalSince1970 - at < maxAge else { return nil }
            return url
        }
    }
}
