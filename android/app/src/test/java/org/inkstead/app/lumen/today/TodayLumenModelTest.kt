// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.today

import org.inkstead.app.knowledge.TaskItem
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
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
}
