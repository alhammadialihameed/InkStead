// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Links shared while the app waits (locked, or ended by the system) are all saved, in turn. */
class ShareQueueTest {
    private var clock = 1_000_000L

    private fun queue(initial: List<SharedLink> = emptyList(), store: (List<SharedLink>) -> Unit = {}) =
        ShareQueue(initial, { clock }, store)

    @Test
    fun twoSharedLinksBothGetTheirTurn() {
        var stored = emptyList<SharedLink>()
        val queue = queue { stored = it }
        queue.add("https://a.example/one")
        queue.add("https://b.example/two")
        assertEquals("https://a.example/one", queue.claim())
        // The next waits until the first is saved.
        assertNull(queue.head)
        assertNull(queue.claim())
        queue.done("https://a.example/one")
        assertEquals("https://b.example/two", queue.head)
        assertEquals("https://b.example/two", queue.claim())
        queue.done("https://b.example/two")
        assertNull(queue.claim())
        assertEquals(emptyList<SharedLink>(), stored)
    }

    @Test
    fun theQueueOutlivesTheApp() {
        var stored = emptyList<SharedLink>()
        val first = queue { stored = it }
        first.add("https://a.example/one")
        first.add("https://b.example/two")
        // The system ends the app; it starts again from what is on disk.
        val again = queue(stored) { stored = it }
        assertEquals("https://a.example/one", again.claim())
        again.done("https://a.example/one")
        assertEquals("https://b.example/two", again.claim())
    }

    /** Review of #546: claim() took the link off the disk before its save had finished. */
    @Test
    fun aLinkStaysOnDiskUntilItsSaveHasFinished() {
        var stored = emptyList<SharedLink>()
        val queue = queue { stored = it }
        queue.add("https://a.example/one")
        assertEquals("https://a.example/one", queue.claim())
        // The system ends the app during the save: the link is still there to save again.
        assertEquals(listOf("https://a.example/one"), stored.map { it.url })
        assertEquals("https://a.example/one", queue(stored).claim())
        queue.done("https://a.example/one")
        assertEquals(emptyList<SharedLink>(), stored)
    }

    /** Review of #546: a link waits 10 minutes at most, so an old share never fetches a page days later. */
    @Test
    fun anOldLinkIsDroppedNotSaved() {
        var stored = emptyList<SharedLink>()
        val queue = queue { stored = it }
        queue.add("https://a.example/one")
        clock += 3 * 24 * 3600 * 1000L
        assertNull(queue.head)
        assertNull(queue.claim())
        // It goes when the person is told.
        assertEquals(1, queue.dropOld())
        assertEquals(emptyList<SharedLink>(), stored)
        // One shared just now is saved.
        queue.add("https://b.example/two")
        assertEquals("https://b.example/two", queue.claim())
    }

    @Test
    fun theSameLinkSharedTwiceInARowWaitsOnce() {
        val queue = queue()
        queue.add("https://a.example/one")
        queue.add("https://a.example/one")
        queue.claim()
        queue.done("https://a.example/one")
        assertNull(queue.head)
    }

    @Test
    fun aFullQueueRefusesANewLinkAndKeepsEveryOneThatWaits() {
        var stored = emptyList<SharedLink>()
        val queue = queue { stored = it }
        repeat(ShareQueue.MAX_LINKS) { assertNull(queue.add("https://a.example/$it")) }
        assertEquals(ShareProblem.Full, queue.add("https://b.example/new"))
        assertEquals(List(ShareQueue.MAX_LINKS) { "https://a.example/$it" }, stored.map { it.url })
        // Sharing the last one again takes no extra place.
        assertNull(queue.add("https://a.example/${ShareQueue.MAX_LINKS - 1}"))
        // Once one is saved, there is room again.
        queue.done(queue.claim()!!)
        assertNull(queue.add("https://b.example/new"))
        assertEquals("https://b.example/new", stored.last().url)
        assertEquals(ShareProblem.TooLong, queue.add("https://c.example/" + "a".repeat(ShareQueue.MAX_URL)))
    }

    @Test
    fun aLinkThatWaitedTooLongIsCountedWhenItGoes() {
        var stored = emptyList<SharedLink>()
        val queue = queue { stored = it }
        queue.add("https://a.example/old")
        clock += ShareQueue.MAX_AGE_MS + 1
        queue.add("https://b.example/new")
        // It isn't saved, and stays until it is reported.
        assertEquals("https://b.example/new", queue.head)
        assertEquals(2, stored.size)
        assertEquals(1, queue.dropOld())
        assertEquals(0, queue.dropOld())
        assertEquals(listOf("https://b.example/new"), stored.map { it.url })
    }
}
