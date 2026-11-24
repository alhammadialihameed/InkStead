// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Links shared while the app waits (locked, or ended by the system) are all saved, in turn. */
class ShareQueueTest {
    @Test
    fun twoSharedLinksBothGetTheirTurn() {
        var stored = emptyList<String>()
        val queue = ShareQueue(emptyList()) { stored = it }
        queue.add("https://a.example/one")
        queue.add("https://b.example/two")
        assertEquals("https://a.example/one", queue.claim())
        assertEquals("https://b.example/two", queue.head)
        assertEquals("https://b.example/two", queue.claim())
        assertNull(queue.claim())
        assertEquals(emptyList<String>(), stored)
    }

    @Test
    fun theQueueOutlivesTheApp() {
        var stored = emptyList<String>()
        val first = ShareQueue(emptyList()) { stored = it }
        first.add("https://a.example/one")
        first.add("https://b.example/two")
        // The system ends the app; it starts again from what is on disk.
        val again = ShareQueue(stored) { stored = it }
        assertEquals("https://a.example/one", again.claim())
        assertEquals("https://b.example/two", again.claim())
    }

    @Test
    fun theSameLinkSharedTwiceInARowWaitsOnce() {
        val queue = ShareQueue(emptyList()) {}
        queue.add("https://a.example/one")
        queue.add("https://a.example/one")
        queue.claim()
        assertNull(queue.head)
    }
}
