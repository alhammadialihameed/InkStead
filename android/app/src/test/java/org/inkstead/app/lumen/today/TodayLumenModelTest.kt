// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import androidx.compose.ui.graphics.Color
import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.ReadingPlace
import org.inkstead.app.library.SyncState
import org.inkstead.app.library.SyncStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The rules of the Lumen Today place: the hero, its glow, the struck tasks and the empty state. */
class TodayLumenModelTest {
    private fun item(path: String, kind: ItemKind = ItemKind.Note, encrypted: Boolean = false) =
        LibraryItem(path, path.substringAfterLast('/'), kind, "", 0, 0, 0, encrypted = encrypted)

    private fun task(id: String, done: Boolean = false) = TaskItem(id = id, path = "Tasks.md", source = "note", line = 1, text = id, done = done)

    private fun status(state: SyncState, pending: Int = 0) = SyncStatus(state, null, pending, 0, 1, null)

    @Test
    fun theHeroIsTheLastOpenedItemThatIsNotAFolderOrLocked() {
        assertNull(TodayLumenModel.hero(emptyList()))
        val hero = TodayLumenModel.hero(listOf(item("A", ItemKind.Folder), item("B.md", encrypted = true), item("C.inkj", ItemKind.Notebook)))
        assertEquals("C.inkj", hero?.path)
    }

    @Test
    fun theGlowBreathesOnlyWhileTheLibrarySyncs() {
        assertTrue(TodayLumenModel.live(status(SyncState.Connecting)))
        assertTrue(TodayLumenModel.live(status(SyncState.Online, pending = 2)))
        assertFalse(TodayLumenModel.live(status(SyncState.Online)))
        assertFalse(TodayLumenModel.live(status(SyncState.Off)))
        assertFalse(TodayLumenModel.live(status(SyncState.Offline, pending = 3)))
        assertFalse(TodayLumenModel.live(status(SyncState.Error, pending = 1)))
    }

    @Test
    fun aTickedTaskKeepsItsPlaceStruckUntilItsUndoRunsOut() {
        val before = listOf(task("a"), task("b"), task("c"))
        // The reload after ticking b no longer returns it: it stays second, done.
        val after = TodayLumenModel.merge(listOf(task("a"), task("c")), before, setOf("b"))
        assertEquals(listOf("a", "b", "c"), after.map { it.id })
        assertTrue(after[1].done)
        assertEquals(2, TodayLumenModel.openCount(after, setOf("b")))
        // Once nothing is struck the reload is shown as it is.
        assertEquals(listOf("a", "c"), TodayLumenModel.merge(listOf(task("a"), task("c")), after, emptySet()).map { it.id })
    }

    @Test
    fun aStruckTaskTheReloadStillReturnsShowsDone() {
        val after = TodayLumenModel.merge(listOf(task("a")), listOf(task("a")), setOf("a"))
        assertTrue(after.single().done)
        assertEquals(0, TodayLumenModel.openCount(after, setOf("a")))
    }

    @Test
    fun todayIsEmptyOnlyWithNothingToContinueNoteTaskOrAgenda() {
        assertTrue(TodayLumenModel.empty(null, false, emptyList(), 0))
        assertFalse(TodayLumenModel.empty(item("A.md"), false, emptyList(), 0))
        assertFalse(TodayLumenModel.empty(null, true, emptyList(), 0))
        assertFalse(TodayLumenModel.empty(null, false, listOf(task("a")), 0))
        assertFalse(TodayLumenModel.empty(null, false, emptyList(), 1))
    }

    @Test
    fun anAgendaTitleLeavesItsTimeToTheTimeColumn() {
        assertEquals("Lecture 14 @B12", TodayLumenModel.agendaTitle("9:00-10:30 Lecture 14 @B12", hasTime = true))
        assertEquals("Thesis writing", TodayLumenModel.agendaTitle("14-16 Thesis writing", hasTime = true))
        assertEquals("Dentist", TodayLumenModel.agendaTitle("10:00 Dentist", hasTime = true))
        // Without a time nothing is cut, and a title that is only a time stays.
        assertEquals("3 books to return", TodayLumenModel.agendaTitle("3 books to return", hasTime = false))
        assertEquals("10:00 ", TodayLumenModel.agendaTitle("10:00 ", hasTime = true))
    }

    @Test
    fun anAgendaTimeIsOneLeftToRightRunWithStartBeforeEnd() {
        // In an Arabic row the range must read 09:00–10:30, not 10:30–09:00: the isolate keeps it one LTR run.
        assertEquals("\u206609:00–10:30\u2069", TodayLumenModel.timeRange("09:00", "10:30"))
        assertEquals("\u206614:00\u2069", TodayLumenModel.timeRange("14:00", null))
        assertEquals(null, TodayLumenModel.timeRange(null, null))
        assertEquals("\u206616:00–17:00\u2069", TodayLumenModel.ltr("16:00–17:00"))
    }

    @Test
    fun theIsolatedRangeKeepsItsOrderInsideRightToLeftText() {
        val row = "\u0645\u062D\u0627\u0636\u0631\u0629 " + TodayLumenModel.timeRange("09:00", "10:30")
        val bidi = java.text.Bidi(row, java.text.Bidi.DIRECTION_RIGHT_TO_LEFT)
        // Without the isolate the dash between two numbers takes the row's right-to-left level, and the two times swap
        // places on screen. Inside it the dash is left-to-right like the digits, so start stays before end.
        val dash = row.indexOf('–')
        assertEquals(0, bidi.getLevelAt(dash) % 2)
        assertEquals(0, bidi.getLevelAt(row.indexOf("09:00")) % 2)
        val bare = java.text.Bidi("\u0645 09:00–10:30", java.text.Bidi.DIRECTION_RIGHT_TO_LEFT)
        assertEquals(1, bare.getLevelAt(7) % 2)
    }

    @Test
    fun todayLumenSplitsDayIndependentReadsAndIsolatedRetries() {
        val source = java.io.File("src/main/java/org/inkstead/app/lumen/today/TodayLumen.kt").readText()
        val body = source.substringAfter("fun TodayLumen(").substringBefore("LumenCanvas(")
        val recentCall = body.substringAfter("val recentRead = repository.overview(").substringBefore(")")
        val weekCall = body.substringAfter("val weekMarkedRead = repository.overview(").substringBefore(")")
        val dayCall = body.substringAfter("val dayRead = repository.overview(").substringBefore(")")
        assertFalse("recentRead must not depend on day", recentCall.contains("day"))
        assertFalse("weekMarkedRead must not depend on day", weekCall.contains("day"))
        assertTrue("weekMarkedRead must key on week", weekCall.contains("week"))
        assertFalse("dayRead must not re-read on individual retries",
            listOf("noteRetry", "recentRetry", "taskRetry", "agendaRetry").any { dayCall.contains(it) })
        assertTrue(body.contains("val retriedSummary = if (noteRetry > 0)"))
        assertTrue(body.contains("val retriedTasks = if (taskRetry > 0)"))
        assertTrue(body.contains("val retriedAgenda = if (agendaRetry > 0)"))
    }

    @Test
    fun heroDisplayTitleStripsKnownExtensionsButKeepsDotsInName() {
        assertEquals("Kinetic theory", TodayLumenModel.displayTitle(item("Physics 201/Kinetic theory.pdf")))
        assertEquals("Ch. 3 — Kinetic theory", TodayLumenModel.displayTitle(item("Physics 201/Ch. 3 — Kinetic theory.pdf")))
        assertEquals("The Overstory", TodayLumenModel.displayTitle(item("Books/The Overstory.epub")))
        assertEquals("Ch. 3 — Kinetic theory", TodayLumenModel.displayTitle(item("Ch. 3 — Kinetic theory")))
    }

    @Test
    fun heroPercentReadUsesFractionOrPageRatio() {
        assertNull(TodayLumenModel.percentRead(null))
        assertEquals(32, TodayLumenModel.percentRead(ReadingPlace(page = 11, total = 38, fraction = 0.32)))
        assertEquals(32, TodayLumenModel.percentRead(ReadingPlace(page = 11, total = 38, fraction = null)))
        assertNull(TodayLumenModel.percentRead(ReadingPlace(page = 0, total = 0, fraction = null)))
    }

    @Test
    fun todoTxtTasksStripRawProjectTokensAndShowFilenameNotBareTodo() {
        val t = TaskItem(
            id = "t1",
            path = "todo.txt",
            source = "todotxt",
            line = 1,
            text = "Problem set 6, questions 1–4 +Physics",
            projects = listOf("Physics"),
        )
        assertEquals("Problem set 6, questions 1–4", TodayLumenModel.taskTitle(t))
        assertEquals("Physics · todo.txt", TodayLumenModel.taskSubtitle(t))
        assertEquals("Physics", TodayLumenModel.taskFolderKey(t))

        val md = TaskItem(
            id = "t2",
            path = "Thesis/Lab meeting 3 Dec.md",
            source = "markdown",
            line = 4,
            text = "Review [[Waves]] notes",
        )
        assertEquals("Review Waves notes", TodayLumenModel.taskTitle(md))
        assertEquals("Thesis · Lab meeting 3 Dec", TodayLumenModel.taskSubtitle(md))
        assertEquals("Thesis", TodayLumenModel.taskFolderKey(md))
    }

    @Test
    fun agendaDetailsSeparatesTitleLocationAndProjects() {
        val d = TodayLumenModel.agendaDetails("09:00-10:30 Lecture 14 · Thermodynamics @Room_B12 +Physics", hasTime = true)
        assertEquals("Lecture 14 · Thermodynamics", d.title)
        assertEquals("Room B12", d.place)
        assertEquals(listOf("Physics"), d.projects)

        val plain = TodayLumenModel.agendaDetails("16:30-17:00 Office hours", hasTime = true)
        assertEquals("Office hours", plain.title)
        assertNull(plain.place)
        assertEquals(emptyList<String>(), plain.projects)
    }

    @Test
    fun resolveFolderColorMatchesExactAndPrefixFolderNames() {
        val colors = mapOf("physics 201" to Color.Red, "thesis" to Color.Blue)
        assertEquals(Color.Blue, resolveFolderColor("Thesis", colors))
        assertEquals(Color.Red, resolveFolderColor("Physics", colors))
        assertNull(resolveFolderColor("Unknown", colors))
    }

    @Test
    fun aDismissedHeroHidesOnlyThatPath() {
        val a = item("Physics/Waves.pdf")
        val b = item("Thesis/Outline.md")
        assertNull(TodayLumenModel.shownHero(a, a.path))
        assertEquals(b, TodayLumenModel.shownHero(b, a.path))
        assertEquals(a, TodayLumenModel.shownHero(a, null))
        // The next item to continue after A was dismissed is shown.
        assertEquals(b, TodayLumenModel.shownHero(TodayLumenModel.hero(listOf(b, a)), a.path))
    }
}
