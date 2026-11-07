// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The star on a flashcard in review (flow 6, Review A1). */
class StarTest {
    @Test
    fun theStarGoesOnAndOffWithoutTouchingTheSchedule() {
        val lib = StubStudyLibrary()
        val now = 1_000_000L
        val before = lib.cardState("c_4", now)
        lib.star("c_4", true, now)
        val starred = lib.cardState("c_4", now)
        assertTrue(starred.starred)
        assertEquals(before.copy(starred = true), starred)
        lib.star("c_4", false, now)
        assertFalse(lib.cardState("c_4", now).starred)
        assertEquals(before, lib.cardState("c_4", now))
    }
}
