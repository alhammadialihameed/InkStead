// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// Property edits the editor makes itself (flow 3, Writing A1 and
// Properties A2): the Status chip that moves on when tapped, and Note info's
// Add property and Add tag. Only the key's own lines change; everything else
// in the front matter stays as written.

enum NoteProperties {
    /// Main's order: a tap on the Status chip moves to the next one.
    static let statusCycle = ["Planned", "Draft", "In review", "Done"]

    /// The status after `current`. "Doing" and "in progress" count as In
    /// review; a value the cycle doesn't know starts it at Draft. A value
    /// written in small letters stays in small letters.
    static func nextStatus(_ current: String) -> String {
        let value = current.trimmingCharacters(in: .whitespaces)
        let lower = value.lowercased()
        let index: Int? = switch lower {
        case "doing", "in progress": 2
        case "todo", "to do", "backlog": 0
        case "finished", "complete", "completed": 3
        default: statusCycle.firstIndex { $0.lowercased() == lower }
        }
        let next = index.map { statusCycle[($0 + 1) % statusCycle.count] } ?? "Draft"
        return !value.isEmpty && value == lower ? next.lowercased() : next
    }

    /// A value as YAML: as it is when that reads back the same, else quoted.
    static func yaml(_ value: String) -> String {
        let plain = value.range(of: #"^[^\s:#\[\]{}'",&*!|>%@`-][^:#\[\]{}"]*$"#, options: .regularExpression) != nil
            && !value.hasSuffix(" ") && !["true", "false", "null", "yes", "no", "~"].contains(value.lowercased())
        if plain || value.hasPrefix("[") && value.hasSuffix("]") { return value }
        return "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }

    /// A list of tags as YAML (`[lab, physics]`).
    static func list(_ items: [String]) -> String {
        "[" + items.map { yaml($0) }.joined(separator: ", ") + "]"
    }

    /// The edit that sets `key` to `value` (a YAML value) in the front
    /// matter, making the front matter when the note has none.
    static func set(_ key: String, to value: String, in text: String) -> (range: NSRange, replacement: String) {
        let line = key + ": " + value
        guard let front = TemplateMerge.frontMatter(text) else {
            return (NSRange(location: 0, length: 0), "---\n" + line + "\n---\n")
        }
        let ns = text as NSString
        var offset = (ns.substring(to: min(ns.length, 4)).hasPrefix("---\r") ? 5 : 4)
        for entry in front.entries {
            let length = (entry.text as NSString).length
            // Entries follow each other line by line inside the block.
            let found = ns.range(of: entry.text, options: [], range: NSRange(location: offset, length: front.closeLocation - offset))
            if found.location != NSNotFound {
                offset = found.location
                if entry.key == key {
                    return (NSRange(location: found.location, length: length), line)
                }
                offset += length
            }
        }
        return (NSRange(location: front.closeLocation, length: 0), line + "\n")
    }
}

extension MarkdownEditorModel {
    /// The note's status, nil when it has none.
    var statusProperty: PropertyEntry? {
        properties.first { $0.key.lowercased() == "status" }
    }

    /// Writes a property into the note's front matter, as one undo step,
    /// keeping the cursor where it was in the text.
    func setProperty(_ key: String, yamlValue: String) {
        let edit = NoteProperties.set(key, to: yamlValue, in: text)
        let delta = (edit.replacement as NSString).length - edit.range.length
        var kept = selection
        if edit.range.location <= kept.location { kept.location = max(0, kept.location + delta) }
        replaceQuietly(range: edit.range, with: edit.replacement)
        keepSelection(kept)
    }

    /// The Status chip's tap: the next status, written into the note.
    @discardableResult
    func cycleStatus() -> String? {
        guard let status = statusProperty else { return nil }
        let next = NoteProperties.nextStatus(status.displayValue)
        setProperty(status.key, yamlValue: NoteProperties.yaml(next))
        return next
    }

    /// Note info's Add tag: the tag goes into the `tags` property.
    func addTag(_ raw: String) {
        let tag = raw.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        guard !tag.isEmpty, !tag.contains(" ") else { return }
        let existing = properties.first { PropertyChip.isTags($0) }
        var tags = existing?.listValues ?? []
        guard !tags.contains(where: { $0.lowercased() == tag.lowercased() }) else { return }
        tags.append(tag)
        setProperty(existing?.key ?? "tags", yamlValue: NoteProperties.list(tags))
    }
}
