// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Owner-kept rows, flow 5: the Titles filter writes and reads the core's `in:title`. */
class OwnerKeptSearchTest {
    @Test
    fun titlesOnlyIsInTitle() {
        assertFalse(SearchSyntax.titlesOnly("pendulum"))
        val on = SearchSyntax.withTitles("pendulum", true)
        assertEquals("pendulum in:title ", on)
        assertTrue(SearchSyntax.titlesOnly(on))
        assertEquals("pendulum", SearchSyntax.withTitles(on, false))
        // Clear all takes it out with the other filters.
        assertEquals("pendulum", SearchSyntax.withoutFilters("pendulum in:title type:note"))
    }
}
