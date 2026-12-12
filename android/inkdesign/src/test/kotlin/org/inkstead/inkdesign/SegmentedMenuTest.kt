// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.geometry.Size
import androidx.compose.ui.unit.Density
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** design/elements/segmented-control.json large_text (#741): three or more text segments become a menu at the accessibility sizes. */
class SegmentedMenuTest {
    @Test
    fun onlyOuterCornersRoundInBothRowDirections() {
        for (count in 2..4) for (rtl in listOf(true, false)) for (i in 0 until count) {
            val position = if (rtl) count - i - 1 else i
            val shape = segmentShape(i, count, rtl)
            val size = Size(96f, 48f)
            val density = Density(1f)
            // AbsoluteRoundedCornerShape stores physical left and right in its start and end slots.
            assertEquals(position == 0, shape.topStart.toPx(size, density) > 0f)
            assertEquals(position == count - 1, shape.topEnd.toPx(size, density) > 0f)
            assertEquals(shape.topStart, shape.bottomStart)
            assertEquals(shape.topEnd, shape.bottomEnd)
        }
    }

    @Test
    fun threeOrMoreBecomeAMenuAtAccessibilitySizes() {
        assertTrue(segmentedAsMenu(3, icons = false, fontScale = 1.5f))
        assertTrue(segmentedAsMenu(4, icons = false, fontScale = 2f))
    }

    @Test
    fun twoSegmentsAndNormalSizesStaySegmented() {
        assertFalse(segmentedAsMenu(2, icons = false, fontScale = 2f))
        assertFalse(segmentedAsMenu(3, icons = false, fontScale = 1.3f))
        assertFalse(segmentedAsMenu(4, icons = false, fontScale = 1f))
    }

    @Test
    fun iconSegmentsStay() {
        assertFalse(segmentedAsMenu(3, icons = true, fontScale = 2f))
    }
}
