// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Outline
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** design/elements/segmented-control.json large_text (#741): three or more text segments become a menu at the accessibility sizes. */
class SegmentedMenuTest {
    @Test
    fun onlyOuterCornersRoundEvenWhenTheWindowAndRowHaveDifferentDirections() {
        for (count in 2..4) for (rtl in listOf(true, false)) for (i in 0 until count) {
            val position = if (rtl) count - i - 1 else i
            val window = if (rtl) LayoutDirection.Ltr else LayoutDirection.Rtl
            val outline = segmentShape(i, count, rtl).createOutline(Size(96f, 48f), window, Density(1f))
            if (position in 1 until count - 1) {
                assertTrue(outline is Outline.Rectangle)
            } else {
                val rect = (outline as Outline.Rounded).roundRect
                assertEquals(position == 0, rect.topLeftCornerRadius.x > 0f)
                assertEquals(position == count - 1, rect.topRightCornerRadius.x > 0f)
                assertEquals(rect.topLeftCornerRadius, rect.bottomLeftCornerRadius)
                assertEquals(rect.topRightCornerRadius, rect.bottomRightCornerRadius)
            }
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
