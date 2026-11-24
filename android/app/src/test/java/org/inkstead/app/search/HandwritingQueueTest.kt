// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.StubLibrary
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The background queue that reads handwriting for search (flow 5): the order it reads notebooks
 * in, when it waits, the notebooks it leaves alone and how an edit reaches it.
 */
class HandwritingQueueTest {
    private fun book(path: String, modified: Long, closed: Boolean = false) = QueueNotebook(path, "b-$path", modified, closed)

    @After
    fun forgetEdits() {
        HandwritingQueueEdits.listener = null
    }

    // Politeness: the reading never competes with the person, and goes slowly on battery.

    @Test
    fun theQueueWaitsWhileTheScreenIsTouched() {
        val now = 100_000L
        // Scrolling, zooming or tapping just now: it waits; a moment later it goes on.
        assertEquals(QueuePause.Touching, HandwritingQueueRules.pause(QueueConditions(lastTouchMs = now - 500, nowMs = now)))
        assertNull(HandwritingQueueRules.pause(QueueConditions(lastTouchMs = now - HandwritingQueueRules.TOUCH_PAUSE_MS, nowMs = now)))
        assertFalse(HandwritingQueueRules.lasts(QueuePause.Touching))
    }

    @Test
    fun aBigBacklogOnBatteryWaitsForTheChargerOrAQuietMoment() {
        val now = 1_000_000L
        val big = HandwritingQueueRules.BIG_BACKLOG + 1
        val active = now - 10_000
        // Many pages, on battery, someone using the app: it waits.
        assertEquals(
            QueuePause.WaitsForCharger,
            HandwritingQueueRules.pause(QueueConditions(backlog = big, charging = false, lastTouchMs = active, nowMs = now)),
        )
        assertTrue(HandwritingQueueRules.lasts(QueuePause.WaitsForCharger))
        // On the charger, after a quiet while, or with only a few pages: it reads.
        assertNull(HandwritingQueueRules.pause(QueueConditions(backlog = big, charging = true, lastTouchMs = active, nowMs = now)))
        assertNull(
            HandwritingQueueRules.pause(
                QueueConditions(backlog = big, charging = false, lastTouchMs = now - HandwritingQueueRules.IDLE_MS, nowMs = now),
            ),
        )
        assertNull(
            HandwritingQueueRules.pause(
                QueueConditions(backlog = HandwritingQueueRules.BIG_BACKLOG, charging = false, lastTouchMs = active, nowMs = now),
            ),
        )
    }

    @Test
    fun afterEachPageTheQueueRestsLongerOnBattery() {
        // At most half of one core on the charger, a quarter on battery.
        assertEquals(800L, HandwritingQueueRules.rest(workMs = 800, charging = true))
        assertEquals(2_400L, HandwritingQueueRules.rest(workMs = 800, charging = false))
        // A quick page still leaves a breath; a slow one never stops the queue for long.
        assertEquals(HandwritingQueueRules.MIN_REST_MS, HandwritingQueueRules.rest(workMs = 5, charging = true))
        assertEquals(HandwritingQueueRules.MAX_REST_MS, HandwritingQueueRules.rest(workMs = 60_000, charging = false))
    }

    // Order

    @Test
    fun openNotebooksComeFirstThenTheMostRecentlyEdited() {
        val all = listOf(book("Old.ink", 10), book("New.ink", 30), book("Open.ink", 5), book("Middle.ink", 20))
        assertEquals(
            listOf("Open.ink", "New.ink", "Middle.ink", "Old.ink"),
            HandwritingQueueRules.order(all, open = listOf("Open.ink")).map { it.path },
        )
        // Several open: in the order given (front tab first); an open path that is not a
        // notebook of the library is ignored.
        assertEquals(
            listOf("Old.ink", "Open.ink", "New.ink", "Middle.ink"),
            HandwritingQueueRules.order(all, open = listOf("Gone.ink", "Old.ink", "Open.ink")).map { it.path },
        )
        // Same time: by path, so the order does not jump between scans.
        assertEquals(listOf("A.ink", "B.ink"), HandwritingQueueRules.order(listOf(book("B.ink", 1), book("A.ink", 1)), emptyList()).map { it.path })
    }

    @Test
    fun lockedAndEncryptedNotebooksAreLeftOut() {
        val all = listOf(book("Diary.ink", 50, closed = true), book("Physics.ink", 10), book("Secret.ink", 40, closed = true))
        assertEquals(listOf("Physics.ink"), HandwritingQueueRules.order(all, open = listOf("Diary.ink")).map { it.path })
        assertEquals(listOf("Diary.ink", "Secret.ink"), HandwritingQueueRules.closed(all).map { it.path })
        // An edit in a locked notebook (open after unlocking) does not queue it.
        val queue = listOf(book("Physics.ink", 10))
        assertEquals(queue, HandwritingQueueRules.requeue(book("Diary.ink", 60, closed = true), queue))
    }

    @Test
    fun anEditedNotebookGoesBackToTheFrontOnce() {
        val queue = listOf(book("A.ink", 3), book("B.ink", 2), book("C.ink", 1))
        assertEquals(listOf("C.ink", "A.ink", "B.ink"), HandwritingQueueRules.requeue(book("C.ink", 9), queue).map { it.path })
        // Read already (no longer queued): it comes back.
        assertEquals(listOf("D.ink", "A.ink", "B.ink", "C.ink"), HandwritingQueueRules.requeue(book("D.ink", 9), queue).map { it.path })
    }

    @Test
    fun thePageOnScreenInAnEditorIsReadLast() {
        assertEquals(listOf("p2", "p3", "p1"), HandwritingQueueRules.pages(listOf("p1", "p2", "p3"), shown = setOf("p1")))
        assertEquals(listOf("p1", "p2"), HandwritingQueueRules.pages(listOf("p1", "p2"), shown = emptySet()))
    }

    // Pausing

    @Test
    fun itWaitsWhileThePersonWritesAndGoesOnFiveSecondsLater() {
        val now = 100_000L
        assertEquals(QueuePause.Writing, HandwritingQueueRules.pause(QueueConditions(lastEditMs = now - 1_000, nowMs = now)))
        assertEquals(QueuePause.Writing, HandwritingQueueRules.pause(QueueConditions(lastEditMs = now - 4_900, nowMs = now)))
        assertNull(HandwritingQueueRules.pause(QueueConditions(lastEditMs = now - 5_000, nowMs = now)))
        assertNull(HandwritingQueueRules.pause(QueueConditions(nowMs = now)))
    }

    @Test
    fun itWaitsWhileRecordingInBatterySaverWhenHotAndOffScreen() {
        assertEquals(QueuePause.Recording, HandwritingQueueRules.pause(QueueConditions(recording = true)))
        assertEquals(QueuePause.BatterySaver, HandwritingQueueRules.pause(QueueConditions(batterySaver = true)))
        // PowerManager.THERMAL_STATUS_SEVERE (3) and worse; moderate (2) goes on.
        assertEquals(QueuePause.Hot, HandwritingQueueRules.pause(QueueConditions(thermalStatus = 3)))
        assertEquals(QueuePause.Hot, HandwritingQueueRules.pause(QueueConditions(thermalStatus = 6)))
        assertNull(HandwritingQueueRules.pause(QueueConditions(thermalStatus = 2)))
        // Off screen comes first: nothing runs there, whatever else is true.
        assertEquals(QueuePause.Background, HandwritingQueueRules.pause(QueueConditions(inBackground = true, recording = true, batterySaver = true)))
        assertEquals(QueuePause.Recording, HandwritingQueueRules.pause(QueueConditions(recording = true, lastEditMs = 0, batterySaver = true)))
    }

    @Test
    fun aMissingModelWaitsForAnUnmeteredNetwork() {
        assertEquals(QueuePause.Metered, HandwritingQueueRules.pause(QueueConditions(needsModel = true, metered = true)))
        assertNull(HandwritingQueueRules.pause(QueueConditions(needsModel = true, metered = false)))
        assertNull(HandwritingQueueRules.pause(QueueConditions(needsModel = false, metered = true)))
    }

    @Test
    fun searchMentionsOnlyThePausesThatLast() {
        assertTrue(HandwritingQueueRules.lasts(QueuePause.Recording))
        assertTrue(HandwritingQueueRules.lasts(QueuePause.BatterySaver))
        assertTrue(HandwritingQueueRules.lasts(QueuePause.Hot))
        assertTrue(HandwritingQueueRules.lasts(QueuePause.Metered))
        assertFalse(HandwritingQueueRules.lasts(QueuePause.Writing))
        assertFalse(HandwritingQueueRules.lasts(QueuePause.Background))
        assertFalse(HandwritingQueueRules.lasts(null))
    }

    // The walk

    @Test
    fun theWalkFindsNotebooksInFoldersAndClosesLockedAndEncryptedOnes() {
        val lib = StubLibrary()
        lib.createFolder("", "School")
        lib.createFolder("School", "Physics")
        lib.createFolder("", "Private")
        lib.createNotebookIn("", "Inbox")
        lib.createNotebookIn("School/Physics", "Waves")
        lib.createNotebookIn("Private", "Diary")
        lib.createNotebookIn("", "Plans")
        lib.createNote("", "Shopping")
        lib.setEncrypted("Private", true)

        val found = HandwritingQueueRules.notebooks(lib, locked = setOf("Plans.ink")).associateBy { it.path }
        // The encrypted folder is not opened, so its notebook is not listed at all.
        assertEquals(setOf("Inbox.ink", "School/Physics/Waves.ink", "Plans.ink"), found.keys)
        assertFalse(found.getValue("Inbox.ink").isClosed)
        assertFalse(found.getValue("School/Physics/Waves.ink").isClosed)
        assertTrue(found.getValue("Plans.ink").isClosed)
        assertTrue(found.values.filterNot { it.isClosed }.all { it.notebookId.isNotEmpty() })

        // An encrypted notebook on its own is listed, closed.
        lib.setEncrypted("Inbox.ink", true)
        assertTrue(HandwritingQueueRules.notebooks(lib, emptySet()).first { it.path == "Inbox.ink" }.isClosed)
    }

    // Edits

    @Test
    fun anEditInTheEditorReachesTheQueueButAPageTurnDoesNot() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Biology").id)
        val saver = object : SaveScheduler {
            override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
            override fun flush() = Unit
            override fun shutdown() = Unit
        }
        val controller = EditorController(core, lib, nb, saver, { it.run() })
        controller.notebookPath = "Biology.ink"
        val heard = ArrayList<Pair<String, String>>()
        HandwritingQueueEdits.listener = { id, path -> heard += id to path }

        controller.commitStroke((0..20).map { InkPoint(it * 5f, 50f, 0.5f, Float.NaN, Float.NaN, it * 4) })
        assertEquals(listOf(nb.id to "Biology.ink"), heard.distinct())
        val edits = heard.size
        assertTrue(HandwritingQueueEdits.lastEditMs != null)

        controller.addPage("blank")
        controller.goToPage(0)
        controller.saveAll()
        assertEquals("turning pages and saving are not edits", edits, heard.size)
    }

    // The demo notebook

    @Test
    fun theDemoWordsAreWrittenStrokeByStrokeInTime() {
        val strokes = HandwritingDemo.strokes("FOREST")
        // F 3, O 1, R 3, E 4, S 1, T 2.
        assertEquals(14, strokes.size)
        val times = strokes.flatten().map { it.tMs }
        assertEquals(times.sorted(), times)
        assertTrue(strokes.all { it.size >= 2 })
        // Letters go left to right.
        assertTrue(strokes.first().minOf { it.x } < strokes.last().minOf { it.x })
    }
}
