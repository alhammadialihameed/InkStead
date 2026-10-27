// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation

/// State of one open Markdown note: its text in step with the core's note
/// (every edit goes to `NoteBackend.replace`, one undo step each), the spans
/// for styling, properties, the wikilink picker and saving.
@MainActor
@Observable
final class MarkdownEditorModel {
    let library: LibraryBackend
    private(set) var note: NoteBackend
    private(set) var path: String
    private(set) var title: String
    private(set) var text: String
    private(set) var spans: [MarkdownSpan] = []
    private(set) var properties: [PropertyEntry] = []
    private(set) var mode: MarkdownMode
    private(set) var canUndo = false
    private(set) var canRedo = false

    /// The selection in the text view, in UTF-16 offsets.
    var selection = NSRange(location: 0, length: 0)
    /// Bumped when the text changed from outside the text view (undo, the
    /// formatting bar, the link picker); the view then syncs from `text`.
    private(set) var externalRevision = 0
    /// Where the selection goes after an outside change.
    private(set) var pendingSelection: NSRange?
    /// False when the outside change came from another device: the view
    /// keeps the cursor where it is without scrolling to it.
    private(set) var scrollsToPendingSelection = true
    /// The selection to apply after an outside change, once.
    func takePendingSelection() -> NSRange? {
        guard let selection = pendingSelection else { return nil }
        pendingSelection = nil
        return selection
    }

    /// A range to scroll to and select once (from search, backlinks or the outline).
    var revealRange: NSRange?
    /// Bumped by `reveal(_:)` so the text view notices.
    private(set) var revealRevision = 0

    func reveal(_ range: NSRange) {
        revealRange = range
        revealRevision += 1
    }

    /// The unfinished `[[` link before the cursor, if any.
    private(set) var linkQuery: (query: String, start: Int)?
    private(set) var linkSuggestions: [LibraryEntry] = []

    var errorMessage: String?

    private var saveTask: Task<Void, Never>?
    private var suggestionTask: Task<Void, Never>?
    private var isDirty = false

    init(library: LibraryBackend, path: String, line: Int? = nil, heading: String? = nil) throws {
        self.library = library
        let note = try library.openNote(path)
        self.note = note
        self.path = path
        title = note.title.isEmpty ? LibraryPath.stem(path) : note.title
        text = note.text()
        mode = MarkdownEditorModel.storedMode(for: path)
        restyle()
        refreshUndo()
        if let heading, let headingLine = self.line(ofHeading: heading),
           let range = MarkdownText.rangeOfLine(headingLine, in: text as NSString) {
            reveal(range)
        } else if let line, let range = MarkdownText.rangeOfLine(line, in: text as NSString) {
            reveal(range)
        }
    }

    // MARK: Mode

    private static func modeKey(_ path: String) -> String { "md.view." + path }

    /// The view last used for this file, otherwise live (MD-01).
    static func storedMode(for path: String) -> MarkdownMode {
        MarkdownMode(rawValue: UserDefaults.standard.string(forKey: modeKey(path)) ?? "") ?? .live
    }

    /// Keeps the remembered view when a note gets a new path (rename, move).
    static func moveStoredMode(from oldPath: String, to newPath: String) {
        let defaults = UserDefaults.standard
        guard oldPath != newPath, let stored = defaults.string(forKey: modeKey(oldPath)) else { return }
        defaults.set(stored, forKey: modeKey(newPath))
        defaults.removeObject(forKey: modeKey(oldPath))
    }

    func setMode(_ mode: MarkdownMode) {
        self.mode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey(path))
        linkQuery = nil
    }

    // MARK: Editing

    /// A change the user typed in the text view. `newText` is the view's text afterwards.
    func userEdited(range: NSRange, replacement: String, newText: String) {
        do {
            try note.replace(start: range.location, length: range.length, with: replacement)
        } catch {
            // Fall back to a whole-text replace so the core stays in step.
            try? note.setText(newText)
        }
        text = newText
        afterChange()
    }

    /// Applies an edit made by the app (formatting bar, list continuation,
    /// link picker) and moves the selection.
    func apply(_ edit: MarkdownFormatting.Edit) {
        let ns = text as NSString
        guard edit.range.location >= 0, edit.range.location + edit.range.length <= ns.length else { return }
        do {
            try note.replace(start: edit.range.location, length: edit.range.length, with: edit.replacement)
            text = ns.replacingCharacters(in: edit.range, with: edit.replacement)
            pendingSelection = edit.selection
            scrollsToPendingSelection = true
            selection = edit.selection
            externalRevision += 1
            afterChange()
        } catch {
            errorMessage = error.userMessage
        }
    }

    func format(_ action: MarkdownFormatting.Action) {
        apply(MarkdownFormatting.edit(action, text: text, selection: selection))
    }

    /// What Enter does on a list line (MD-01 step 5), or nil for a plain newline.
    func listContinuation(at range: NSRange) -> MarkdownFormatting.Edit? {
        guard range.length == 0 else { return nil }
        let ns = text as NSString
        let line = MarkdownText.lineRange(in: ns, at: range.location)
        guard range.location == line.location + line.length else { return nil }
        guard let marker = MarkdownFormatting.continuation(forLine: ns.substring(with: line)) else { return nil }
        if marker.isEmpty {
            // Enter on an empty item ends the list: clear the marker.
            return MarkdownFormatting.Edit(range: line, replacement: "", selection: NSRange(location: line.location, length: 0))
        }
        let insert = "\n" + marker
        return MarkdownFormatting.Edit(
            range: range, replacement: insert,
            selection: NSRange(location: range.location + (insert as NSString).length, length: 0)
        )
    }

    /// Typing `[` after `[` closes the link: `[[|]]` (MD-01 step 5).
    func bracketCompletion(at range: NSRange, typed: String) -> MarkdownFormatting.Edit? {
        guard typed == "[", range.length == 0, range.location > 0 else { return nil }
        let ns = text as NSString
        guard ns.character(at: range.location - 1) == 0x5B else { return nil }
        if range.location < ns.length, ns.character(at: range.location) == 0x5D { return nil }
        return MarkdownFormatting.Edit(range: range, replacement: "[]]", selection: NSRange(location: range.location + 1, length: 0))
    }

    /// Indents or outdents the selected lines by two spaces (Tab, Shift-Tab).
    func indent(outdent: Bool) {
        let ns = text as NSString
        let line = MarkdownText.lineRange(in: ns, at: selection.location)
        let content = ns.substring(with: line)
        if outdent {
            let spaces = content.prefix { $0 == " " }.count
            let remove = min(2, spaces)
            guard remove > 0 else { return }
            apply(MarkdownFormatting.Edit(
                range: NSRange(location: line.location, length: remove), replacement: "",
                selection: NSRange(location: max(line.location, selection.location - remove), length: selection.length)))
        } else {
            apply(MarkdownFormatting.Edit(
                range: NSRange(location: line.location, length: 0), replacement: "  ",
                selection: NSRange(location: selection.location + 2, length: selection.length)))
        }
    }

    func undo() {
        guard (try? note.undo()) == true else { refreshUndo(); return }
        syncFromNote()
    }

    func redo() {
        guard (try? note.redo()) == true else { refreshUndo(); return }
        syncFromNote()
    }

    /// Takes the text from the core after it changed there (undo, redo).
    private func syncFromNote() {
        let old = text as NSString
        let new = note.text()
        if let change = TextDiff.replacement(from: old, to: new as NSString) {
            let end = change.range.location + (change.text as NSString).length
            pendingSelection = NSRange(location: end, length: 0)
            scrollsToPendingSelection = true
            selection = pendingSelection ?? selection
        }
        text = new
        externalRevision += 1
        afterChange()
    }

    // MARK: Remote edits (M2b)

    /// Applies what other devices typed into this note, keeping the cursor
    /// on the same characters. The core already holds these edits, so
    /// nothing needs saving.
    func applyRemoteEdits() {
        let edits = note.takeRemoteEdits()
        guard !edits.isEmpty else { return }
        let result = RemoteEdits.apply(edits, to: text, selection: selection)
        let coreText = note.text()
        if result.text == coreText {
            text = result.text
            selection = result.selection
        } else {
            // Out of step (an edit was missed): take the core's text and keep
            // the cursor at the same offset as far as it fits.
            text = coreText
            let length = (coreText as NSString).length
            let location = min(result.selection.location, length)
            selection = NSRange(location: location, length: min(result.selection.length, length - location))
        }
        pendingSelection = selection
        scrollsToPendingSelection = false
        externalRevision += 1
        restyle()
        refreshUndo()
        updateLinkQuery()
    }

    private func afterChange() {
        isDirty = true
        restyle()
        refreshUndo()
        scheduleSave()
    }

    func restyle() {
        spans = library.markdownSpans(text)
        properties = library.noteProperties(text)
    }

    private func refreshUndo() {
        canUndo = note.canUndo()
        canRedo = note.canRedo()
    }

    // MARK: Saving

    /// Saves one second after the last edit.
    private func scheduleSave() {
        RecentActivity.edited(path)
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        saveTask?.cancel()
        guard isDirty else { return }
        do {
            try note.save()
            isDirty = false
        } catch {
            errorMessage = error.userMessage
        }
    }

    // MARK: Rename

    /// Renames the note's file; links to it are updated by the core (MD-07).
    func rename(to newName: String) -> Bool {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != title else { return false }
        saveNow()
        do {
            let entry = try library.rename(path, to: name)
            Self.moveStoredMode(from: path, to: entry.path)
            RecentActivity.move(from: path, to: entry.path)
            try reopen(at: entry)
            return true
        } catch {
            errorMessage = error.userMessage
            return false
        }
    }

    /// Follows the note to `newPath` after it was moved elsewhere ("Move to…" or its Undo).
    func followMove(to newPath: String) {
        do {
            try reopen(at: try library.item(newPath))
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func reopen(at entry: LibraryEntry) throws {
        let reopened = try library.openNote(entry.path)
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey(entry.path))
        note = reopened
        path = entry.path
        title = entry.name
        text = reopened.text()
        externalRevision += 1
        restyle()
        refreshUndo()
    }

    // MARK: Links

    /// Called on every selection or text change: is the cursor inside `[[...`?
    func updateLinkQuery() {
        guard mode != .reading, selection.length == 0,
              let open = MarkdownText.openWikilinkQuery(in: text as NSString, before: selection.location) else {
            if linkQuery != nil { linkQuery = nil; linkSuggestions = [] }
            return
        }
        if linkQuery?.query == open.query, linkQuery?.start == open.start { return }
        linkQuery = open
        suggestionTask?.cancel()
        let library = library
        let query = open.query
        let current = path
        suggestionTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(60))
            guard !Task.isCancelled else { return }
            let found = await Task.detached(priority: .userInitiated) {
                ((try? library.quickSwitch(query, limit: 8)) ?? []).filter { $0.path != current && $0.kind != .folder }
            }.value
            guard !Task.isCancelled else { return }
            self?.linkSuggestions = found
        }
    }

    func dismissLinkPicker() {
        linkQuery = nil
        linkSuggestions = []
    }

    /// Finishes the open link with `name`: `[[name]]`, cursor after it.
    func completeLink(with name: String) {
        guard let open = linkQuery else { return }
        let ns = text as NSString
        let cursor = selection.location
        let range = NSRange(location: open.start, length: max(0, cursor - open.start))
        let closed = cursor + 2 <= ns.length && ns.substring(with: NSRange(location: cursor, length: 2)) == "]]"
        let replacement = closed ? name : name + "]]"
        let after = open.start + (name as NSString).length + 2
        apply(MarkdownFormatting.Edit(range: range, replacement: replacement, selection: NSRange(location: after, length: 0)))
        dismissLinkPicker()
    }

    /// The link name to insert for an item: the stem for notes, the full
    /// file name for anything else.
    static func linkName(for entry: LibraryEntry) -> String {
        entry.kind == .note ? LibraryPath.stem(entry.path) : LibraryPath.lastComponent(entry.path)
    }

    /// The note a link points at, creating it in this note's folder when it
    /// does not exist yet (MD-05 step 5). Nil for attachments that are missing.
    func targetPath(for link: WikiLink) -> String? {
        if link.target.isEmpty { return path }
        if let resolved = try? library.resolveLink(link.target, from: path) { return resolved }
        do {
            let folder = LibraryPath.parent(path)
            let name = LibraryPath.lastComponent(link.target)
            let entry = try library.createNote(in: folder, title: name)
            return entry.path
        } catch {
            errorMessage = error.userMessage
            return nil
        }
    }

    /// The line number of a heading in the text, for `[[Note#Heading]]`.
    func line(ofHeading heading: String) -> Int? {
        let wanted = heading.lowercased()
        let ns = text as NSString
        for span in spans where span.kind == .heading {
            let line = ns.substring(with: span.range)
            let title = line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces).lowercased()
            if title == wanted { return MarkdownText.lineNumber(in: ns, at: span.start) }
        }
        return nil
    }

    /// The headings for the outline: level, text and range.
    var outline: [(level: Int, title: String, range: NSRange)] {
        let ns = text as NSString
        return spans.filter { $0.kind == .heading }.map { span in
            let line = ns.substring(with: span.range)
            return (span.level, line.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces), span.range)
        }
    }

    // MARK: Unlinked mentions

    /// Turns an unlinked mention into a link (MD-08 step 3): the text becomes
    /// `[[Title]]`, or `[[Title|text]]` when its spelling differs.
    func link(_ mention: Mention) -> Bool {
        do {
            let other = try library.openNote(mention.sourcePath)
            let source = other.text() as NSString
            guard let line = MarkdownText.rangeOfLine(mention.line, in: source) else { return false }
            let found = source.range(of: title, options: [.caseInsensitive], range: line)
            guard found.location != NSNotFound else { return false }
            let written = source.substring(with: found)
            let link = written == title ? "[[\(title)]]" : "[[\(title)|\(written)]]"
            try other.replace(start: found.location, length: found.length, with: link)
            try other.save()
            return true
        } catch {
            errorMessage = error.userMessage
            return false
        }
    }
}
