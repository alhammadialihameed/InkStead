// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.InkRect
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

/** The lasso selection's handles and its drop across pages (docs/spec/tools/lasso.md T3, T4). */
class LassoRulesTest {
    private val degree = (Math.PI / 180).toFloat()

    @Test
    fun theRotationHandleSnapsTo15DegreeSteps() {
        for (steps in -24..24) {
            val on = steps * 15 * degree
            assertEquals("5° past ${steps * 15}°", on, SelectionDrag.rotation(on + 5 * degree, free = false), 1e-5f)
            assertEquals("5° before ${steps * 15}°", on, SelectionDrag.rotation(on - 5 * degree, free = false), 1e-5f)
            assertEquals(steps, SelectionDrag.step(on + 7 * degree))
        }
        // A second finger, or snapping off, turns freely.
        assertEquals(14 * degree, SelectionDrag.rotation(14 * degree, free = true), 1e-6f)
    }

    @Test
    fun aCornerHandleKeepsTheAspectRatio() {
        val box = InkRect(100f, 100f, 200f, 80f)
        val start = kotlin.math.hypot(box.width, box.height)
        // The bottom-right corner dragged out unevenly, around the top-left one.
        for ((x, y) in listOf(500f to 200f, 350f to 300f, 160f to 130f)) {
            val scaled = SelectionDrag.cornerScale(box.x, box.y, start, x, y).mapRect(box)
            assertEquals("to $x, $y", box.width / box.height, scaled.width / scaled.height, 1e-4f)
            assertEquals("the opposite corner moved", box.x, scaled.x, 1e-3f)
            assertEquals("the opposite corner moved", box.y, scaled.y, 1e-3f)
        }
    }

    @Test
    fun aDragPastThePageEdgeLandsOnTheNextPage() {
        // Two A4 pages below each other, 16 pt apart.
        val slots = listOf(InkRect(0f, 0f, 595f, 842f), InkRect(0f, 858f, 595f, 842f))
        val bounds = InkRect(100f, 700f, 100f, 50f)
        assertNull("a drag inside the page left it", SelectionDrag.dropPage(bounds, Affine.translate(0f, 60f), 0, slots))
        val drop = SelectionDrag.dropPage(bounds, Affine.translate(20f, 200f), 0, slots)
        assertNotNull(drop)
        assertEquals(1, drop!!.first)
        val landed = drop.second.mapRect(bounds)
        assertEquals(120f, landed.x, 1e-3f)
        assertEquals("not where it was let go, in the next page's points", 700f + 200f - 858f, landed.y, 1e-3f)
        // Upward from the second page onto the first.
        val up = SelectionDrag.dropPage(InkRect(100f, 40f, 100f, 50f), Affine.translate(0f, -120f), 1, slots)!!
        assertEquals(0, up.first)
        assertEquals(40f - 120f + 858f, up.second.mapRect(InkRect(100f, 40f, 100f, 50f)).y, 1e-3f)
        // Let go in the gap between the pages: it stays.
        assertNull(SelectionDrag.dropPage(bounds, Affine.translate(0f, 125f), 0, slots))
    }
}
