// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Code block › Make a base instead (flow 3, the owner's kept rows): a Dataview query, which Inkstead keeps as text,
/// as a base (a live table of notes). `TABLE a, b FROM #tag` or `FROM "folder"` become the base's filter and columns;
/// WHERE, SORT and the rest are left for the person to set in the base.
enum DataviewBase {
    /// The base's text for `query`, or nil when it is no TABLE or LIST query.
    static func text(fromQuery query: String) -> String? {
        let line = query.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
        let words = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        guard let first = words.first?.uppercased(), first == "TABLE" || first == "LIST" else { return nil }
        // The columns: up to FROM (or WHERE, SORT, …), without "WITHOUT ID" and each column's "AS name".
        let clauses: Set<String> = ["FROM", "WHERE", "SORT", "GROUP", "LIMIT", "FLATTEN"]
        var index = 1
        if words.count > 2, words[1].uppercased() == "WITHOUT", words[2].uppercased() == "ID" { index = 3 }
        var columnWords: [String] = []
        while index < words.count, !clauses.contains(words[index].uppercased()) {
            columnWords.append(words[index])
            index += 1
        }
        let columns = first == "LIST" ? [] : columnWords.joined(separator: " ").split(separator: ",").compactMap { part -> String? in
            let name = part.trimmingCharacters(in: .whitespaces)
                .components(separatedBy: " AS ").first?.components(separatedBy: " as ").first?
                .trimmingCharacters(in: .whitespaces) ?? ""
            return name.isEmpty ? nil : name
        }
        // The source: one tag or one folder.
        var filter: String?
        if index < words.count, words[index].uppercased() == "FROM", index + 1 < words.count {
            var source = words[index + 1]
            // A folder with spaces in its name spans several words: up to the closing quote.
            if source.hasPrefix("\"") {
                var next = index + 2
                while !(source.count > 1 && source.hasSuffix("\"")), next < words.count {
                    source += " " + words[next]
                    next += 1
                }
            }
            if source.hasPrefix("#"), source.count > 1 {
                filter = "file.hasTag(\(quoted(String(source.dropFirst()))))"
            } else if source.hasPrefix("\""), source.hasSuffix("\""), source.count > 2 {
                filter = "file.inFolder(\(quoted(String(source.dropFirst().dropLast()))))"
            }
        }
        var text = ""
        if let filter { text += "filters:\n  and:\n    - \(filter)\n" }
        text += "views:\n  - type: table\n    name: Table\n    order:\n      - file.name\n"
        for column in columns where column.lowercased() != "file.name" { text += "      - \(column)\n" }
        return text
    }

    private static func quoted(_ value: String) -> String {
        "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
