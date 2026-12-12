// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen

import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale
import org.inkstead.app.knowledge.StubKnowledge
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.ScopedSearchHit
import org.inkstead.app.lumen.search.MediaFilter
import org.inkstead.app.lumen.tasks.quickTask
import org.inkstead.app.lumen.today.dailySuffix
import org.inkstead.app.lumen.today.weekOf
import org.inkstead.app.search.HitSource
import org.inkstead.app.search.SourceHit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class DailyFixTest {
    private val today = LocalDate.of(2026, 12, 31)
    private val now = today.atTime(12, 0).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
    private fun draft(text: String, language: String = "en") =
        quickTask(text, today.toString(), today.toString(), language, now, StubKnowledge)

    @Test fun boardTaskKeepsEveryWordAndAddsOneDueDate() {
        for ((language, day) in listOf("en" to "tomorrow", "nl" to "morgen", "ar" to "غدا")) {
            val text = "Call Sara $day 9:00 ! +Physics @lab #review"
            val task = draft(text, language)
            assertFalse(task.conflict)
            assertEquals("(A) $text due:2027-01-01 rem:2027-01-01T09:00", task.line)
            assertEquals(listOf("+Physics", "@lab", "#review"), task.tags)
            assertEquals(1, task.priority)
        }
    }

    @Test fun plainTextKeepsTodayAndExplicitFieldsAreNeverDuplicated() {
        assertEquals("Collect lab notes due:$today", draft("Collect lab notes").line)
        val explicit = "(B) Read +Tomorrow due:2027-01-03"
        assertEquals(explicit, draft(explicit).line)
        assertFalse(draft(explicit).conflict)
        assertTrue(draft("Call tomorrow due:$today").conflict)
        assertTrue(draft("Call due:$today due:2027-01-02").conflict)
        assertTrue(draft("Call due:bad").conflict)
        assertTrue(draft("Call today tomorrow").conflict)
        assertTrue(draft("Call\nSend").conflict)
    }

    @Test fun aWeekCrossesTheYearBoundaryAndKeepsTheLocaleStart() {
        assertEquals(LocalDate.of(2026, 12, 27), weekOf(today, Locale.US).first())
        assertEquals(LocalDate.of(2027, 1, 3), weekOf(today, Locale.UK).last())
        assertEquals(7, weekOf(today, Locale.forLanguageTag("ar")).distinct().size)
    }

    @Test fun appendPreservesTheTemplateAndLineEndings() {
        assertEquals("Line\n", dailySuffix("", "Line"))
        assertEquals("\nLine\n", dailySuffix("# Day", "Line"))
        assertEquals("Line\r\n", dailySuffix("# Day\r\n", "Line"))
    }

    @Test fun audioCountsStayInTheirOwnLibrary() {
        val notebook = ScopedSearchHit("id", "Library", "/lib", true, true,
            SourceHit("Class.ink", "Class", ItemKind.Notebook, HitSource.Title, ""))
        val paths = mapOf("/lib" to setOf("Class.ink"))
        assertTrue(MediaFilter.HasAudio.matches(notebook, paths))
        assertFalse(MediaFilter.HasAudio.matches(notebook.copy(libraryPath = "/other", isCurrentLibrary = false), paths))
        assertTrue(MediaFilter.Recording.matches(notebook, paths))
        assertFalse(MediaFilter.Recording.matches(notebook.copy(hit = notebook.hit.copy(source = HitSource.Handwriting)), paths))
        assertTrue(MediaFilter.Recording.matches(notebook.copy(hit = notebook.hit.copy(source = HitSource.Transcript)), paths))
        val pdf = notebook.copy(hit = notebook.hit.copy(kind = ItemKind.File, path = "Notes.PDF"))
        assertTrue(MediaFilter.Pdf.matches(pdf, paths))
        assertFalse(MediaFilter.HasAudio.matches(pdf, paths))
        assertTrue(MediaFilter.Recording.matches(pdf.copy(hit = pdf.hit.copy(path = "Notes.m4a")), paths))
    }
}
