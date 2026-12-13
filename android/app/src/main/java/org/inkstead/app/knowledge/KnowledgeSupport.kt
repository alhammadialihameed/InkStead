// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.TextChange

/**
 * The M6 part of the core as the app sees it: the free functions here, the library calls in
 * [KnowledgeLibrary]. [KnowledgeBridge] picks the native one (UniFFI) or [StubKnowledge].
 *
 * Calls can throw when a file cannot be read or written; the screens catch and show a message.
 */
interface KnowledgeCore {
    val isNative: Boolean

    /** Math, Mermaid, code, callouts, columns and other divs, bases, Dataview and ink blocks. */
    fun markdownBlocks(text: String): List<MdBlock>

    /** The tables of [text] that can be drawn and edited cell by cell; others stay text. */
    fun markdownTables(text: String): List<MdTable> = emptyList()

    /** The edit that puts [value] in the cell from [start] to [end] of this same [text], or null when that is not safe. */
    fun markdownCellPatch(text: String, start: Int, end: Int, value: String): TextChange? = null

    /** Where [text] starts its slides; null without the native core. */
    fun slideSplitInfo(text: String): SlideSplitInfo? = null

    /** The edit that writes [choice] in the note's properties, or null when they cannot be changed safely. */
    fun slideSplitPatch(text: String, choice: SlideSplit): TextChange? = null

    /** Highlights lines [firstLine] to [lastLine] (counted from 0, inclusive) of [code]. */
    fun highlightCode(lang: String, code: String, dark: Boolean, firstLine: Int, lastLine: Int): List<CodeSpan>

    fun codeLanguages(): List<String>

    /** Renders an SVG (a Mermaid diagram) to PNG bytes at [scale] (1 = 1 px per SVG unit). */
    fun svgToPng(svg: String, scale: Float): ByteArray

    /** A Moment-style date [pattern] with month and day names in [lang] ("en", "nl", "ar"). */
    fun formatDate(pattern: String, ms: Long, lang: String): String

    fun parseNaturalDate(text: String, lang: String, nowMs: Long): NaturalDate?

    fun todoSpans(text: String, today: String): List<TxtSpan>

    fun calendarSpans(text: String, today: String): List<TxtSpan>

    /** The M6 calls of an open library; [library] must come from the same core. */
    fun library(library: InkLibraryHandle): KnowledgeLibrary
}

/** The M6 calls on an open library. Paths are library paths, as everywhere else. */
interface KnowledgeLibrary {
    // Render cache (app-private, Q-MD-3)

    fun renderCacheGet(key: String): String?

    fun renderCachePut(key: String, value: String)

    /** The reading view's HTML with cached diagrams for [theme] (`light`, `dark`); null if unsupported. */
    fun markdownHtmlThemed(text: String, notePath: String, theme: String): String? = null

    // Callouts and KaTeX macros (synced settings, mirrored to .inkstead/*.json)

    fun calloutTypes(): List<CalloutType>

    fun setCustomCallouts(json: String)

    /** The KaTeX macros as a JSON object, `{"\\R": "\\mathbb{R}"}`. */
    fun katexMacros(): String

    fun setKatexMacros(json: String)

    // Templates and daily notes (MD-11, MD-12, MD-21)

    fun templates(): List<LibraryItem>

    fun expandTemplate(templatePath: String, ctx: TemplateContext): TemplateResult

    fun createNoteFromTemplate(parent: String, title: String, templatePath: String, ctx: TemplateContext): LibraryItem

    /**
     * The note's whole new text with the template inserted at [at] (UTF-16) and its properties
     * merged, with the cursor in that text. Nothing is written: apply the text to the open note.
     * Prompts work as in [expandTemplate].
     */
    fun insertTemplate(notePath: String, at: Int, templatePath: String, ctx: TemplateContext): TemplateResult

    /** Opens or creates the daily note for [date]; "" is today. */
    fun dailyNote(date: String): LibraryItem

    /** Days of [month] ("YYYY-MM") that have a daily note. */
    fun dailyNoteDates(month: String): List<String>

    fun adjacentDaily(path: String, step: Int): LibraryItem?

    // Bases (MD-19)

    /** [source] is a `.base` path or `note.md#<block index>`; [view] "" is the first view. */
    fun baseQuery(source: String, view: String, offset: Int, limit: Int): BaseResult

    fun setNoteProperty(path: String, key: String, value: String)

    fun createNoteInGroup(source: String, view: String, group: String, title: String): LibraryItem

    /** [scope] is "folder:<path>", "tag:<tag>" or "all". */
    fun newBase(parent: String, name: String, scope: String): LibraryItem

    // Tasks and reminders (LRN-01, LRN-02)

    fun tasks(filter: TaskFilter): List<TaskItem>
    fun taskSteps(path: String, taskId: String): TaskSteps = error("Task steps unavailable")
    fun editTaskStep(path: String, taskId: String, revision: String, edit: StepEdit): Unit = error("Task steps unavailable")

    fun setTaskDone(id: String, done: Boolean): TaskItem?

    fun setTaskFields(id: String, fields: TaskFields)

    /** "Later": writes the new reminder time into the file. */
    fun snoozeTask(id: String, untilMs: Long)

    fun reminders(fromMs: Long, limit: Int): List<Reminder>

    // todo.txt (LRN-13)

    fun todoAdd(path: String, text: String)

    fun todoComplete(path: String, line: Int)

    /** Moves completed tasks to [donePath]; returns how many. */
    fun todoArchive(path: String, donePath: String): Int

    // calendar.txt (LRN-14)

    fun calendarDays(path: String, from: String, to: String): List<CalendarDay>

    fun calendarAdd(path: String, date: String, text: String)

    fun calendarGenerateYear(path: String, year: Int)

    fun calendarSortMerge(path: String)

    fun agenda(from: String, to: String): List<AgendaItem>

    // Checklists (LRN-01)

    fun newChecklist(parent: String, title: String): LibraryItem

    /** Checks or unchecks the item on [line]; checked items move to the bottom. */
    fun checklistToggle(path: String, line: Int)

    // Slides (MD-20, LRN-12)

    fun slides(notePath: String, text: String): SlideDeck

    // Quick capture (ORG-14)

    /** [kind] is "notebook" or "note"; [via] "widget", "lockscreen", "shortcut" or "stylus". */
    fun quickCapture(kind: String, via: String): LibraryItem

    // The system assistant (ORG-20): the core hides encrypted notes and locked notebooks.

    /** A quick capture in the inbox with [text]. */
    fun assistantNewNote(text: String, appLocked: Boolean, capturesWhileLocked: Boolean): LibraryItem

    /** [text] as a new paragraph at the end of a Markdown note. */
    fun assistantAddToNote(path: String, text: String, appLocked: Boolean, capturesWhileLocked: Boolean)

    /** A task line in the inbox's Tasks.md; [due] is YYYY-MM-DD. Returns the file's path. */
    fun assistantAddTask(text: String, due: String?, appLocked: Boolean, capturesWhileLocked: Boolean): String

    // Titles in system search (ORG-08): titles only; the core leaves out encrypted notes,
    // encrypted folders and locked notebooks, and lists nothing while the setting is off.

    /** The library's id, which every entry's id starts with. */
    fun systemSearchLibraryId(): String

    fun systemSearchItems(): List<SystemSearchEntry>

    /** "Titles in system search" for this library (Q-ORG-10; synced, on). */
    fun systemSearchOn(): Boolean

    fun setSystemSearchOn(on: Boolean)

    // Handwriting blocks (MD-18)

    fun inkBlockRefs(notePath: String, text: String): List<InkBlockRef>
}
