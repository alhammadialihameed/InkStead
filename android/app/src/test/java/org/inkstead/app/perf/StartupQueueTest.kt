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
