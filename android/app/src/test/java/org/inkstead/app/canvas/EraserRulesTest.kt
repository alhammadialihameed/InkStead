// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.PenDefaults
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The eraser's size on screen (docs/spec/tools/eraser.md T5). */
class EraserRulesTest {

    /** The circle is at paper scale: each quick size is its own width at 100 % and twice that at 200 %. */
    @Test
    fun theEraserCircleDoublesOnScreenAt200Percent() {
        val density = 2.625f
        for (size in PenDefaults.eraserSizes) {
            // 100 % is one pt to one dp.
            val at100 = HoverPreview.eraserRing(10f, 20f, size, 0, 1f * density, density)
            val at200 = HoverPreview.eraserRing(10f, 20f, size, 0, 2f * density, density)
            assertEquals("$size pt at 100 %", size * density, 2 * at100.radiusPx * density, 0.001f)
            assertEquals("$size pt at 200 %", 2 * at100.radiusPx, at200.radiusPx, 0.001f)
            assertTrue("the eraser shows a ring, not a dot", at100.ring && at200.ring)
            assertEquals(10f, at200.x, 0f)
            assertEquals(20f, at200.y, 0f)
        }
    }
}
