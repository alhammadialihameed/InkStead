// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Test

class ViewTransformTest {

    @Test
    fun fitWidthLeavesTheMargin() {
        val t = ViewTransform.fitWidth(1000f, 500f, 50f, 20f)
        assertEquals(1.8f, t.scale, 1e-5f)
        assertEquals(50f, t.toScreenX(0f), 1e-4f)
        assertEquals(950f, t.toScreenX(500f), 1e-4f)
        assertEquals(20f, t.toScreenY(0f), 1e-4f)
    }

    @Test
    fun zoomKeepsTheFocusPoint() {
        val t = ViewTransform(2f, 10f, 30f)
        val px = t.toPageX(400f)
        val py = t.toPageY(300f)
        val z = t.zoom(1.5f, 400f, 300f, 0.5f, 10f)
        assertEquals(3f, z.scale, 1e-5f)
        assertEquals(400f, z.toScreenX(px), 1e-3f)
        assertEquals(300f, z.toScreenY(py), 1e-3f)
        assertEquals(10f, t.zoom(100f, 0f, 0f, 0.5f, 10f).scale, 1e-5f)
    }

    @Test
    fun clampKeepsThePageInView() {
        val t = ViewTransform(1f, 5000f, 5000f).clamp(800f, 600f, 600f, 800f, side = 24f, top = 16f, bottom = 120f)
        // Narrower than the view: centred.
        assertEquals(100f, t.offsetX, 1e-4f)
        assertEquals(16f, t.offsetY, 1e-4f)
        val down = ViewTransform(1f, 0f, -5000f).clamp(800f, 600f, 600f, 800f, side = 24f, top = 16f, bottom = 120f)
        assertEquals(600f - 800f - 120f, down.offsetY, 1e-4f)
    }
}
