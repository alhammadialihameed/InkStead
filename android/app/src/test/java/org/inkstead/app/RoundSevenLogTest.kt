// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.ai.*

class RoundSevenLogTest {
    private val row = LogEntry("", 1L, "Sample", "", "Ask", null, null, null, null, emptyList(), "200", null, null)

    @Test fun failedClearKeepsRowsAndSuccessReadsAgain() {
        val original = LogState(listOf(row))
        val failed = original.refresh({ emptyList() }) { error("refused") }
        assertEquals(original.rows, failed.rows)
        assertEquals(R.string.log_clear_failed, failed.failure)
        val newer = row.copy(timeMs = 2)
        assertEquals(listOf(newer), failed.refresh({ listOf(newer) }) {}.rows)
    }

    @Test fun failedReadIsNotEmpty() {
        val failed = LogState().refresh({ error("read") })
        assertNull(failed.rows)
        assertEquals(R.string.log_read_failed, failed.failure)
        assertEquals(emptyList<LogEntry>(), failed.refresh({ emptyList() }).rows)
    }
}
