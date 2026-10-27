// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Inserts an expanded template into a note (MD-11 step 2): the body goes
/// at the cursor, and front matter keys the note doesn't have yet go into
/// the note's own front matter. Keys it has already stay as they are.
enum TemplateMerge {
    struct FrontMatter {
        /// The whole block, from the opening `---` to after the closing one's newline.
        var range: NSRange
        /// Where the closing `---` line starts.
        var closeLocation: Int
        /// Top-level entries: the key and its lines, nested lines included.
        var entries: [(key: String, text: String)]
    }

    static func frontMatter(_ text: String) -> FrontMatter? {
        let ns = text as NSString
        guard text.hasPrefix("---\n") || text.hasPrefix("---\r\n") else { return nil }
        let lines = text.components(separatedBy: "\n")
        var offset = (lines[0] as NSString).length + 1
        var entries: [(key: String, text: String)] = []
        for line in lines.dropFirst() {
            let length = (line as NSString).length
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == "---" || trimmed == "..." {
                let end = min(ns.length, offset + length + 1)
                return FrontMatter(range: NSRange(location: 0, length: end), closeLocation: offset, entries: entries)
            }
            if let first = line.first, first != " ", first != "\t", first != "-", first != "#",
               let colon = line.firstIndex(of: ":") {
                entries.append((String(line[..<colon]).trimmingCharacters(in: .whitespaces), line))
            } else if !entries.isEmpty {
                entries[entries.count - 1].text += "\n" + line
            }
            offset += length + 1
        }
        return nil
    }

    static func merge(template: String, into text: String, at location: Int, cursor: Int?)
        -> (range: NSRange, replacement: String, selection: NSRange) {
        let ns = text as NSString
        var at = max(0, min(location, ns.length))
        var body = template
        var bodyCursor = cursor
        var added: [String] = []

        if let incoming = frontMatter(template) {
            let templateNS = template as NSString
            body = templateNS.substring(from: NSMaxRange(incoming.range))
            if let c = bodyCursor { bodyCursor = max(0, c - NSMaxRange(incoming.range)) }
            let existing = Set(frontMatter(text)?.entries.map(\.key) ?? [])
            added = incoming.entries.filter { !existing.contains($0.key) }.map(\.text)
        }

        guard !added.isEmpty else {
            let caret = at + min((body as NSString).length, bodyCursor ?? (body as NSString).length)
            return (NSRange(location: at, length: 0), body, NSRange(location: caret, length: 0))
        }

        // One edit from the start of the note to the cursor, so the front
        // matter and the body land in a single undo step.
        var head: String
        var between: String
        if let own = frontMatter(text) {
            at = max(at, NSMaxRange(own.range))
            let before = ns.substring(to: own.closeLocation)
            let close = ns.substring(with: NSRange(location: own.closeLocation, length: NSMaxRange(own.range) - own.closeLocation))
            head = before + added.joined(separator: "\n") + "\n" + close
            between = ns.substring(with: NSRange(location: NSMaxRange(own.range), length: at - NSMaxRange(own.range)))
        } else {
            head = "---\n" + added.joined(separator: "\n") + "\n---\n"
            between = ns.substring(to: at)
        }
        if !head.hasSuffix("\n") { head += "\n" }
        let prefix = head + between
        let replacement = prefix + body
        let caret = (prefix as NSString).length + min((body as NSString).length, bodyCursor ?? (body as NSString).length)
        return (NSRange(location: 0, length: at), replacement, NSRange(location: caret, length: 0))
    }
}
