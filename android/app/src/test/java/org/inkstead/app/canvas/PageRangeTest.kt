// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Owner-kept rows, flow 13: Choose pages… reads a range of page numbers. */
class PageRangeTest {
    @Test
    fun rangesListsAndOpenEnds() {
        assertEquals(listOf(1, 2, 3, 5), parsePageRange("1-3, 5", 10))
        assertEquals(listOf(8, 9, 10), parsePageRange("8-", 10))
        assertEquals(listOf(1, 2), parsePageRange("-2", 10))
        // Each page once, in order, whatever the order typed; an en dash and an Arabic comma work too.
        assertEquals(listOf(2, 3, 4, 7), parsePageRange("7، 4–2, 3", 10))
    }

    @Test
    fun pagesOutsideTheNotebookAreLeftOut() {
        assertEquals(listOf(9, 10), parsePageRange("9-14", 10))
        assertNull(parsePageRange("12-14", 10))
        assertNull(parsePageRange("abc", 10))
        assertNull(parsePageRange("", 10))
    }
}
