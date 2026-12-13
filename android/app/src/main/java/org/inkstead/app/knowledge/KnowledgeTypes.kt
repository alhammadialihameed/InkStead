// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

/*
 * The app's own copy of the M6 types in the core API (rich blocks, templates, daily notes, bases,
 * tasks, todo.txt, calendar.txt, slides, quick capture). As with LibraryTypes, the UI only uses
 * these, so it compiles and runs with or without the generated bindings; NativeKnowledge maps
 * them one to one. Offsets are UTF-16 code units, dates are "YYYY-MM-DD", times "HH:MM".
 *
 * No Android imports, so the logic around them is tested on the JVM.
 */

/** [Properties] is the app's own: the front matter the live view draws as the note's chip line. */
enum class MdBlockKind { Math, Mermaid, Code, Callout, Columns, Div, Base, Dataview, InkBlock, Properties, Table }

/** A half-open range in a note's text. */
data class MdRange(val start: Int, val end: Int)

enum class MdAlignment { Unspecified, Left, Center, Right }

data class MdTableRow(val start: Int, val end: Int, val header: Boolean, val cells: List<MdRange>)

/** A table the core found: the header first, then the data rows; the line of dashes is in the range but is not a row. */
data class MdTable(val start: Int, val end: Int, val alignments: List<MdAlignment>, val rows: List<MdTableRow>)

/** Where a presentation starts a new slide, as the note's `slides` property has it. */
enum class SlideSplit(val value: String) { Breaks("breaks"), HeadingOne("h1"), HeadingTwo("h2"), Scroll("scroll") }

/** The choice that holds for a note, and how many slides each choice gives. */
data class SlideSplitInfo(val selected: SlideSplit, val counts: Map<SlideSplit, Int>)

/** One column of a Pandoc columns div. [width] is a fraction of the row, 0 when not given. */
data class MdColumn(val start: Int, val end: Int, val width: Float)

/**
 * A block the editor draws as a whole: its full source range, the range of its content, and
 * what it is. [info] is the fence language, the callout type, or the div class; [fold] is -1 for
 * a callout folded closed, 1 for one open, 0 for one that does not fold. [depth] counts nesting
 * among blocks from 1, as the core does (a callout inside a callout is 2).
 */
data class MdBlock(
    val start: Int,
    val end: Int,
    val contentStart: Int,
    val contentEnd: Int,
    val kind: MdBlockKind,
    val info: String = "",
    val title: String = "",
    val fold: Int = 0,
    val color: String? = null,
    val depth: Int = 1,
    val columns: List<MdColumn> = emptyList(),
)

/** A highlighted range in a code block; [color] is "#RRGGBB". */
data class CodeSpan(val start: Int, val end: Int, val color: String, val bold: Boolean = false, val italic: Boolean = false)

/** A callout type with its aliases. [icon] is a Material Symbol name, [color] "#RRGGBB" or "r, g, b". */
data class CalloutType(val name: String, val aliases: List<String>, val icon: String, val color: String)

data class TemplatePrompt(val key: String, val question: String, val options: List<String>)

data class TemplateContext(
    val title: String,
    val folder: String,
    val nowMs: Long,
    val lang: String,
    val clipboard: String = "",
    val answers: Map<String, String> = emptyMap(),
)

/**
 * The expanded text. When [prompts] is not empty the template asks something first: the app asks
 * the user and calls again with the answers in [TemplateContext.answers].
 */
data class TemplateResult(
    val text: String,
    val cursor: Int? = null,
    val prompts: List<TemplatePrompt> = emptyList(),
    val warning: String? = null,
)

/** [kind] is "table", "kanban", "list" or "cards". */
data class BaseView(val name: String, val kind: String, val groupBy: String? = null)

data class BaseRow(val path: String, val cells: List<String>, val group: String = "", val cover: String? = null)

data class BaseResult(
    val views: List<BaseView>,
    /** Property keys, such as "file.name" or "status"; [titles] are their display names. */
    val columns: List<String>,
    val titles: List<String>,
    val rows: List<BaseRow>,
    val groups: List<String> = emptyList(),
    /** The notice for an expression the core does not support; there are no rows then. */
    val unsupported: String? = null,
    val readOnly: Boolean = false,
)

/** [source] is "markdown", "todotxt" or "notebook"; [priority] 0 is none, 1 highest to 5 lowest. */
data class TaskItem(
    val id: String,
    val path: String,
    val source: String,
    val line: Int,
    val pageId: String? = null,
    val text: String,
    val done: Boolean = false,
    val due: String? = null,
    val scheduled: String? = null,
    val start: String? = null,
    val doneDate: String? = null,
    val recurrence: String? = null,
    /** "YYYY-MM-DD HH:MM", optionally followed by a zone such as "Europe/Amsterdam". */
    val reminder: String? = null,
    val priority: Int = 0,
    val tags: List<String> = emptyList(),
    val projects: List<String> = emptyList(),
    val contexts: List<String> = emptyList(),
    /** For notebook checkboxes: the checkbox object on page [pageId]. */
    val objectId: String? = null,
    val stepsDone: Int = 0,
    val stepsTotal: Int = 0,
)

data class TaskFilter(
    val folders: List<String> = emptyList(),
    val tags: List<String> = emptyList(),
    val projects: List<String> = emptyList(),
    val contexts: List<String> = emptyList(),
    val priorities: List<Int> = emptyList(),
    val includeDone: Boolean = false,
    val query: String = "",
)

data class TaskFields(
    val due: String? = null,
    val scheduled: String? = null,
    val start: String? = null,
    val recurrence: String? = null,
    val reminder: String? = null,
    val priority: Int = 0,
)

/** A date found in typed text, [start] to [end] in UTF-16 units. [recurrence] is in English, "every week". */
data class NaturalDate(val start: Int, val end: Int, val date: String, val time: String? = null, val recurrence: String? = null)

data class Reminder(
    val id: String,
    val taskId: String,
    val title: String,
    val body: String,
    val path: String,
    val line: Int,
    val fireAtMs: Long,
)

/**
 * A highlighted range in todo.txt or calendar.txt. [kind] is one of priority, project, context,
 * keyvalue, date, due, overdue, done, time, place, tag, today, weekend, past, week; [level] is the
 * priority (1 for A) or 0.
 */
data class TxtSpan(val start: Int, val end: Int, val kind: String, val level: Int = 0)

data class CalendarItem(
    val text: String,
    val start: String? = null,
    val end: String? = null,
    val place: String? = null,
    val projects: List<String> = emptyList(),
    val tags: List<String> = emptyList(),
)

/** One line of calendar.txt. [line] counts from 0; [hijri] only when that setting is on. */
data class CalendarDay(
    val date: String,
    val week: String,
    val weekday: String,
    val line: Int,
    val items: List<CalendarItem>,
    val hijri: String? = null,
)

data class AgendaItem(
    val date: String,
    val start: String? = null,
    val end: String? = null,
    val title: String,
    val source: String,
    val path: String,
    val line: Int,
)

/** One slide: its source range, the rendered body HTML (no wrapper) and the speaker notes. */
data class Slide(val start: Int, val end: Int, val html: String, val notes: String)

/** [aspect] is "16:9", "4:3" or "16:10"; [theme] "default", "dark" or "contrast". */
data class SlideDeck(val aspect: String, val theme: String, val rtl: Boolean, val slides: List<Slide>)

/** An embed that is a handwriting block (MD-18): the SVG has an `.inkj` next to it. */
data class InkBlockRef(val start: Int, val end: Int, val svgPath: String, val inkjPath: String, val editable: Boolean)

data class TaskStep(val id: String, val text: String, val done: Boolean)
data class TaskSteps(val revision: String, val steps: List<TaskStep>)

sealed interface StepEdit {
    data class Add(val text: String) : StepEdit
    data class Rename(val id: String, val text: String) : StepEdit
    data class SetDone(val id: String, val done: Boolean) : StepEdit
    data class Remove(val id: String) : StepEdit
}
