// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** design/elements/segmented-control.json large_text (#741): three or more text segments become a menu at the accessibility sizes. */
class SegmentedMenuTest {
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
