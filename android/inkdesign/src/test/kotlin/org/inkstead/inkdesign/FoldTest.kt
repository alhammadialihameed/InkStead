// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.geometry.Rect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Folds: what is on a hinge, and where a floating bar goes to be clear of it (InkFold.kt). */
class FoldTest {
    // The emulated Pixel Fold half open: a vertical hinge that is a line, x = 1038 in a 2076 px window.
    private val line = Rect(1038f, 0f, 1038f, 2152f)
    private val wide = Rect(1000f, 0f, 1076f, 2152f)

    @Test
    fun aBarReachingOverALineIsOnTheFold() {
        assertTrue(crossesFold(Rect(800f, 100f, 1300f, 200f), line))
        assertFalse("touching it is not over it", crossesFold(Rect(538f, 100f, 1038f, 200f), line))
        assertFalse(crossesFold(Rect(1100f, 100f, 1500f, 200f), line))
        assertNull(foldAcross(Rect(0f, 0f, 500f, 100f), listOf(line, wide)))
        assertEquals(wide, foldAcross(Rect(990f, 0f, 1010f, 100f), listOf(line, wide)))
    }

    @Test
    fun aFloatingBarMovesTheShortWayToASideItFits() {
        // 500 px wide at 800: 262 px back to end at the line, or 238 on to start at it; the shorter way wins.
        assertEquals(238f, shiftClearOfFold(800f, 500f, line, 0f, 2076f), 0.01f)
        // A bar mostly in the end half goes to the end.
        assertEquals(138f, shiftClearOfFold(900f, 500f, line, 0f, 2076f), 0.01f)
        // Clear of a wide hinge too: 300 back to its start edge or 276 on past its end edge.
        assertEquals(276f, shiftClearOfFold(800f, 500f, wide, 0f, 2076f), 0.01f)
    }

    @Test
    fun aBarThatFitsOnOneSideOnlyGoesThere() {
        // The window ends at 1300: 38 px on would leave it, so it goes 362 back to the start side.
        assertEquals(-362f, shiftClearOfFold(1000f, 400f, line, 0f, 1300f), 0.01f)
    }

    @Test
    fun aBarWiderThanEitherHalfStays() {
        assertEquals(0f, shiftClearOfFold(500f, 1200f, line, 0f, 2076f), 0.01f)
    }
}
