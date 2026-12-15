// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

// App-side types for the knowledge base and productivity API of the core
// (M6): rich Markdown blocks, templates and daily notes, database views,
// tasks and reminders, todo.txt and calendar.txt, slides, quick capture and
// handwriting blocks. They mirror the UniFFI records under their own names,
// like LibraryTypes.swift does for M2. Only CoreAdapter+Knowledge.swift
// converts. Offsets are UTF-16, like NSRange; dates are "YYYY-MM-DD".

// MARK: - Rich blocks (MD-13 to MD-17)

enum MarkdownBlockKind: String, Hashable, CaseIterable {
    case math, mermaid, code, callout, columns, div, base, dataview, inkBlock, table
}

/// Column alignment of a GFM table, decided by the core's parser.
enum MarkdownTableAlignment: Hashable {
    case unspecified, left, center, right
}

/// One cell of a live table: UTF-16 source range excluding outer whitespace and pipes.
struct MarkdownTableCell: Hashable {
    var start: Int
    var end: Int

    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
}

/// One row of a live table (header or body, excluding the delimiter row).
struct MarkdownTableRow: Hashable {
    var start: Int
    var end: Int
    var header: Bool
    var cells: [MarkdownTableCell]

    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
}

/// A parsed GFM table in the note, in UTF-16 offsets. When `safeToDraw` is false, keep source mode.
struct MarkdownTable: Hashable {
    var start: Int
    var end: Int
    var alignments: [MarkdownTableAlignment]
    var rows: [MarkdownTableRow]
    var safeToDraw: Bool

    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
}

/// A minimal UTF-16 replacement computed by the core for one snapshot of a note.
struct CoreTextEdit: Hashable {
    var start: Int
    var length: Int
    var text: String

    var range: NSRange { NSRange(location: start, length: max(0, length)) }
}

/// Slide counts for each split choice and the choice currently stored in the note.
struct SlideSplitSummary: Hashable {
    var selected: SlideSplitMode
    var breaks: Int
    var headingOne: Int
    var headingTwo: Int
    var scroll: Int

    func count(for mode: SlideSplitMode) -> Int {
        switch mode {
        case .dividers: breaks
        case .heading1: headingOne
        case .heading2: headingTwo
        case .singleScrolling: scroll
        }
    }
}

/// One column of a Pandoc columns block. `width` is a fraction (0...1) once
/// the core has scaled the widths; 0 means "share what is left".
struct MarkdownColumn: Hashable {
    var start: Int
    var end: Int
    var width: Float

    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
}

/// A block the live view draws itself: a formula, a diagram, code, a
/// callout, columns, another fenced div, a database view, a Dataview query
/// or a handwriting block.
struct MarkdownBlock: Hashable, Identifiable {
    var start: Int
    var end: Int
    /// The text inside the fences or markers.
    var contentStart: Int
    var contentEnd: Int
    var kind: MarkdownBlockKind
    /// The code language, the callout type (with metadata after `|`), or the
    /// div's classes.
    var info: String
    /// A callout's title, or a diagram's title.
    var title: String
    /// -1 folded closed, 0 not foldable, 1 foldable and open.
    var fold: Int
    /// A callout color as `#RRGGBB`, or nil for the type's own.
    var color: String?
    /// Nesting depth among blocks, from 1 (as the core counts it).
    var depth: Int
    var columns: [MarkdownColumn]
    /// Parsed live table when `kind == .table`.
    var table: MarkdownTable? = nil

    /// Levels of indent: 0 for a block at the top.
    var nesting: Int { max(0, depth - 1) }

    var id: String { "\(kind.rawValue):\(start):\(end)" }
    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
    var contentRange: NSRange { NSRange(location: contentStart, length: max(0, contentEnd - contentStart)) }
}

/// A styled run of highlighted code, in UTF-16 offsets into the code.
struct CodeStyleSpan: Hashable {
    var start: Int
    var end: Int
    /// `#RRGGBB`.
    var color: String
    var bold: Bool
    var italic: Bool
}

/// A callout type, built in or from `markdown.callouts` (MD-16).
struct CalloutStyle: Hashable, Identifiable {
    var name: String
    var aliases: [String]
    /// An SF Symbol name.
    var icon: String
    /// `#RRGGBB`.
    var color: String

    var id: String { name }
}

// MARK: - Templates and daily notes (MD-11, MD-12)

struct NoteTemplatePrompt: Hashable, Identifiable {
    /// The key to answer under in `NoteTemplateContext.answers`.
    var key: String
    var question: String
    /// Empty for `{{prompt:}}`, the choices for `{{select:}}`.
    var options: [String]

    var id: String { key }
}

struct NoteTemplateContext: Hashable {
    var title: String
    var folder: String
    var nowMs: Int64
    var lang: String
    var clipboard: String
    var answers: [String: String]
}

struct NoteTemplateResult: Hashable {
    var text: String
    var cursor: Int?
    /// Questions to ask before calling again with the answers.
    var prompts: [NoteTemplatePrompt]
    /// "This template contains Templater code..." and similar.
    var warning: String?
}

// MARK: - Database views (MD-19)

struct BaseViewInfo: Hashable, Identifiable {
    var name: String
    /// "table", "kanban", "list" or "cards".
    var kind: String
    var groupBy: String?

    var id: String { name }
}

struct BaseRowInfo: Hashable, Identifiable {
    var path: String
    var cells: [String]
    var group: String
    var cover: String?

    var id: String { path }
}

struct BaseQueryResult: Hashable {
    var views: [BaseViewInfo]
    /// Property keys (`file.name`, `status`, `formula.x`).
    var columns: [String]
    /// Display names for the columns.
    var titles: [String]
    var rows: [BaseRowInfo]
    var groups: [String]
    /// The notice for an expression Inkstead doesn't support; then `rows` is empty.
    var unsupported: String?
    var readOnly: Bool

    static let empty = BaseQueryResult(views: [], columns: [], titles: [], rows: [], groups: [], unsupported: nil, readOnly: true)
}

// MARK: - Tasks and reminders (LRN-01, LRN-02, LRN-13)

enum TaskSource: String, Hashable, CaseIterable {
    case markdown, todotxt, notebook
}

struct TaskEntry: Hashable, Identifiable {
    var id: String
    var path: String
    var source: TaskSource
    /// 0-based line in the file; for notebooks the object's order on the page.
    var line: Int
    var pageID: String?
    var text: String
    var done: Bool
    var due: String?
    var scheduled: String?
    var start: String?
    var doneDate: String?
    /// In English, as the Tasks plugin writes it ("every week").
    var recurrence: String?
    /// "YYYY-MM-DD HH:MM", optionally followed by a zone name.
    var reminder: String?
    /// 0 none, 1 highest ... 5 lowest.
    var priority: Int
    var tags: [String]
    var projects: [String]
    var contexts: [String]
    /// For notebook tasks, the checkbox object on the page (M4).
    var objectID: String? = nil
    var stepsDone = 0
    var stepsTotal = 0
}

struct TaskQuery: Hashable, Codable {
    var folders: [String] = []
    var tags: [String] = []
    var projects: [String] = []
    var contexts: [String] = []
    var priorities: [Int] = []
    var includeDone = false
    var query = ""

    var isEmpty: Bool {
        folders.isEmpty && tags.isEmpty && projects.isEmpty && contexts.isEmpty && priorities.isEmpty && query.isEmpty
    }
}

struct TaskFieldValues: Hashable {
    var due: String?
    var scheduled: String?
    var start: String?
    var recurrence: String?
    var reminder: String?
    var priority: Int

    init(due: String? = nil, scheduled: String? = nil, start: String? = nil, recurrence: String? = nil, reminder: String? = nil, priority: Int = 0) {
        self.due = due
        self.scheduled = scheduled
        self.start = start
        self.recurrence = recurrence
        self.reminder = reminder
        self.priority = priority
    }

    init(_ task: TaskEntry) {
        self.init(due: task.due, scheduled: task.scheduled, start: task.start, recurrence: task.recurrence,
                  reminder: task.reminder, priority: task.priority)
    }
}

/// A date phrase the core found in typed text ("tomorrow 9:00").
struct NaturalDateMatch: Hashable {
    var start: Int
    var end: Int
    var date: String
    var time: String?
    var recurrence: String?

    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
}

struct ReminderEntry: Hashable, Identifiable {
    /// Stable: a hash of path, task text without fields, and time.
    var id: String
    var taskID: String
    var title: String
    var body: String
    var path: String
    var line: Int
    var fireAtMs: Int64

    var fireAt: Date { Date(timeIntervalSince1970: Double(fireAtMs) / 1000) }
}

// MARK: - todo.txt and calendar.txt (LRN-13, LRN-14)

/// A highlighted part of a todo.txt or calendar.txt line, in UTF-16 offsets
/// into the whole text.
struct TextLineSpan: Hashable {
    var start: Int
    var end: Int
    /// priority, project, context, keyvalue, date, due, overdue, done, time,
    /// place, tag, today, weekend, past or week.
    var kind: String
    /// The priority letter's index (A = 0) for `priority`.
    var level: Int

    var range: NSRange { NSRange(location: start, length: max(0, end - start)) }
}

struct CalendarEntry: Hashable {
    var text: String
    var start: String?
    var end: String?
    var place: String?
    var projects: [String]
    var tags: [String]
}

struct CalendarDayEntry: Hashable, Identifiable {
    var date: String
    var week: String
    /// The English abbreviation from the file ("Mon").
    var weekday: String
    var line: Int
    var items: [CalendarEntry]
    var hijri: String?

    var id: String { date }
}

struct AgendaEntry: Hashable {
    var date: String
    var start: String?
    var end: String?
    var title: String
    var source: String
    var path: String
    var line: Int
}

// MARK: - Slides (MD-20, LRN-12)

struct SlideEntry: Hashable, Identifiable {
    var start: Int
    var end: Int
    /// The slide body, rendered like the reading view.
    var html: String
    var notes: String

    var id: Int { start }
}

struct SlideDeckInfo: Hashable {
    /// "16:9", "4:3" or "16:10".
    var aspect: String
    /// "default", "dark" or "contrast".
    var theme: String
    var rtl: Bool
    var slides: [SlideEntry]

    var aspectRatio: CGFloat {
        let parts = aspect.split(separator: ":").compactMap { Double($0) }
        guard parts.count == 2, parts[0] > 0, parts[1] > 0 else { return 16.0 / 9.0 }
        return CGFloat(parts[0] / parts[1])
    }
}

// MARK: - Handwriting blocks (MD-18, the hook only)

struct InkBlockReference: Hashable, Identifiable {
    /// The embed line, in UTF-16 offsets.
    var start: Int
    var end: Int
    var svgPath: String
    var inkjPath: String
    var editable: Bool

    var id: String { inkjPath }
}

// MARK: - Backend

/// The M6 part of the library. Implemented by the core adapter and by the
/// stub; reach it through `LibraryBackend.knowledge`. Every method may be
/// called from a background thread.
protocol KnowledgeBackend: AnyObject {
    // Render cache (app-private), callouts and macros.
    func renderCacheGet(_ key: String) -> String?
    func renderCachePut(_ key: String, value: String)
    /// The reading view's HTML with diagrams keyed for `theme` ("light", "dark"
    /// or "contrast"); nil when the backend has no themed variant.
    func markdownHTML(_ text: String, notePath: String, theme: String) -> String?
    /// The core's render cache key (`kind` "inline", "display" or "mermaid"),
    /// the one the reading view's `data-key` uses; nil without the core.
    func renderKey(kind: String, source: String, theme: String) -> String?
    func calloutTypes() -> [CalloutStyle]
    func setCustomCallouts(json: String) throws
    func katexMacros() -> String
    func setKatexMacros(json: String) throws

    // Templates and daily notes.
    func templates() throws -> [LibraryEntry]
    func expandTemplate(_ templatePath: String, context: NoteTemplateContext) throws -> NoteTemplateResult
    func createNoteFromTemplate(in parent: String, title: String, templatePath: String, context: NoteTemplateContext) throws -> LibraryEntry
    /// The note's whole new text with the template inserted at `offset`
    /// (UTF-16), and the cursor in that text. Nothing is written: apply the
    /// text to the open note.
    func insertTemplate(into notePath: String, at offset: Int, templatePath: String, context: NoteTemplateContext) throws -> NoteTemplateResult
    func dailyNote(date: String) throws -> LibraryEntry
    func dailyNoteDates(month: String) throws -> [String]
    func adjacentDaily(_ path: String, step: Int) throws -> LibraryEntry?

    // Database views.
    func baseQuery(source: String, view: String, offset: Int, limit: Int) throws -> BaseQueryResult
    func setNoteProperty(_ path: String, key: String, value: String) throws
    func createNoteInGroup(source: String, view: String, group: String, title: String) throws -> LibraryEntry
    func newBase(in parent: String, name: String, scope: String) throws -> LibraryEntry

    // Tasks, reminders and checklists.
    func tasks(_ filter: TaskQuery) throws -> [TaskEntry]
    func setTaskDone(_ id: String, done: Bool) throws -> TaskEntry?
    func setTaskFields(_ id: String, fields: TaskFieldValues) throws
    func snoozeTask(_ id: String, untilMs: Int64) throws
    func reminders(fromMs: Int64, limit: Int) throws -> [ReminderEntry]
    func newChecklist(in parent: String, title: String) throws -> LibraryEntry
    func checklistToggle(_ path: String, line: Int) throws

    // todo.txt and calendar.txt.
    func todoAdd(_ path: String, text: String) throws
    func todoComplete(_ path: String, line: Int) throws
    @discardableResult func todoArchive(_ path: String, donePath: String) throws -> Int
    func calendarDays(_ path: String, from: String, to: String) throws -> [CalendarDayEntry]
    func calendarAdd(_ path: String, date: String, text: String) throws
    func calendarGenerateYear(_ path: String, year: Int) throws
    func calendarSortMerge(_ path: String) throws
    func agenda(from: String, to: String) throws -> [AgendaEntry]

    // Slides, quick capture, handwriting blocks.
    func slides(notePath: String, text: String) throws -> SlideDeckInfo
    func quickCapture(kind: String, via: String) throws -> LibraryEntry
    func inkBlockRefs(notePath: String, text: String) -> [InkBlockReference]
}

extension LibraryBackend {
    /// The M6 API of this library. Both the core adapter and the stub have it.
    var knowledge: KnowledgeBackend? { self as? KnowledgeBackend }
}

// MARK: - Free functions

/// The core's stateless M6 functions, or the stub's when the core is not linked.
enum KnowledgeCore {
    static func markdownBlocks(_ text: String) -> [MarkdownBlock] {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.markdownBlocks(text)
        #else
        return StubKnowledge.markdownBlocks(text)
        #endif
    }

    static func markdownTables(_ text: String) -> [MarkdownTable] {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.markdownTables(text)
        #else
        return StubKnowledge.markdownTables(text)
        #endif
    }

    static func markdownCellPatch(_ text: String, start: Int, end: Int, value: String) -> CoreTextEdit? {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.markdownCellPatch(text, start: start, end: end, value: value)
        #else
        return StubKnowledge.markdownCellPatch(text, start: start, end: end, value: value)
        #endif
    }

    static func slideSplitInfo(_ text: String) -> SlideSplitSummary {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.slideSplitInfo(text)
        #else
        return StubKnowledge.slideSplitInfo(text)
        #endif
    }

    static func slideSplitPatch(_ text: String, choice: SlideSplitMode) -> CoreTextEdit? {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.slideSplitPatch(text, choice: choice)
        #else
        return StubKnowledge.slideSplitPatch(text, choice: choice)
        #endif
    }

    /// Highlighting for the lines `firstLine...lastLine` (0-based) of `code`.
    static func highlightCode(lang: String, code: String, dark: Bool, firstLine: Int, lastLine: Int) -> [CodeStyleSpan] {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.highlightCode(lang: lang, code: code, dark: dark, firstLine: firstLine, lastLine: lastLine)
        #else
        return StubKnowledge.highlightCode(lang: lang, code: code, dark: dark)
        #endif
    }

    static func codeLanguages() -> [String] {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.codeLanguages()
        #else
        return StubKnowledge.codeLanguages
        #endif
    }

    /// A PNG of the SVG at `scale`, or nil when it can't be drawn.
    static func svgToPNG(_ svg: String, scale: Float) -> Data? {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.svgToPNG(svg, scale: scale)
        #else
        return nil
        #endif
    }

    static func formatDate(_ pattern: String, ms: Int64, lang: String) -> String {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.formatDate(pattern, ms: ms, lang: lang)
        #else
        return StubKnowledge.formatDate(pattern, ms: ms, lang: lang)
        #endif
    }

    static func parseNaturalDate(_ text: String, lang: String, nowMs: Int64) -> NaturalDateMatch? {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.parseNaturalDate(text, lang: lang, nowMs: nowMs)
        #else
        return StubKnowledge.parseNaturalDate(text, lang: lang, nowMs: nowMs)
        #endif
    }

    static func todoSpans(_ text: String, today: String) -> [TextLineSpan] {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.todoSpans(text, today: today)
        #else
        return StubKnowledge.todoSpans(text, today: today)
        #endif
    }

    static func calendarSpans(_ text: String, today: String) -> [TextLineSpan] {
        #if canImport(InksteadCore)
        return CoreKnowledgeFunctions.calendarSpans(text, today: today)
        #else
        return StubKnowledge.calendarSpans(text, today: today)
        #endif
    }
}

// MARK: - Dates

/// "YYYY-MM-DD" strings for the local calendar, as the core takes them.
enum DayString {
    static func make(_ date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 1970, c.month ?? 1, c.day ?? 1)
    }

    static var today: String { make(Date()) }

    /// Noon on that day, so a time zone change never moves it a day.
    static func date(_ day: String, calendar: Calendar = .current) -> Date? {
        let parts = day.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2], hour: 12))
    }

    static func adding(days: Int, to day: String) -> String {
        guard let date = date(day), let moved = Calendar.current.date(byAdding: .day, value: days, to: date) else { return day }
        return make(moved)
    }

    /// "YYYY-MM" for the month of `date`.
    static func month(_ date: Date) -> String {
        String(make(date).prefix(7))
    }

    /// A reminder value ("2026-10-30 09:00", optionally with a zone) as a date.
    static func reminderDate(_ value: String) -> Date? {
        let parts = value.split(separator: " ")
        guard parts.count >= 2, let day = date(String(parts[0])) else { return nil }
        let time = parts[1].split(separator: ":").compactMap { Int($0) }
        guard time.count == 2 else { return nil }
        var calendar = Calendar.current
        if parts.count >= 3, let zone = TimeZone(identifier: String(parts[2])) { calendar.timeZone = zone }
        var c = Calendar.current.dateComponents([.year, .month, .day], from: day)
        c.hour = time[0]
        c.minute = time[1]
        return calendar.date(from: c)
    }

    /// The reminder value for a local date and time.
    static func reminderValue(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return make(date) + String(format: " %02d:%02d", c.hour ?? 0, c.minute ?? 0)
    }
}

extension Date {
    var epochMs: Int64 { Int64((timeIntervalSince1970 * 1000).rounded()) }
}
