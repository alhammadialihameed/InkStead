// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TabWidthsTest {
    @Test
    fun aLongLabelGetsItsWidthAndTheRestIsShared() {
        // "Inhoud", "Pagina's", "Aantekeningen" in a 290 px row.
        val out = TabWidths.distribute(intArrayOf(60, 70, 120), 290)
        assertEquals(290, out.sum())
        assertTrue(out[2] >= 120)
        assertArrayEquals(intArrayOf(73, 83, 134), out)
    }

    @Test
    fun labelsThatDoNotFitShrinkInProportion() {
        val out = TabWidths.distribute(intArrayOf(100, 100, 200), 200)
        assertEquals(200, out.sum())
        assertArrayEquals(intArrayOf(50, 50, 100), out)
    }

    @Test
    fun noTabs() {
        assertEquals(0, TabWidths.distribute(IntArray(0), 100).size)
    }
}
