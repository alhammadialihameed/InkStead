// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import android.content.Context
import android.content.res.Resources
import org.inkstead.app.R
import org.inkstead.app.knowledge.TaskItem
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

/** How a task reads in the lists of flow 9. */
object TaskDisplay {
    private val wikilink = Regex("\\[\\[([^\\]|]+)(?:\\|([^\\]]+))?]]")
    private val mdLink = Regex("\\[([^\\]]+)]\\([^)]*\\)")
    private val tag = Regex("(^|\\s)#[\\p{L}\\p{N}_/-]+")

    /**
     * The words of a task as Main shows them: links read as their text ("Lab 3: springs", not
     * `[[Lab 3: springs]]`) and the tags left out, since the tag menu and the note carry them.
     */
    fun text(task: TaskItem): String {
        if (task.source == "notebook") return task.text
        if (task.source == "todotxt") {
            // Projects and contexts follow the text in their colors ([extras]).
            return task.text.split(' ').filter { w -> !(w.length > 1 && (w[0] == '+' || w[0] == '@')) }.joinToString(" ").trim().ifEmpty { task.text }
        }
        val plain = task.text
            .replace(wikilink) { m -> m.groupValues[2].ifEmpty { m.groupValues[1] } }
            .replace(mdLink) { m -> m.groupValues[1] }
        val untagged = plain.replace(tag, " ").replace(Regex("\\s{2,}"), " ").trim()
        return untagged.ifEmpty { plain }
    }

    /** todo.txt projects and contexts, shown after the text: "+Arabic", "@store". */
    fun extras(task: TaskItem): List<String> = task.projects.map { "+$it" } + task.contexts.map { "@$it" }

    /** Line [line] (from 0) for people: from 1. */
    fun lineNumber(line: Int): Int = line + 1

    /** The note or file a task lives in, without its extension. */
    fun fileName(path: String): String =
        path.substringAfterLast('/').removeSuffix(".md").removeSuffix(".inkstead").removeSuffix(".ink")

    /** The folder a task lives in, "" at the root. */
    fun folderName(path: String): String = path.substringBeforeLast('/', "").substringAfterLast('/')

    private fun locale(): Locale = Locale.getDefault()

    private fun skeleton(date: LocalDate, pattern: String, language: Locale = locale()): String {
        val ms = date.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
        return android.icu.text.DateFormat.getInstanceForSkeleton(pattern, language).format(java.util.Date(ms))
    }

    /** "Fri, Oct 23" in the reader's language. */
    fun weekdayMonthDay(date: LocalDate): String = skeleton(date, "EEEMMMd")

    /** "Fri" in the reader's language. */
    fun weekday(date: LocalDate): String = skeleton(date, "EEE")

    /** "Tuesday" in the reader's language. */
    fun weekdayLong(date: LocalDate): String = skeleton(date, "EEEE")

    /** "Sun 25": the short weekday, then the day (ICU's own order puts the day first in English). */
    fun weekdayDay(date: LocalDate): String = weekday(date) + " " + java.text.NumberFormat.getIntegerInstance(locale()).format(date.dayOfMonth)

    /** "October 2026". */
    fun monthYear(date: LocalDate): String = skeleton(date, "MMMMy")

    /** The date of a task as flow 9 writes it: Today, Tomorrow, or "Fri, Oct 23". */
    fun due(context: Context, date: LocalDate, today: LocalDate = LocalDate.now()): String =
        due(context.resources, date, today)

    // A sheet has its own window context. Resolve dates with the same resources as its labels.
    fun due(resources: Resources, date: LocalDate, today: LocalDate): String =
        TaskDates.dueLabel(date, today, resources.getString(R.string.kb_today), resources.getString(R.string.kb_tomorrow)) {
            skeleton(it, "EEEMMMd", resources.configuration.locales[0])
        }

    /** What a Later choice is called once picked: "16:10", "17:00", "tomorrow, 9:00". */
    fun laterLabel(context: Context, later: TaskDates.Later): String {
        val at = TaskDates.laterTime(java.time.LocalDateTime.now(), later)
        return if (later == TaskDates.Later.Tomorrow9) context.getString(R.string.kb_tomorrow_9_lower) else TaskDates.clock(at.toLocalTime())
    }
}
