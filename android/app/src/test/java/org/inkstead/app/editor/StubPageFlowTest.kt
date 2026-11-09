// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The page flow without the core (PAG-09, #198, #199): the core's cases. */
class StubPageFlowTest {
    private val a4 = 595f to 842f

    @Test
    fun belowEachOtherCentredOnTheWidest() {
        val flow = StubPageFlow(listOf(a4, 842f to 595f, a4), 8f, isRow = false, rightToLeft = false)
        assertFalse(flow.isRow)
        assertEquals(listOf(123.5f, 0f, 123.5f), flow.slots.map { it.x })
        assertEquals(listOf(0f, 850f, 1453f), flow.slots.map { it.y })
        assertEquals(842f to 2295f, flow.width to flow.height)
        // The page holding the view's middle; in the gap, the next one.
        assertEquals(1, flow.pageAt(500f, 1000f))
        assertEquals(1, flow.pageAt(346f, 1000f))
    }

    @Test
    fun sideBySideInReadingOrder() {
        val ltr = StubPageFlow(listOf(a4, 842f to 595f, a4), 8f, isRow = true, rightToLeft = false)
        assertEquals(listOf(0f, 603f, 1453f), ltr.slots.map { it.x })
        assertEquals(listOf(0f, 123.5f, 0f), ltr.slots.map { it.y })
        val rtl = StubPageFlow(listOf(a4, 842f to 595f, a4), 8f, isRow = true, rightToLeft = true)
        assertEquals(listOf(1453f, 603f, 0f), rtl.slots.map { it.x })
    }

    @Test
    fun aSwipeTurnsOnePageWhenItPassesHalfwayOrFlicks() {
        val flow = StubPageFlow(List(5) { a4 }, 8f, isRow = true, rightToLeft = false)
        // (from, start, projected, view length, speed in views/s); page 1 rests from 550.5.
        assertEquals(2 to 1153.5f, flow.settle(1, 950.5f, 950.5f, 700f, 0f))
        assertEquals(1 to 550.5f, flow.settle(1, 650.5f, 655f, 700f, 0.05f))
        assertEquals(2 to 1153.5f, flow.settle(1, 610.5f, 900f, 700f, 0.8f))
        assertEquals(1 to 550.5f, flow.settle(1, 950.5f, 700f, 700f, -0.8f))
        assertEquals(0 to -52.5f, flow.settle(1, 490.5f, 200f, 700f, -0.8f))
        // Right to left: the next page is on the left.
        val rtl = StubPageFlow(List(5) { a4 }, 8f, isRow = true, rightToLeft = true)
        assertEquals(2, rtl.settle(1, 1696.5f, 1400f, 700f, -0.8f).first)
    }

    @Test
    fun onlyPagesNearTheViewAreDrawn() {
        val flow = StubPageFlow(List(20) { a4 }, 8f, isRow = false, rightToLeft = false)
        assertEquals(5..8, flow.near(6 * 850f + 400f, 1000f, 1000f))
        assertTrue(flow.near(1e9f, 1000f, 1000f) == 19..19)
    }
}
