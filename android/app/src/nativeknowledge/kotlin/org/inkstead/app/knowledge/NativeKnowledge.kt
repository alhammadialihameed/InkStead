// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.core.NativeLibrary
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.TextChange
import org.inkstead.core.InkLibrary
import org.inkstead.core.AgendaItem as FfiAgendaItem
import org.inkstead.core.BaseResult as FfiBaseResult
import org.inkstead.core.CalendarDay as FfiCalendarDay
import org.inkstead.core.ItemKind as FfiItemKind
import org.inkstead.core.LibraryItem as FfiLibraryItem
import org.inkstead.core.MdBlock as FfiMdBlock
import org.inkstead.core.MdBlockKind as FfiMdBlockKind
import org.inkstead.core.MdTableAlignment as FfiMdTableAlignment
import org.inkstead.core.Reminder as FfiReminder
import org.inkstead.core.SlideDeck as FfiSlideDeck
import org.inkstead.core.SlideSplit as FfiSlideSplit
import org.inkstead.core.TaskFields as FfiTaskFields
import org.inkstead.core.TaskFilter as FfiTaskFilter
import org.inkstead.core.StepEdit as FfiStepEdit
import org.inkstead.core.TaskItem as FfiTaskItem
import org.inkstead.core.TemplateContext as FfiTemplateContext
import org.inkstead.core.TemplateResult as FfiTemplateResult
import org.inkstead.core.TxtSpan as FfiTxtSpan
import org.inkstead.core.calendarSpans as ffiCalendarSpans
import org.inkstead.core.codeLanguages as ffiCodeLanguages
import org.inkstead.core.formatDate as ffiFormatDate
import org.inkstead.core.highlightCode as ffiHighlightCode
import org.inkstead.core.markdownBlocks as ffiMarkdownBlocks
import org.inkstead.core.markdownCellPatch as ffiMarkdownCellPatch
import org.inkstead.core.markdownTables as ffiMarkdownTables
import org.inkstead.core.parseNaturalDate as ffiParseNaturalDate
import org.inkstead.core.slideSplitInfo as ffiSlideSplitInfo
import org.inkstead.core.slideSplitPatch as ffiSlideSplitPatch
import org.inkstead.core.svgToPng as ffiSvgToPng
import org.inkstead.core.todoSpans as ffiTodoSpans

/**
 * [KnowledgeCore] on top of the M6 UniFFI bindings. Only translates types. KnowledgeBridge finds
 * this object by name; it is compiled only when the bindings carry the M6 API (see
 * app/build.gradle.kts), and its libraries must have been opened by NativeCore.
 *
 * UniFFI names as in NativeCore: u32 is UInt, u8 is UByte, i8 is Byte, enums are UPPER_SNAKE_CASE.
 */
object NativeKnowledge : KnowledgeCore {
    override val isNative: Boolean = true

    override fun markdownBlocks(text: String): List<MdBlock> = ffiMarkdownBlocks(text).map { it.toApp() }

    override fun markdownTables(text: String): List<MdTable> = ffiMarkdownTables(text).filter { it.safeToDraw }.map { t ->
        MdTable(
            t.start.toInt(), t.end.toInt(),
            t.alignments.map {
                when (it) {
                    FfiMdTableAlignment.UNSPECIFIED -> MdAlignment.Unspecified
                    FfiMdTableAlignment.LEFT -> MdAlignment.Left
                    FfiMdTableAlignment.CENTER -> MdAlignment.Center
                    FfiMdTableAlignment.RIGHT -> MdAlignment.Right
                }
            },
            t.rows.map { r -> MdTableRow(r.start.toInt(), r.end.toInt(), r.header, r.cells.map { MdRange(it.start.toInt(), it.end.toInt()) }) },
        )
    }

    override fun markdownCellPatch(text: String, start: Int, end: Int, value: String): TextChange? =
        ffiMarkdownCellPatch(text, start.u(), end.u(), value)?.let { TextChange(it.start.toInt(), it.len.toInt(), it.text) }

    override fun slideSplitInfo(text: String): SlideSplitInfo = ffiSlideSplitInfo(text).let {
        SlideSplitInfo(
            when (it.selected) {
                FfiSlideSplit.BREAKS -> SlideSplit.Breaks
                FfiSlideSplit.HEADING_ONE -> SlideSplit.HeadingOne
                FfiSlideSplit.HEADING_TWO -> SlideSplit.HeadingTwo
                FfiSlideSplit.SCROLL -> SlideSplit.Scroll
            },
            mapOf(
                SlideSplit.Breaks to it.breaks.toInt(), SlideSplit.HeadingOne to it.headingOne.toInt(),
                SlideSplit.HeadingTwo to it.headingTwo.toInt(), SlideSplit.Scroll to it.scroll.toInt(),
            ),
        )
    }

    override fun slideSplitPatch(text: String, choice: SlideSplit): TextChange? = ffiSlideSplitPatch(
        text,
        when (choice) {
            SlideSplit.Breaks -> FfiSlideSplit.BREAKS
            SlideSplit.HeadingOne -> FfiSlideSplit.HEADING_ONE
            SlideSplit.HeadingTwo -> FfiSlideSplit.HEADING_TWO
            SlideSplit.Scroll -> FfiSlideSplit.SCROLL
        },
    )?.let { TextChange(it.start.toInt(), it.len.toInt(), it.text) }

    override fun highlightCode(lang: String, code: String, dark: Boolean, firstLine: Int, lastLine: Int): List<CodeSpan> =
        ffiHighlightCode(lang, code, dark, firstLine.u(), lastLine.u()).map { CodeSpan(it.start.toInt(), it.end.toInt(), it.color, it.bold, it.italic) }

    override fun codeLanguages(): List<String> = ffiCodeLanguages()

    override fun svgToPng(svg: String, scale: Float): ByteArray = ffiSvgToPng(svg, scale)

    override fun formatDate(pattern: String, ms: Long, lang: String): String = ffiFormatDate(pattern, ms, lang)

    override fun parseNaturalDate(text: String, lang: String, nowMs: Long): NaturalDate? =
        ffiParseNaturalDate(text, lang, nowMs)?.let { NaturalDate(it.start.toInt(), it.end.toInt(), it.date, it.time, it.recurrence) }

    override fun todoSpans(text: String, today: String): List<TxtSpan> = ffiTodoSpans(text, today).map { it.toApp() }

    override fun calendarSpans(text: String, today: String): List<TxtSpan> = ffiCalendarSpans(text, today).map { it.toApp() }

    override fun library(library: InkLibraryHandle): KnowledgeLibrary {
        val lib = (library as? NativeLibrary)?.lib ?: throw IllegalArgumentException("The M6 calls need a library opened by the native core")
        return NativeKnowledgeLibrary(lib)
    }
}

private class NativeKnowledgeLibrary(private val lib: InkLibrary) : KnowledgeLibrary {
    override fun renderCacheGet(key: String): String? = lib.renderCacheGet(key)

    override fun renderCachePut(key: String, value: String) = lib.renderCachePut(key, value)

    override fun markdownHtmlThemed(text: String, notePath: String, theme: String): String? =
        lib.markdownHtmlThemed(text, notePath, theme)

    override fun calloutTypes(): List<CalloutType> = lib.calloutTypes().map { CalloutType(it.name, it.aliases, it.icon, it.color) }

    override fun setCustomCallouts(json: String) = lib.setCustomCallouts(json)

    override fun katexMacros(): String = lib.katexMacros()

    override fun setKatexMacros(json: String) = lib.setKatexMacros(json)

    override fun templates(): List<LibraryItem> = lib.templates().map { it.toApp() }

    override fun expandTemplate(templatePath: String, ctx: TemplateContext): TemplateResult =
        lib.expandTemplate(templatePath, ctx.toFfi()).toApp()

    override fun createNoteFromTemplate(parent: String, title: String, templatePath: String, ctx: TemplateContext): LibraryItem =
        lib.createNoteFromTemplate(parent, title, templatePath, ctx.toFfi()).toApp()

    override fun insertTemplate(notePath: String, at: Int, templatePath: String, ctx: TemplateContext): TemplateResult =
        lib.insertTemplate(notePath, at.u(), templatePath, ctx.toFfi()).toApp()

    override fun dailyNote(date: String): LibraryItem = lib.dailyNote(date).toApp()

    override fun dailyNoteDates(month: String): List<String> = lib.dailyNoteDates(month)

    override fun adjacentDaily(path: String, step: Int): LibraryItem? = lib.adjacentDaily(path, step)?.toApp()

    override fun baseQuery(source: String, view: String, offset: Int, limit: Int): BaseResult =
        lib.baseQuery(source, view, offset.u(), limit.u()).toApp()

    override fun setNoteProperty(path: String, key: String, value: String) = lib.setNoteProperty(path, key, value)

    override fun createNoteInGroup(source: String, view: String, group: String, title: String): LibraryItem =
        lib.createNoteInGroup(source, view, group, title).toApp()

    override fun newBase(parent: String, name: String, scope: String): LibraryItem = lib.newBase(parent, name, scope).toApp()

    override fun tasks(filter: TaskFilter): List<TaskItem> = lib.tasks(filter.toFfi()).map { it.toApp() }

    override fun taskSteps(path: String, taskId: String): TaskSteps = lib.taskSteps(path, taskId).let { snapshot ->
        TaskSteps(snapshot.revision, snapshot.steps.map { TaskStep(it.id, it.text, it.done) })
    }

    override fun editTaskStep(path: String, taskId: String, revision: String, edit: StepEdit) {
        lib.editTaskStep(path, taskId, revision, when (edit) {
            is StepEdit.Add -> FfiStepEdit.Add(edit.text)
            is StepEdit.Rename -> FfiStepEdit.Rename(edit.id, edit.text)
            is StepEdit.SetDone -> FfiStepEdit.SetDone(edit.id, edit.done)
            is StepEdit.Remove -> FfiStepEdit.Remove(edit.id)
        })
    }

    override fun setTaskDone(id: String, done: Boolean): TaskItem? = lib.setTaskDone(id, done)?.toApp()

    override fun setTaskFields(id: String, fields: TaskFields) = lib.setTaskFields(id, fields.toFfi())

    override fun snoozeTask(id: String, untilMs: Long) = lib.snoozeTask(id, untilMs)

    override fun reminders(fromMs: Long, limit: Int): List<Reminder> = lib.reminders(fromMs, limit.u()).map { it.toApp() }

    override fun todoAdd(path: String, text: String) = lib.todoAdd(path, text)

    override fun todoComplete(path: String, line: Int) = lib.todoComplete(path, line.u())

    override fun todoArchive(path: String, donePath: String): Int = lib.todoArchive(path, donePath).toInt()

    override fun calendarDays(path: String, from: String, to: String): List<CalendarDay> = lib.calendarDays(path, from, to).map { it.toApp() }

    override fun calendarAdd(path: String, date: String, text: String) = lib.calendarAdd(path, date, text)

    override fun calendarGenerateYear(path: String, year: Int) = lib.calendarGenerateYear(path, year)

    override fun calendarSortMerge(path: String) = lib.calendarSortMerge(path)

    override fun agenda(from: String, to: String): List<AgendaItem> = lib.agenda(from, to).map { it.toApp() }

    override fun newChecklist(parent: String, title: String): LibraryItem = lib.newChecklist(parent, title).toApp()

    override fun checklistToggle(path: String, line: Int) = lib.checklistToggle(path, line.u())

    override fun slides(notePath: String, text: String): SlideDeck = lib.slides(notePath, text).toApp()

    override fun quickCapture(kind: String, via: String): LibraryItem = lib.quickCapture(kind, via).toApp()

    override fun systemSearchLibraryId(): String = lib.id()

    override fun systemSearchItems(): List<SystemSearchEntry> =
        lib.systemSearchItems().map { SystemSearchEntry(it.id, it.path, it.title, it.notebook, it.modifiedMs) }

    override fun systemSearchOn(): Boolean = lib.systemSearchOn()

    override fun setSystemSearchOn(on: Boolean) = lib.setSystemSearchOn(on)

    override fun assistantNewNote(text: String, appLocked: Boolean, capturesWhileLocked: Boolean): LibraryItem =
        lib.assistantNewNote(text, appLocked, capturesWhileLocked).toApp()

    override fun assistantAddToNote(path: String, text: String, appLocked: Boolean, capturesWhileLocked: Boolean) =
        lib.assistantAddToNote(path, text, appLocked, capturesWhileLocked)

    override fun assistantAddTask(text: String, due: String?, appLocked: Boolean, capturesWhileLocked: Boolean): String =
        lib.assistantAddTask(text, due, appLocked, capturesWhileLocked)

    override fun inkBlockRefs(notePath: String, text: String): List<InkBlockRef> =
        lib.inkBlockRefs(notePath, text).map { InkBlockRef(it.start.toInt(), it.end.toInt(), it.svgPath, it.inkjPath, it.editable) }
}

private fun Int.u(): UInt = coerceAtLeast(0).toUInt()

private fun FfiMdBlock.toApp() = MdBlock(
    start = start.toInt(),
    end = end.toInt(),
    contentStart = contentStart.toInt(),
    contentEnd = contentEnd.toInt(),
    kind = kind.toApp(),
    info = info,
    title = title,
    fold = fold.toInt(),
    color = color,
    depth = depth.toInt(),
    columns = columns.map { MdColumn(it.start.toInt(), it.end.toInt(), it.width) },
)

private fun FfiMdBlockKind.toApp(): MdBlockKind = when (this) {
    FfiMdBlockKind.MATH -> MdBlockKind.Math
    FfiMdBlockKind.MERMAID -> MdBlockKind.Mermaid
    FfiMdBlockKind.CODE -> MdBlockKind.Code
    FfiMdBlockKind.CALLOUT -> MdBlockKind.Callout
    FfiMdBlockKind.COLUMNS -> MdBlockKind.Columns
    FfiMdBlockKind.DIV -> MdBlockKind.Div
    FfiMdBlockKind.BASE -> MdBlockKind.Base
    FfiMdBlockKind.DATAVIEW -> MdBlockKind.Dataview
    FfiMdBlockKind.INK_BLOCK -> MdBlockKind.InkBlock
}

private fun FfiTxtSpan.toApp() = TxtSpan(start.toInt(), end.toInt(), kind, level.toInt())

private fun FfiItemKind.toApp(): ItemKind = when (this) {
    FfiItemKind.FOLDER -> ItemKind.Folder
    FfiItemKind.NOTEBOOK -> ItemKind.Notebook
    FfiItemKind.NOTE -> ItemKind.Note
    FfiItemKind.FILE -> ItemKind.File
}

private fun FfiLibraryItem.toApp() = LibraryItem(
    path = path,
    name = name,
    kind = kind.toApp(),
    parent = parent,
    modifiedMs = modifiedMs,
    createdMs = createdMs,
    size = size.toLong(),
    childCount = childCount.toInt(),
    notebookId = notebookId,
)

private fun TemplateContext.toFfi() = FfiTemplateContext(
    title = title,
    folder = folder,
    nowMs = nowMs,
    lang = lang,
    clipboard = clipboard,
    answers = answers,
)

private fun FfiTemplateResult.toApp() = TemplateResult(
    text = text,
    cursor = cursor?.toInt(),
    prompts = prompts.map { TemplatePrompt(it.key, it.question, it.options) },
    warning = warning,
)

private fun FfiBaseResult.toApp() = BaseResult(
    views = views.map { BaseView(it.name, it.kind, it.groupBy) },
    columns = columns,
    titles = titles,
    rows = rows.map { BaseRow(it.path, it.cells, it.group, it.cover) },
    groups = groups,
    unsupported = unsupported,
    readOnly = readOnly,
)

private fun TaskFilter.toFfi() = FfiTaskFilter(
    folders = folders,
    tags = tags,
    projects = projects,
    contexts = contexts,
    priorities = ByteArray(priorities.size) { priorities[it].toByte() },
    includeDone = includeDone,
    query = query,
)

private fun TaskFields.toFfi() = FfiTaskFields(
    due = due,
    scheduled = scheduled,
    start = start,
    recurrence = recurrence,
    reminder = reminder,
    priority = priority.coerceIn(0, 5).toUByte(),
)

private fun FfiTaskItem.toApp() = TaskItem(
    id = id,
    path = path,
    source = source,
    line = line.toInt(),
    pageId = pageId,
    text = text,
    stepsDone = stepsDone.toInt(),
    stepsTotal = stepsTotal.toInt(),
    done = done,
    due = due,
    scheduled = scheduled,
    start = start,
    doneDate = doneDate,
    recurrence = recurrence,
    reminder = reminder,
    priority = priority.toInt(),
    tags = tags,
    projects = projects,
    contexts = contexts,
    objectId = objectId,
)

private fun FfiReminder.toApp() = Reminder(id, taskId, title, body, path, line.toInt(), fireAtMs)

private fun FfiCalendarDay.toApp() = CalendarDay(
    date = date,
    week = week,
    weekday = weekday,
    line = line.toInt(),
    items = items.map { CalendarItem(it.text, it.start, it.end, it.place, it.projects, it.tags) },
    hijri = hijri,
)

private fun FfiAgendaItem.toApp() = AgendaItem(date, start, end, title, source, path, line.toInt())

private fun FfiSlideDeck.toApp() = SlideDeck(aspect, theme, rtl, slides.map { Slide(it.start.toInt(), it.end.toInt(), it.html, it.notes) })
