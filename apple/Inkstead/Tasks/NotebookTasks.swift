// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

/// Ticks and clears tasks. A task from a notebook is a checkbox on a page: the
/// core finds it but cannot change it, so it is toggled on its page like a tap
/// on the canvas would (LRN-01).
enum NotebookTasks {
    /// Sets a task done or open. Returns the updated task when the core
    /// returns one (Markdown and todo.txt tasks).
    @discardableResult
    static func setDone(_ task: TaskEntry, _ done: Bool, library: LibraryBackend) throws -> TaskEntry? {
        guard task.source == .notebook else {
            guard let knowledge = library.knowledge else { throw CocoaError(.featureUnsupported) }
            return try knowledge.setTaskDone(task.id, done: done)
        }
        guard let objectID = task.objectID, let pageID = task.pageID,
              let notebookID = try library.item(task.path).notebookID else {
            throw CocoaError(.featureUnsupported)
        }
        let page = try library.openNotebook(id: notebookID).openPage(id: pageID)
        guard let canvas = page as? CanvasPageBackend else { throw CocoaError(.featureUnsupported) }
        guard let box = try canvas.objects().first(where: { $0.id == objectID && $0.kind == .checkbox }) else {
            throw CocoaError(.fileNoSuchFile)
        }
        // Undo holds the original task even after the tick was saved.
        guard (box.bool("checked") ?? false) != done else { return nil }
        _ = try canvas.toggleCheckbox(objectID)
        try page.save()
        return nil
    }
}

/// Whole-list edits on the Markdown source, preserving the text outside checklist items.
struct ChecklistBatch {
    private struct Line {
        let body: String
        let full: String
        let task: TaskLine?
        let indent: Int
        let isProtected: Bool

        var belongsToList: Bool {
            !isProtected && (task != nil || (indent > 0 && !body.trimmingCharacters(in: .whitespaces).isEmpty))
        }
    }

    private let lines: [Line]
    private let scope: Range<Int>

    init(_ text: String, around anchor: Int? = nil) {
        let source = text as NSString
        let protectedKinds: Set<MarkdownBlockKind> = [.code, .mermaid, .math, .base, .dataview]
        var protected = KnowledgeCore.markdownBlocks(text).filter { protectedKinds.contains($0.kind) }.map(\.range)
        if let front = TemplateMerge.frontMatter(text) { protected.append(front.range) }
        var lines: [Line] = []
        var cursor = 0
        while cursor < source.length {
            var end = 0
            var contentsEnd = 0
            source.getLineStart(nil, end: &end, contentsEnd: &contentsEnd, for: NSRange(location: cursor, length: 0))
            let body = source.substring(with: NSRange(location: cursor, length: contentsEnd - cursor))
            let full = source.substring(with: NSRange(location: cursor, length: end - cursor))
            let indent = body.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            let isProtected = protected.contains { NSLocationInRange(cursor, $0) }
            let task = isProtected ? nil : TaskLine(body)
            lines.append(Line(body: body, full: full, task: task, indent: indent, isProtected: isProtected))
            cursor = end
        }
        self.lines = lines
        if let anchor {
            guard lines.indices.contains(anchor), lines[anchor].task != nil else {
                scope = 0..<0
                return
            }
            var lower = anchor
            var upper = anchor + 1
            while lower > 0, lines[lower - 1].belongsToList { lower -= 1 }
            while upper < lines.count, lines[upper].belongsToList { upper += 1 }
            scope = lower..<upper
        } else {
            scope = lines.indices
        }
    }

    var hasItems: Bool { lines[scope].contains { $0.task != nil } }
    var hasCheckedItems: Bool { lines[scope].contains { $0.task?.done == true } }

    func uncheckAll() -> String {
        let uncheckedLines = lines[scope].map { line in
            guard let task = line.task, task.done else { return line.full }
            let body = line.body as NSString
            let status = NSRange(location: (task.indent + task.marker).utf16.count + 2, length: 1)
            let unchecked = body.replacingCharacters(in: status, with: " ").replacingOccurrences(
                of: #"\s*(?:✅\x{FE0F}?\s*\d{4}-\d{2}-\d{2}|\[completion::\s*\d{4}-\d{2}-\d{2}\s*\])"#,
                with: "", options: [.regularExpression, .caseInsensitive]
            )
            return unchecked + (line.full as NSString).substring(from: body.length)
        }.joined()
        return replacingScope(with: uncheckedLines)
    }

    func deleteChecked() -> String {
        var kept = ""
        var deletedIndent: Int?
        for line in lines[scope] {
            if let deletedIndent, line.indent > deletedIndent, line.belongsToList {
                continue
            }
            deletedIndent = nil
            if line.task?.done == true {
                deletedIndent = line.indent
            } else {
                kept += line.full
            }
        }
        return replacingScope(with: kept)
    }

    var plainText: String {
        lines[scope].compactMap { line in
            guard let task = line.task, !task.text.isEmpty else { return nil }
            return task.indent + (task.done ? "✓ " : "☐ ") + TaskText.display(task.text)
        }.joined(separator: "\n")
    }

    private func replacingScope(with text: String) -> String {
        lines[..<scope.lowerBound].map(\.full).joined() + text + lines[scope.upperBound...].map(\.full).joined()
    }
}
