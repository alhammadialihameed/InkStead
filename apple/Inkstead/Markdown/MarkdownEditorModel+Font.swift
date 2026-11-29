// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// A Markdown note's font (UI-27): the `font` property in its front matter, a built-in name or a kept catalog
// font's id. It travels with the note, so other devices and exports show the same font.

extension MarkdownEditorModel {
    /// The note's `font` property; nil when it has none (the reading font).
    var noteFont: String? {
        Self.frontMatterValue("font", in: text).map(FontNames.current)
    }

    /// The value of `key` in the front matter of `text`, without quotes.
    static func frontMatterValue(_ key: String, in text: String) -> String? {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        for line in lines.dropFirst() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "---" || trimmed == "..." { break }
            guard let colon = trimmed.firstIndex(of: ":"),
                  trimmed[..<colon].trimmingCharacters(in: .whitespaces) == key else { continue }
            let value = trimmed[trimmed.index(after: colon)...].trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            return value.isEmpty ? nil : value
        }
        return nil
    }
}
