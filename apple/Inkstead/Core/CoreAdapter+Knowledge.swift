// SPDX-License-Identifier: GPL-3.0-or-later

// Adapts the M6 part of the UniFFI-generated module `InksteadCore` to the
// types in KnowledgeTypes.swift. Compiled only when the core framework is
// linked; otherwise StubKnowledge.swift stands in.
//
// As in CoreAdapter.swift, calls are written with `try` throughout, so the
// file builds whichever way the core declares its errors.

#if canImport(InksteadCore)
import Foundation
import InksteadCore

private func k32(_ value: Int) -> UInt32 {
    UInt32(clamping: max(0, value))
}

// MARK: - Conversions

extension MarkdownBlockKind {
    init(_ kind: MdBlockKind) {
        switch kind {
        case .math: self = .math
        case .mermaid: self = .mermaid
        case .code: self = .code
        case .callout: self = .callout
        case .columns: self = .columns
        case .div: self = .div
        case .base: self = .base
        case .dataview: self = .dataview
        case .inkBlock: self = .inkBlock
        }
    }
}

extension MarkdownBlock {
    init(_ block: MdBlock) {
        self.init(
            start: Int(block.start), end: Int(block.end),
            contentStart: Int(block.contentStart), contentEnd: Int(block.contentEnd),
            kind: MarkdownBlockKind(block.kind), info: block.info, title: block.title,
            fold: Int(block.fold), color: block.color, depth: Int(block.depth),
            columns: block.columns.map { MarkdownColumn(start: Int($0.start), end: Int($0.end), width: $0.width) }
        )
    }
}

extension NoteTemplateContext {
    var core: TemplateContext {
        TemplateContext(title: title, folder: folder, nowMs: nowMs, lang: lang, clipboard: clipboard, answers: answers)
    }
}

extension NoteTemplateResult {
    init(_ result: TemplateResult) {
        self.init(
            text: result.text, cursor: result.cursor.map { Int($0) },
            prompts: result.prompts.map { NoteTemplatePrompt(key: $0.key, question: $0.question, options: $0.options) },
            warning: result.warning
        )
    }
}

extension BaseQueryResult {
    init(_ result: BaseResult) {
        self.init(
            views: result.views.map { BaseViewInfo(name: $0.name, kind: $0.kind, groupBy: $0.groupBy) },
            columns: result.columns, titles: result.titles,
            rows: result.rows.map { BaseRowInfo(path: $0.path, cells: $0.cells, group: $0.group, cover: $0.cover) },
            groups: result.groups, unsupported: result.unsupported, readOnly: result.readOnly
        )
    }
}

extension TaskEntry {
    init(_ item: TaskItem) {
        self.init(
            id: item.id, path: item.path, source: TaskSource(rawValue: item.source) ?? .markdown, line: Int(item.line),
            pageID: item.pageId, text: item.text, done: item.done, due: item.due, scheduled: item.scheduled,
            start: item.start, doneDate: item.doneDate, recurrence: item.recurrence, reminder: item.reminder,
            priority: Int(item.priority), tags: item.tags, projects: item.projects, contexts: item.contexts,
            objectID: item.objectId, stepsDone: Int(item.stepsDone), stepsTotal: Int(item.stepsTotal)
        )
    }
}

extension TaskQuery {
    var core: TaskFilter {
        TaskFilter(
            folders: folders, tags: tags, projects: projects, contexts: contexts,
            priorities: Data(priorities.map { UInt8(clamping: $0) }), includeDone: includeDone, query: query
        )
    }
}

extension TaskFieldValues {
    var core: TaskFields {
        TaskFields(due: due, scheduled: scheduled, start: start, recurrence: recurrence, reminder: reminder,
                   priority: UInt8(clamping: priority))
    }
}

extension CalendarDayEntry {
    init(_ day: CalendarDay) {
        self.init(
            date: day.date, week: day.week, weekday: day.weekday, line: Int(day.line),
            items: day.items.map {
                CalendarEntry(text: $0.text, start: $0.start, end: $0.end, place: $0.place, projects: $0.projects, tags: $0.tags)
            },
            hijri: day.hijri
        )
    }
}

extension TextLineSpan {
    init(_ span: TxtSpan) {
        self.init(start: Int(span.start), end: Int(span.end), kind: span.kind, level: Int(span.level))
    }
}

extension MarkdownTableAlignment {
    init(_ alignment: MdTableAlignment) {
        switch alignment {
        case .unspecified: self = .unspecified
        case .left: self = .left
        case .center: self = .center
        case .right: self = .right
        }
    }
}

extension MarkdownTable {
    init(_ table: MdTable) {
        self.init(
            start: Int(table.start), end: Int(table.end),
            alignments: table.alignments.map(MarkdownTableAlignment.init),
            rows: table.rows.map { row in
                MarkdownTableRow(
                    start: Int(row.start), end: Int(row.end), header: row.header,
                    cells: row.cells.map { MarkdownTableCell(start: Int($0.start), end: Int($0.end)) }
                )
            },
            safeToDraw: table.safeToDraw
        )
    }
}

extension CoreTextEdit {
    init(_ edit: TextEdit) {
        self.init(start: Int(edit.start), length: Int(edit.len), text: edit.text)
    }
}

extension SlideSplitMode {
    init(_ split: SlideSplit) {
        switch split {
        case .breaks: self = .dividers
        case .headingOne: self = .heading1
        case .headingTwo: self = .heading2
        case .scroll: self = .singleScrolling
        }
    }

    var core: SlideSplit {
        switch self {
        case .dividers: .breaks
        case .heading1: .headingOne
        case .heading2: .headingTwo
        case .singleScrolling: .scroll
        }
    }
}

extension SlideSplitSummary {
    init(_ info: SlideSplitInfo) {
        self.init(
            selected: SlideSplitMode(info.selected),
            breaks: Int(info.breaks),
            headingOne: Int(info.headingOne),
            headingTwo: Int(info.headingTwo),
            scroll: Int(info.scroll)
        )
    }
}

// MARK: - Free functions

enum CoreKnowledgeFunctions {
    static func markdownBlocks(_ text: String) -> [MarkdownBlock] {
        let blocks = (try? InksteadCore.markdownBlocks(text: text)) ?? []
        return blocks.map(MarkdownBlock.init)
    }

    static func markdownTables(_ text: String) -> [MarkdownTable] {
        InksteadCore.markdownTables(text: text).map(MarkdownTable.init)
    }

    static func markdownCellPatch(_ text: String, start: Int, end: Int, value: String) -> CoreTextEdit? {
        InksteadCore.markdownCellPatch(text: text, start: k32(start), end: k32(end), value: value).map(CoreTextEdit.init)
    }

    static func slideSplitInfo(_ text: String) -> SlideSplitSummary {
        SlideSplitSummary(InksteadCore.slideSplitInfo(text: text))
    }

    static func slideSplitPatch(_ text: String, choice: SlideSplitMode) -> CoreTextEdit? {
        InksteadCore.slideSplitPatch(text: text, choice: choice.core).map(CoreTextEdit.init)
    }

    static func highlightCode(lang: String, code: String, dark: Bool, firstLine: Int, lastLine: Int) -> [CodeStyleSpan] {
        let spans = (try? InksteadCore.highlightCode(
            lang: lang, code: code, dark: dark, firstLine: k32(firstLine), lastLine: k32(lastLine)
        )) ?? []
        return spans.map { CodeStyleSpan(start: Int($0.start), end: Int($0.end), color: $0.color, bold: $0.bold, italic: $0.italic) }
    }

    static func codeLanguages() -> [String] {
        (try? InksteadCore.codeLanguages()) ?? []
    }

    static func svgToPNG(_ svg: String, scale: Float) -> Data? {
        guard let bytes = try? InksteadCore.svgToPng(svg: svg, scale: scale), !bytes.isEmpty else { return nil }
        return Data(bytes)
    }

    static func formatDate(_ pattern: String, ms: Int64, lang: String) -> String {
        (try? InksteadCore.formatDate(pattern: pattern, ms: ms, lang: lang)) ?? ""
    }

    static func parseNaturalDate(_ text: String, lang: String, nowMs: Int64) -> NaturalDateMatch? {
        guard let found = (try? InksteadCore.parseNaturalDate(text: text, lang: lang, nowMs: nowMs)) ?? nil else { return nil }
        return NaturalDateMatch(start: Int(found.start), end: Int(found.end), date: found.date, time: found.time, recurrence: found.recurrence)
    }

    static func todoSpans(_ text: String, today: String) -> [TextLineSpan] {
        ((try? InksteadCore.todoSpans(text: text, today: today)) ?? []).map(TextLineSpan.init)
    }

    static func calendarSpans(_ text: String, today: String) -> [TextLineSpan] {
        ((try? InksteadCore.calendarSpans(text: text, today: today)) ?? []).map(TextLineSpan.init)
    }
}

// MARK: - Library

extension CoreLibraryBackend: KnowledgeBackend {
    func renderCacheGet(_ key: String) -> String? {
        (try? library.renderCacheGet(key: key)) ?? nil
    }

    func renderCachePut(_ key: String, value: String) {
        try? library.renderCachePut(key: key, value: value)
    }

    func markdownHTML(_ text: String, notePath: String, theme: String) -> String? {
        try? library.markdownHtmlThemed(text: text, notePath: notePath, theme: theme)
    }

    func renderKey(kind: String, source: String, theme: String) -> String? {
        try? library.renderKey(kind: kind, source: source, theme: theme)
    }

    func calloutTypes() -> [CalloutStyle] {
        let types = (try? library.calloutTypes()) ?? []
        return types.map { CalloutStyle(name: $0.name, aliases: $0.aliases, icon: $0.icon, color: $0.color) }
    }

    func setCustomCallouts(json: String) throws {
        try library.setCustomCallouts(json: json)
    }

    func katexMacros() -> String {
        (try? library.katexMacros()) ?? "{}"
    }

    func setKatexMacros(json: String) throws {
        try library.setKatexMacros(json: json)
    }

    func templates() throws -> [LibraryEntry] {
        try library.templates().map(LibraryEntry.init)
    }

    func expandTemplate(_ templatePath: String, context: NoteTemplateContext) throws -> NoteTemplateResult {
        try NoteTemplateResult(library.expandTemplate(templatePath: templatePath, ctx: context.core))
    }

    func createNoteFromTemplate(in parent: String, title: String, templatePath: String, context: NoteTemplateContext) throws -> LibraryEntry {
        try LibraryEntry(library.createNoteFromTemplate(parent: parent, title: title, templatePath: templatePath, ctx: context.core))
    }

    func insertTemplate(into notePath: String, at offset: Int, templatePath: String, context: NoteTemplateContext) throws -> NoteTemplateResult {
        try NoteTemplateResult(library.insertTemplate(notePath: notePath, at: k32(offset), templatePath: templatePath, ctx: context.core))
    }

    func dailyNote(date: String) throws -> LibraryEntry {
        try LibraryEntry(library.dailyNote(date: date))
    }

    func dailyNoteDates(month: String) throws -> [String] {
        try library.dailyNoteDates(month: month)
    }

    func adjacentDaily(_ path: String, step: Int) throws -> LibraryEntry? {
        try library.adjacentDaily(path: path, step: Int32(clamping: step)).map(LibraryEntry.init)
    }

    func baseQuery(source: String, view: String, offset: Int, limit: Int) throws -> BaseQueryResult {
        try BaseQueryResult(library.baseQuery(source: source, view: view, offset: k32(offset), limit: k32(limit)))
    }

    func setNoteProperty(_ path: String, key: String, value: String) throws {
        try library.setNoteProperty(path: path, key: key, value: value)
    }

    func createNoteInGroup(source: String, view: String, group: String, title: String) throws -> LibraryEntry {
        try LibraryEntry(library.createNoteInGroup(source: source, view: view, group: group, title: title))
    }

    func newBase(in parent: String, name: String, scope: String) throws -> LibraryEntry {
        try LibraryEntry(library.newBase(parent: parent, name: name, scope: scope))
    }

    func tasks(_ filter: TaskQuery) throws -> [TaskEntry] {
        try library.tasks(filter: filter.core).map(TaskEntry.init)
    }

    func setTaskDone(_ id: String, done: Bool) throws -> TaskEntry? {
        try Perf.measure("set task done") { try library.setTaskDone(id: id, done: done) }.map(TaskEntry.init)
    }

    func setTaskFields(_ id: String, fields: TaskFieldValues) throws {
        try Perf.measure("set task fields") { try library.setTaskFields(id: id, fields: fields.core) }
    }

    func snoozeTask(_ id: String, untilMs: Int64) throws {
        try library.snoozeTask(id: id, untilMs: untilMs)
    }

    func reminders(fromMs: Int64, limit: Int) throws -> [ReminderEntry] {
        try library.reminders(fromMs: fromMs, limit: k32(limit)).map {
            ReminderEntry(id: $0.id, taskID: $0.taskId, title: $0.title, body: $0.body, path: $0.path, line: Int($0.line), fireAtMs: $0.fireAtMs)
        }
    }

    func newChecklist(in parent: String, title: String) throws -> LibraryEntry {
        try LibraryEntry(library.newChecklist(parent: parent, title: title))
    }

    func checklistToggle(_ path: String, line: Int) throws {
        try library.checklistToggle(path: path, line: k32(line))
    }

    func todoAdd(_ path: String, text: String) throws {
        try library.todoAdd(path: path, text: text)
    }

    func todoComplete(_ path: String, line: Int) throws {
        try library.todoComplete(path: path, line: k32(line))
    }

    @discardableResult
    func todoArchive(_ path: String, donePath: String) throws -> Int {
        try Int(library.todoArchive(path: path, donePath: donePath))
    }

    func calendarDays(_ path: String, from: String, to: String) throws -> [CalendarDayEntry] {
        try library.calendarDays(path: path, from: from, to: to).map(CalendarDayEntry.init)
    }

    func calendarAdd(_ path: String, date: String, text: String) throws {
        try library.calendarAdd(path: path, date: date, text: text)
    }

    func calendarGenerateYear(_ path: String, year: Int) throws {
        try library.calendarGenerateYear(path: path, year: Int32(clamping: year))
    }

    func calendarSortMerge(_ path: String) throws {
        try library.calendarSortMerge(path: path)
    }

    func agenda(from: String, to: String) throws -> [AgendaEntry] {
        try library.agenda(from: from, to: to).map {
            AgendaEntry(date: $0.date, start: $0.start, end: $0.end, title: $0.title, source: $0.source, path: $0.path, line: Int($0.line))
        }
    }

    func slides(notePath: String, text: String) throws -> SlideDeckInfo {
        let deck = try library.slides(notePath: notePath, text: text)
        return SlideDeckInfo(
            aspect: deck.aspect, theme: deck.theme, rtl: deck.rtl,
            slides: deck.slides.map { SlideEntry(start: Int($0.start), end: Int($0.end), html: $0.html, notes: $0.notes) }
        )
    }

    func quickCapture(kind: String, via: String) throws -> LibraryEntry {
        try LibraryEntry(library.quickCapture(kind: kind, via: via))
    }

    func inkBlockRefs(notePath: String, text: String) -> [InkBlockReference] {
        let refs = (try? library.inkBlockRefs(notePath: notePath, text: text)) ?? []
        return refs.map {
            InkBlockReference(start: Int($0.start), end: Int($0.end), svgPath: $0.svgPath, inkjPath: $0.inkjPath, editable: $0.editable)
        }
    }
}
#endif
