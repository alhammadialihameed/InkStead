// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import Observation
import UIKit

/// State of one open Markdown note: its text in step with the core's note
/// (every edit goes to `NoteBackend.replace`, one undo step each), the spans
/// for styling, properties, the wikilink picker and saving.
@MainActor
@Observable
final class MarkdownEditorModel {
    let library: LibraryBackend
    private(set) var note: NoteBackend
    private(set) var path: String
    /// "Search the web" from the text's menu (UI-28): the editor asks first.
    var selectionToolCall: SelectionToolCall?
    private(set) var title: String
    private(set) var text: String
    private(set) var spans: [MarkdownSpan] = []
    private(set) var properties: [PropertyEntry] = []
    private(set) var mode: MarkdownMode
    /// Simple or Advanced (#184); Simple always shows the live view, without its marks.
    private(set) var editorMode: MarkdownEditorMode
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// Rich blocks for the live view (M6), with their stable overlay keys.
    private(set) var blocks: [MarkdownBlock] = []
    /// Flashcards in the note, for their icons at the end of the line (LRN-03).
    private(set) var cardMarks: [CardMarkEntry] = []
    private(set) var blockKeys: [String] = []
    /// Callouts folded or unfolded in this editor only (MD-16 step 3).
    var foldOverrides: [Int: Bool] = [:]
    /// `type: checklist` in the front matter (LRN-01).
    private(set) var isChecklist = false
    var checkedCollapsed = false
    /// A date phrase typed on a task line, offered as fields (LRN-02 step 3).
    private(set) var dateSuggestion: TaskDateSuggestion?

    /// The selection in the text view, in UTF-16 offsets.
    var selection = NSRange(location: 0, length: 0)
    /// Others see where this cursor is (SYN-26); only while the note shows.
    @ObservationIgnored var reportsCursor = false
    /// Called once at the next edit, then cleared: the views' Copy to notes toast goes then (AUD-23).
    @ObservationIgnored var onNextEdit: (() -> Void)?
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
    @ObservationIgnored private var windowObserver: NSObjectProtocol?

    init(library: LibraryBackend, path: String, line: Int? = nil, heading: String? = nil) throws {
        self.library = library
        let note = try library.openNote(path)
        self.note = note
        self.path = path
        title = note.title.isEmpty ? LibraryPath.stem(path) : note.title
        text = note.text()
        let editorMode = MarkdownEditorModeStore().openMode(for: path)
        self.editorMode = editorMode
        mode = editorMode == .simple ? .live : MarkdownEditorModel.storedMode(for: path)
        checkedCollapsed = KnowledgeSettings.shared.checkedCollapsed
        restyle()
        refreshUndo()
        refreshCardMarks()
        // M9: the same note typed into in another window.
        windowObserver = WindowSync.observe(WindowSync.noteChanged, for: self) { [weak self] info in
            guard let self, info[WindowSync.pathKey] == self.path else { return }
            self.followOtherWindow()
        }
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

    /// Moves the remembered view and this note's own editor choice (#184) to a new path.
    static func moveStoredModes(from oldPath: String, to newPath: String) {
        moveStoredMode(from: oldPath, to: newPath)
        MarkdownEditorModeStore().moveOverride(from: oldPath, to: newPath)
    }

    /// The remembered views and editor choices (#184) of a note, or of every note in a folder,
    /// taken off its path: a new note made later with the same name opens as a new note
    /// (batch 11: a new "Untitled.md" opened in Advanced, the choice of one trashed before).
    /// Give them to `putStoredModes` to bring them back with the note (Undo).
    static func takeStoredModes(under path: String) -> StoredModes {
        let defaults = UserDefaults.standard
        var taken = StoredModes(path: path, values: [])
        for key in defaults.dictionaryRepresentation().keys {
            for prefix in storedModePrefixes where key.hasPrefix(prefix) {
                let notePath = String(key.dropFirst(prefix.count))
                guard notePath == path || notePath.hasPrefix(path + "/"),
                      let value = defaults.string(forKey: key) else { continue }
                taken.values.append((prefix, String(notePath.dropFirst(path.count)), value))
                defaults.removeObject(forKey: key)
            }
        }
        return taken
    }

    /// Puts views and editor choices taken with `takeStoredModes` back, at the note's path now.
    static func putStoredModes(_ taken: StoredModes, at path: String) {
        for (prefix, rest, value) in taken.values {
            UserDefaults.standard.set(value, forKey: prefix + path + rest)
        }
    }

    /// Forgets every note's remembered view and editor choice; the device default stays.
    static func forgetAllStoredModes() {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys where storedModePrefixes.contains(where: key.hasPrefix) {
            defaults.removeObject(forKey: key)
        }
    }

    /// The views and editor choices of the notes at and under one path.
    struct StoredModes {
        var path: String
        var values: [(prefix: String, rest: String, value: String)]
    }

    private static var storedModePrefixes: [String] { [modeKey(""), MarkdownEditorModeStore.overrideKey("")] }

    /// The choice from the mode sheet (#184): for this note, or with `forEveryNote` the
    /// device default. Advanced comes back in the view last used for this note.
    func setEditorMode(_ newMode: MarkdownEditorMode, forEveryNote: Bool) {
        MarkdownEditorModeStore().choose(newMode, for: path, forEveryNote: forEveryNote)
        editorMode = newMode
        mode = newMode == .simple ? .live : Self.storedMode(for: path)
        linkQuery = nil
        slashQuery = nil
    }

    /// The Aa menu of Simple: the text style of the selected lines.
    func setTextStyle(_ style: SimpleTextStyle) {
        apply(SimpleTextStyle.edit(style, text: text, selection: selection))
    }

    func setMode(_ mode: MarkdownMode) {
        if editorMode == .simple, mode != .live {
            // Source or Reading asked for in Simple (Note info › Edit as YAML): this note goes
            // to Advanced, which has them (#184).
            MarkdownEditorModeStore().choose(.advanced, for: path, forEveryNote: false)
            editorMode = .advanced
        }
        self.mode = mode
        UserDefaults.standard.set(mode.rawValue, forKey: Self.modeKey(path))
        linkQuery = nil
        slashQuery = nil
    }

    // MARK: Editing

    /// A change the user typed in the text view. `newText` is the view's text afterwards.
    func userEdited(range: NSRange, replacement: String, newText: String) {
        guard !rejectRetiredEditor() else { return }
        firedNextEdit()
        do {
            try note.replace(start: range.location, length: range.length, with: replacement)
        } catch {
            // Fall back to a whole-text replace so the core stays in step.
            do {
                try note.setText(newText)
            } catch {
                if !rejectRetiredEditor() { errorMessage = error.userMessage }
                return
            }
        }
        text = newText
        afterChange()
        updateDateSuggestion()
    }

    /// Applies an edit made by the app (formatting bar, list continuation,
    /// link picker) and moves the selection.
    private func firedNextEdit() {
        guard let next = onNextEdit else { return }
        onNextEdit = nil
        next()
    }

    func apply(_ edit: MarkdownFormatting.Edit) {
        firedNextEdit()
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

    /// "Update the note" (DOC-16): the page's changes merged by the core,
    /// applied part by part so highlights and handwriting stay. One undo
    /// step; the core keeps the text from before as a version.
    func applyWebUpdate(_ merged: String) {
        guard merged != text else { return }
        do {
            try note.setTextInParts(merged)
            // As replaceQuietly: the cursor stays and the view does not scroll.
            text = note.text()
            scrollsToPendingSelection = false
            externalRevision += 1
            afterChange()
            saveNow()
        } catch {
            errorMessage = error.userMessage
        }
    }

    // MARK: Version history (M8)

    /// Takes the note's text after a version was restored. The core made
    /// the change and saved it.
    func takeRestoredText() {
        syncFromNote()
        isDirty = false
    }

    /// Saves a version when the note closes, if it changed (ORG-12).
    func checkpoint() {
        guard !rejectRetiredEditor() else { return }
        let library = library, path = path
        Task.detached(priority: .utility) {
            _ = try? library.history?.checkpointNote(path)
        }
    }

    // MARK: Remote edits (M2b)

    /// Applies what other devices typed into this note, keeping the cursor
    /// on the same characters. The core already holds these edits, so
    /// nothing needs saving.
    func applyRemoteEdits() {
        let edits = note.takeRemoteEdits()
        guard !edits.isEmpty else { return }
        show(RemoteEdits.apply(edits, to: text, selection: selection))
        // The core gave the edits to this window only; the others follow.
        WindowSync.post(WindowSync.noteChanged, from: self, [WindowSync.pathKey: path])
    }

    /// M9: another window of this library changed the note (the windows
    /// share the core's note): takes its text, keeping the cursor on the
    /// same characters.
    func followOtherWindow() {
        guard !rejectRetiredEditor() else { return }
        let coreText = note.text()
        guard let edit = WindowSync.edit(from: text, to: coreText) else { return }
        show(RemoteEdits.apply([edit], to: text, selection: selection))
    }

    private func show(_ result: RemoteEdits.Result) {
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
        WindowSync.post(WindowSync.noteChanged, from: self, [WindowSync.pathKey: path])
    }

    func restyle() {
        spans = library.markdownSpans(text)
        properties = library.noteProperties(text)
        var found = KnowledgeCore.markdownBlocks(text)
        if text.contains(".svg"), let refs = library.knowledge?.inkBlockRefs(notePath: path, text: text) {
            found = RichBlockMerge.merge(found, inkBlocks: refs)
        }
        let tables = KnowledgeCore.markdownTables(text)
        found = RichBlockMerge.merge(found, tables: tables)
        blocks = found
        blockKeys = RichBlockStyler.keys(found)
        // `checklist: true` is the format (tasks-format.md); `type: checklist` is read too.
        isChecklist = properties.contains { property in
            let value = property.value.trimmingCharacters(in: .whitespaces).lowercased()
            return (property.key == "checklist" && value == "true") || (property.key == "type" && value == "checklist")
        }
    }

    /// The checked items at the bottom of a checklist note, for the "Checked (n)" group.
    var checkedGroup: CheckedGroup? {
        guard isChecklist, KnowledgeSettings.shared.moveCheckedToBottom,
              let group = ChecklistEditing.checkedGroup(in: text) else { return nil }
        return CheckedGroup(range: group.range, count: group.count, collapsed: checkedCollapsed)
    }

    /// Replaces text without moving the cursor of the main text view: an
    /// edit made in a column editor (MD-17), a live table cell, or the slide split sheet.
    func replaceQuietly(range: NSRange, with replacement: String) {
        let ns = text as NSString
        guard range.location >= 0, NSMaxRange(range) <= ns.length else { return }
        guard ns.substring(with: range) != replacement else { return }
        do {
            try note.replace(start: range.location, length: range.length, with: replacement)
            text = ns.replacingCharacters(in: range, with: replacement)
            scrollsToPendingSelection = false
            externalRevision += 1
            afterChange()
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// Applies a core-computed UTF-16 patch without moving the main text view's cursor.
    func applyCoreEdit(_ edit: CoreTextEdit) {
        replaceQuietly(range: edit.range, with: edit.text)
    }

    /// Moves the cursor after an edit the app made elsewhere in the text, without scrolling.
    func keepSelection(_ range: NSRange) {
        pendingSelection = range
        scrollsToPendingSelection = false
        selection = range
    }

    // MARK: Tasks and checklists (LRN-01, LRN-02)

    /// Checks or unchecks the task on `line`; in a checklist the item moves
    /// to the bottom, with its subitems.
    func toggleTask(line: Int) {
        let moves = isChecklist && KnowledgeSettings.shared.moveCheckedToBottom
        guard let edit = ChecklistEditing.toggle(text: text, line: line, moveChecked: moves, today: DayString.today,
                                                 syntax: KnowledgeSettings.shared.taskSyntax) else { return }
        let length = (text as NSString).length - edit.range.length + (edit.replacement as NSString).length
        let caret = NSRange(location: min(selection.location, length), length: 0)
        apply(MarkdownFormatting.Edit(range: edit.range, replacement: edit.replacement, selection: caret))
        UISelectionFeedbackGenerator().selectionChanged()
    }

    /// The task line the cursor is on, if any.
    var currentTaskLine: (range: NSRange, task: TaskLine)? {
        let ns = text as NSString
        let line = MarkdownText.lineRange(in: ns, at: selection.location)
        guard let task = TaskLine(ns.substring(with: line)) else { return nil }
        return (line, task)
    }

    /// Writes date, reminder, recurrence and priority after the task on the cursor's line.
    func setFieldsOnCurrentTask(_ fields: TaskFieldValues) {
        guard let current = currentTaskLine else { return }
        // As the core writes them (flow 9): fields that are there keep their
        // place, new ones go at the end; the picker showed this line.
        let line = (text as NSString).substring(with: current.range)
        let written = TaskLineWriter.markdown(line, fields: fields, dataview: KnowledgeSettings.shared.taskSyntax == "dataview")
        let caret = NSRange(location: current.range.location + (written as NSString).length, length: 0)
        apply(MarkdownFormatting.Edit(range: current.range, replacement: written, selection: caret))
    }

    private func updateDateSuggestion() {
        guard KnowledgeSettings.shared.naturalLanguage, selection.length == 0, let current = currentTaskLine,
              !current.task.text.isEmpty else {
            dateSuggestion = nil
            return
        }
        let line = (text as NSString).substring(with: current.range)
        guard let found = KnowledgeCore.parseNaturalDate(line, lang: KL.lang, nowMs: Date().epochMs),
              found.start >= current.task.prefixLength else {
            dateSuggestion = nil
            return
        }
        dateSuggestion = TaskDateSuggestion(lineRange: current.range, match: found)
    }

    func dismissDateSuggestion() {
        dateSuggestion = nil
    }

    /// Turns the typed phrase into task fields: "tomorrow 9:00" becomes
    /// `📅 2026-10-28 (@2026-10-28 09:00)`.
    func acceptDateSuggestion() {
        guard let suggestion = dateSuggestion else { return }
        dateSuggestion = nil
        let ns = text as NSString
        guard NSMaxRange(suggestion.lineRange) <= ns.length else { return }
        let line = ns.substring(with: suggestion.lineRange) as NSString
        let phrase = NSIntersectionRange(suggestion.match.range, NSRange(location: 0, length: line.length))
        let without = line.replacingCharacters(in: phrase, with: "").replacingOccurrences(of: "  ", with: " ")
        guard var task = TaskLine(without) else { return }
        task.text = task.text.trimmingCharacters(in: .whitespaces)
        task.fields.due = suggestion.match.date
        if let time = suggestion.match.time { task.fields.reminder = suggestion.match.date + " " + time }
        if let recurrence = suggestion.match.recurrence { task.fields.recurrence = recurrence }
        let written = task.write(syntax: KnowledgeSettings.shared.taskSyntax)
        apply(MarkdownFormatting.Edit(
            range: suggestion.lineRange, replacement: written,
            selection: NSRange(location: suggestion.lineRange.location + (written as NSString).length, length: 0)
        ))
    }

    // MARK: Inserting blocks and templates

    /// Inserts text on its own lines at the cursor and puts the cursor at `caret` inside it.
    func insertBlock(_ snippet: String, caret: Int) {
        let ns = text as NSString
        let at = min(selection.location, ns.length)
        let line = MarkdownText.lineRange(in: ns, at: at)
        var prefix = ""
        var insertAt = at
        if !ns.substring(with: line).trimmingCharacters(in: .whitespaces).isEmpty {
            insertAt = NSMaxRange(line)
            prefix = "\n"
        }
        apply(MarkdownFormatting.Edit(
            range: NSRange(location: insertAt, length: 0), replacement: prefix + snippet,
            selection: NSRange(location: insertAt + (prefix as NSString).length + caret, length: 0)
        ))
    }

    /// Inserts an expanded template at the cursor; front matter keys the
    /// note doesn't have yet go into its own front matter (MD-11 step 2).
    func insertTemplateText(_ result: NoteTemplateResult) {
        let merged = TemplateMerge.merge(template: result.text, into: text, at: selection.location, cursor: result.cursor)
        apply(MarkdownFormatting.Edit(range: merged.range, replacement: merged.replacement, selection: merged.selection))
    }

    /// Inserts a handwriting block's embed line (MD-18) through the canvas hook.
    func insertInkBlock() {
        guard let create = InkBlockHost.create else { return }
        guard saveBeforeMutation() else { return }
        do {
            let embed = try create(path, library)
            insertBlock(embed + "\n", caret: (embed as NSString).length + 1)
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func refreshUndo() {
        canUndo = note.canUndo()
        canRedo = note.canRedo()
    }

    // MARK: Flashcards

    /// Reads the note's flashcards off the main thread.
    func refreshCardMarks() {
        guard let study = library.study else { return }
        let path = path
        Task { [weak self] in
            let marks = await Task.detached { (try? study.cardMarks(path)) ?? [] }.value
            guard let self, !self.note.retiredByLock else { return }
            if self.cardMarks != marks { self.cardMarks = marks }
        }
    }

    // MARK: Saving

    /// A lock saves or seals pending edits in the core. An old window must
    /// never acquire a new handle, even if the vault is already open again.
    private func rejectRetiredEditor() -> Bool {
        guard note.retiredByLock else { return false }
        saveTask?.cancel()
        suggestionTask?.cancel()
        isDirty = false
        text = ""
        spans = []
        properties = []
        blocks = []
        blockKeys = []
        cardMarks = []
        linkSuggestions = []
        linkQuery = nil
        slashQuery = nil
        dateSuggestion = nil
        canUndo = false
        canRedo = false
        selection = NSRange(location: 0, length: 0)
        pendingSelection = selection
        externalRevision += 1
        errorMessage = EncryptionFailure.locked.message
        return true
    }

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
        _ = saveBeforeMutation()
    }

    private func saveBeforeMutation() -> Bool {
        saveTask?.cancel()
        guard !rejectRetiredEditor() else { return false }
        guard isDirty else { return true }
        do {
            try note.save()
            isDirty = false
            Announcer.saved()
            refreshCardMarks()
            return true
        } catch {
            errorMessage = error.userMessage
            return false
        }
    }

    // MARK: Rename

    /// Incoming links found before a rename (`3:md-rename-links`), so the editor can ask whether to update them.
    struct PendingRename: Equatable {
        let newName: String
        let links: Int
        let notes: Int
    }

    /// What a rename did: the name before, the incoming links, and whether they were updated.
    struct RenameOutcome: Equatable {
        let oldName: String
        let links: Int
        let notes: Int
        let updatedLinks: Bool
    }

    /// Inspects a requested rename before applying it, returning the incoming link count when valid.
    func pendingRename(to newName: String) -> PendingRename? {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != title else { return nil }
        let mentions = (try? library.backlinks(path)) ?? []
        return PendingRename(newName: name, links: mentions.count, notes: Set(mentions.map(\.sourcePath)).count)
    }

    /// Renames the note's file, optionally leaving incoming links untouched when `updateLinks` is false (`3:md-rename-links`).
    @discardableResult
    func rename(to newName: String, updateLinks: Bool = true) -> RenameOutcome? {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != title, saveBeforeMutation() else { return nil }
        let oldPath = path
        let oldName = LibraryPath.stem(oldPath)
        let mentions = (try? library.backlinks(oldPath)) ?? []
        let sourcePaths = Set(mentions.map(\.sourcePath))
        var preservedTexts: [String: String] = [:]
        if !updateLinks {
            for sourcePath in sourcePaths {
                if let content = try? library.openNote(sourcePath).text() {
                    preservedTexts[sourcePath] = content
                }
            }
        }
        do {
            let entry = try library.rename(oldPath, to: name)
            if !updateLinks {
                for (sourcePath, originalText) in preservedTexts {
                    let targetPath = sourcePath == oldPath ? entry.path : sourcePath
                    if let sourceNote = try? library.openNote(targetPath), sourceNote.text() != originalText {
                        try? sourceNote.setText(originalText)
                        try? sourceNote.save()
                    }
                }
            }
            Self.moveStoredModes(from: oldPath, to: entry.path)
            RecentActivity.move(from: oldPath, to: entry.path)
            try reopen(at: entry)
            return RenameOutcome(oldName: oldName, links: mentions.count, notes: sourcePaths.count, updatedLinks: updateLinks)
        } catch {
            errorMessage = error.userMessage
            return nil
        }
    }

    /// The prompt asking whether to update incoming links after choosing a new name (`3:md-rename-links`).
    static func renameLinksPrompt(_ pending: PendingRename) -> String {
        if pending.links == 1 {
            return KL.tr("1 link in 1 note points to this note. Update it to the new name?")
        }
        return KL.tr("\(pending.links) links in \(pending.notes) notes point to this note. Update them to the new name?")
    }

    /// The toast after a rename (M11 / `3:md-rename-links`).
    static func renameMessage(_ outcome: RenameOutcome) -> String {
        guard outcome.links > 0 else { return L10n.tr("Renamed") }
        if !outcome.updatedLinks { return KL.tr("Renamed. Links were not updated.") }
        return switch outcome.links {
        case 1: KL.tr("Renamed. 1 link updated.")
        default: KL.tr("Renamed. \(outcome.links) links in \(outcome.notes) notes updated.")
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

    /// Re-reads the note after a core-level edit (such as renaming, merging or removing a tag).
    func reloadFromNote() {
        do {
            try reopen(at: try library.item(path))
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func reopen(at entry: LibraryEntry) throws {
        guard !rejectRetiredEditor() else { return }
        let reopened = try library.openNote(entry.path)
        guard !rejectRetiredEditor() else { return }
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

    /// True when the open `[[` query is an embed (`![[`).
    var isEmbedLinkQuery: Bool {
        guard let open = linkQuery, open.start >= 3 else { return false }
        let ns = text as NSString
        guard open.start <= ns.length else { return false }
        return ns.character(at: open.start - 3) == 0x21
    }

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
                let offered = { (entry: LibraryEntry) in entry.path != current && entry.kind != .folder }
                let matches = ((try? library.quickSwitch(query, limit: 8)) ?? []).filter(offered)
                // "[[" alone: the recents, then the other notes, so a new library offers its notes too.
                guard query.trimmingCharacters(in: .whitespaces).isEmpty, matches.count < 8 else { return matches }
                return AllNotes.recentsFirst(matches, then: AllNotes.newestFirst(library).filter(offered), limit: 8)
            }.value
            guard !Task.isCancelled else { return }
            self?.linkSuggestions = found
        }
    }

    // MARK: "/" for blocks (flow 3, M9)

    /// The "/query" before the caret while the Insert popover is open.
    private(set) var slashQuery: SlashQuery?
    /// The chosen row of the popover.
    private(set) var slashSelected = 0
    /// Where the caret is, in the text view's visible frame, for the popover's arrow.
    var slashAnchor: CGRect = .zero
    /// A "/" closed with Escape stays closed until it is gone.
    @ObservationIgnored private var dismissedSlashStart: Int?
    /// "Insert template" from the popover; the editor opens its template sheet.
    @ObservationIgnored var onSlashTemplate: () -> Void = {}

    /// "/" works in Simple and in Advanced's Source view.
    var slashEnabled: Bool { editorMode == .simple || mode == .source }

    /// The blocks that match what follows the "/".
    var slashItems: [InsertBlockItem] {
        SlashTrigger.filter(InsertBlockMenu.items(), query: slashQuery?.query ?? "")
    }

    /// Called on every selection or text change: is the caret after a "/" that opens Insert?
    func updateSlashQuery() {
        let found = slashEnabled && selection.length == 0
            ? SlashTrigger.query(in: text as NSString, caret: selection.location) : nil
        if found?.start != dismissedSlashStart { dismissedSlashStart = nil }
        let shown = found?.start == dismissedSlashStart ? nil : found
        guard shown != slashQuery else { return }
        if shown?.start != slashQuery?.start || shown?.query != slashQuery?.query { slashSelected = 0 }
        slashQuery = shown
    }

    /// Escape, or a tap outside the popover.
    func dismissSlash() {
        guard let slashQuery else { return }
        dismissedSlashStart = slashQuery.start
        self.slashQuery = nil
    }

    /// The arrow keys.
    func moveSlashSelection(by delta: Int) {
        let count = slashItems.count
        guard count > 0 else { return }
        slashSelected = (slashSelected + delta + count) % count
    }

    /// Return: inserts the chosen block; false when nothing matches (the popover closes).
    @discardableResult
    func insertSelectedSlashItem() -> Bool {
        let items = slashItems
        guard items.indices.contains(slashSelected) else {
            dismissSlash()
            return false
        }
        insertSlashItem(items[slashSelected])
        return true
    }

    /// Removes the "/query" and inserts `item` where it was.
    func insertSlashItem(_ item: InsertBlockItem) {
        guard let query = slashQuery, NSMaxRange(query.range) <= (text as NSString).length else { return }
        slashQuery = nil
        dismissedSlashStart = nil
        apply(MarkdownFormatting.Edit(range: query.range, replacement: "",
                                      selection: NSRange(location: query.start, length: 0)))
        InsertBlockMenu.perform(item, model: self, onTemplate: onSlashTemplate)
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
        guard !rejectRetiredEditor() else { return nil }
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
        guard !rejectRetiredEditor() else { return false }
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

// MARK: - Presence (M8, SYN-26)

extension MarkdownEditorModel {
    /// Tells others this note is open, with the cursor.
    func startPresence() {
        reportsCursor = true
        library.presenceView(item: path, page: nil)
        reportCursor()
    }

    func reportCursor() {
        guard reportsCursor, mode != .reading else { return }
        library.presenceCursor(anchor: selection.location, head: selection.location + selection.length)
    }

    func stopPresence() {
        reportsCursor = false
        library.presenceView(item: nil, page: nil)
    }
}
