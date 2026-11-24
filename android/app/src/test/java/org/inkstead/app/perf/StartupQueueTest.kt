// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.perf

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** #258: work that can wait starts after the first frame, not at launch. */
class StartupQueueTest {
    @Test
    fun workWaitsUntilTheGateOpens() {
        val sections = ArrayList<String>()
        val queue = StartupQueue { name, work -> sections += name; work() }
        val ran = ArrayList<String>()
        queue.later("launch: ai models") { ran += "models" }
        queue.later("launch: system search titles") { ran += "titles" }
        assertTrue(ran.isEmpty())
        assertFalse(queue.isOpen)
        assertEquals(listOf("launch: ai models", "launch: system search titles"), queue.waitingNames)

        queue.open()
        assertEquals(listOf("models", "titles"), ran)
        assertEquals(listOf("launch: deferred work", "launch: ai models", "launch: system search titles"), sections)
        assertTrue(queue.waitingNames.isEmpty())

        // After launch, work runs at once; opening again runs nothing twice.
        queue.later("later") { ran += "later" }
        queue.open()
        assertEquals(listOf("models", "titles", "later"), ran)
    }
}

/** The Android A/B of #258: deferred work waits while a document opens, so it never lands on the first page. */
class StartupQueueIdleTest {
    @Test
    fun nothingRunsWhileADocumentOpens() {
        val queue = StartupQueue()
        val ran = ArrayList<String>()
        queue.later("launch: system search titles") { ran += "titles" }
        queue.hold("first page")
        queue.open()
        assertTrue("the first page is still opening", ran.isEmpty())
        // Work queued after launch waits too while a page opens.
        queue.later("launch: ai models") { ran += "models" }
        assertTrue(ran.isEmpty())
        queue.release("first page")
        assertEquals(listOf("titles", "models"), ran)
    }

    @Test
    fun everyOpeningDocumentHolds() {
        val queue = StartupQueue()
        val ran = ArrayList<String>()
        queue.open()
        queue.hold("first page")
        queue.hold("first page")
        queue.later("work") { ran += "work" }
        queue.release("first page")
        assertTrue("a second document is still opening", ran.isEmpty())
        queue.release("first page")
        assertEquals(listOf("work"), ran)
        // A release without a hold changes nothing.
        queue.release("first page")
        queue.later("more") { ran += "more" }
        assertEquals(listOf("work", "more"), ran)
    }
}
