// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app

import org.junit.Assert.*
import org.junit.Test
import org.inkstead.app.ai.VerifiedSettings

class RoundSevenPrivacyTest {
    @Test fun refusedWriteKeepsVerifiedValueAndRetries() {
        var stored = false
        var refused = true
        val settings = VerifiedSettings { stored }
        settings.write { check(!refused); stored = true }
        assertEquals(false, settings.value)
        assertTrue(settings.failed)
        refused = false
        settings.retry()
        assertEquals(true, settings.value)
        assertFalse(settings.failed)
    }

    @Test fun unknownIsDistinctFromEmptyEvenAfterWrite() {
        var readable = false
        val settings = VerifiedSettings { check(readable); emptyList<String>() }
        assertNull(settings.value)
        readable = true
        settings.retry()
        assertEquals(emptyList<String>(), settings.value)
        settings.write { readable = false }
        assertNull(settings.value)
    }
}
