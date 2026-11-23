// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ai

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ViewsScheduleTest {
    @Test
    fun onlyQuietNotesAreDue() {
        val s = ViewsSchedule()
        s.noteChanged("Biology/Cells.md", 1_000)
        s.noteChanged("Biology/Cells.views/Key points.md", 1_000)
        s.noteChanged("Lab.ink", 31_000)
        s.noteChanged("photo.png", 1_000)
        assertTrue(s.due(60_000).isEmpty())
        assertEquals(listOf("Biology/Cells.md" to 61_000L), s.due(62_000))
        // A change restarts the wait.
        s.noteChanged("Lab.ink", 81_000)
        assertTrue(s.due(100_000).isEmpty())
        assertEquals(listOf("Lab.ink"), s.due(141_000).map { it.first })
        assertEquals(0, s.pending)
    }
}
