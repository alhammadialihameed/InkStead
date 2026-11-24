// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ink.ViewTransform
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** #181: zooming follows the fingers, stays in its limits, and doesn't jump when they lift. */
class PinchEndTest {
    @Test
    fun aScrollGlidesOnButAPinchStopsWhereTheFingersLeftIt() {
        assertTrue("a scroll glides on (#192)", PinchEnd.glides(scrolled = true, startScale = 1.6f, endScale = 1.6f))
        assertFalse("a pinch slid on after the fingers lifted", PinchEnd.glides(scrolled = true, startScale = 1.6f, endScale = 2.4f))
        assertFalse(PinchEnd.glides(scrolled = true, startScale = 1.6f, endScale = 1.1f))
        assertFalse("nothing moved", PinchEnd.glides(scrolled = false, startScale = 1.6f, endScale = 1.6f))
    }

    @Test
    fun aTwoFingerScrollWhoseSpanDriftsALittleStillGlides() {
        // Two fingers never keep exactly the same distance: a scroll that drifts by 1 to 3 % is still
        // a scroll (with finger drawing on, scrolling takes two fingers and must glide, #192).
        assertTrue(PinchEnd.glides(scrolled = true, startScale = 1.6f, endScale = 1.6f * 1.01f))
        assertTrue(PinchEnd.glides(scrolled = true, startScale = 1.6f, endScale = 1.6f * 0.97f))
        // A pinch changes it far more.
        assertFalse(PinchEnd.glides(scrolled = true, startScale = 1.6f, endScale = 1.6f * 1.12f))
    }

    @Test
    fun theZoomStaysUnderTheFingersAndInsideItsLimits() {
        val t = ViewTransform(1.6f, 63f, 42f)
        // The page point under the fingers before the zoom.
        val fx = 500f
        val fy = 800f
        val px = (fx - t.offsetX) / t.scale
        val py = (fy - t.offsetY) / t.scale
        val z = t.zoom(1.5f, fx, fy, 0.8f, 6.4f)
        assertEquals(2.4f, z.scale, 1e-4f)
        assertEquals(fx, z.offsetX + px * z.scale, 0.01f)
        assertEquals(fy, z.offsetY + py * z.scale, 0.01f)
        // At a limit the scale stops there and the point under the fingers still stays put.
        val max = t.zoom(10f, fx, fy, 0.8f, 6.4f)
        assertEquals(6.4f, max.scale, 1e-4f)
        assertEquals(fx, max.offsetX + px * max.scale, 0.01f)
        val min = t.zoom(0.1f, fx, fy, 0.8f, 6.4f)
        assertEquals(0.8f, min.scale, 1e-4f)
        assertEquals(fy, min.offsetY + py * min.scale, 0.01f)
    }
}
