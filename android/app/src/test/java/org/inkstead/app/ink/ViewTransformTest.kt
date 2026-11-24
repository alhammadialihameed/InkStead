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

    /** A video on a page turned a quarter keeps its shape and turns with the page (PAG-28). */
    @Test
    fun aViewOnATurnedPageKeepsItsShapeAndTurns() {
        val turn = PageTurn(90, 595.28f, 841.89f)
        val t = ViewTransform(2f, 10f, 30f, turn)
        val video = InkRect(72f, 140f, 320f, 180f)
        // The turned box has its sides swapped: a player there would squeeze the video.
        val box = t.toScreenRect(video)
        assertEquals(360f, box.width, 1e-3f)
        assertEquals(640f, box.height, 1e-3f)
        val (frame, rotation) = t.toScreenFrame(video)
        assertEquals(640f, frame.width, 1e-3f)
        assertEquals(360f, frame.height, 1e-3f)
        assertEquals(90, rotation)
        // Same center as the turned box.
        assertEquals(box.x + box.width / 2f, frame.x + frame.width / 2f, 1e-3f)
        assertEquals(box.y + box.height / 2f, frame.y + frame.height / 2f, 1e-3f)
        // Unturned, it is the plain screen rectangle.
        val flat = ViewTransform(2f, 10f, 30f)
        assertEquals(flat.toScreenRect(video) to 0, flat.toScreenFrame(video))
    }
}
