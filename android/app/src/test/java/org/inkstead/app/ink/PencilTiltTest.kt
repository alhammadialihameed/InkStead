// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.canvas.HoverPreview
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** The pencil's tilt on Android (docs/spec/tools/pencil.md): wider when tilted (T2), and the hover tip shows it (T4). */
class PencilTiltTest {
    private fun rad(degrees: Double) = Math.toRadians(degrees).toFloat()

    @Test
    fun theTiltWidensThePencilAsTheCoreDoes() {
        assertEquals(1f, PencilTilt.widthFactor(rad(90.0)), 1e-4f)
        assertEquals(1f, PencilTilt.widthFactor(rad(30.0)), 1e-4f)
        assertEquals(3f, PencilTilt.widthFactor(rad(10.0)), 1e-4f)
        assertEquals(4f, PencilTilt.widthFactor(0f), 1e-4f)
        // A pen without tilt draws the upright line.
        assertEquals(1f, PencilTilt.widthFactor(StrokeInput.UNKNOWN), 0f)
    }

    @Test
    fun aTiltedPencilStrokeIsWiderThanAnUprightOne() {
        val style = PenDefaults.defaultStyle(PenTool.Pencil)
        fun line(altitude: Float) = (0..40).map { InkPoint(it * 2f, 100f, 0.5f, altitude, 0f, it * 8) }
        fun height(s: StrokeStyle, altitude: Float) = Geometry.boundsOf(Geometry.simpleOutline(s, line(altitude)))!!.height
        val upright = height(style, rad(80.0))
        val tilted = height(style, rad(10.0))
        val noTilt = height(style, StrokeInput.UNKNOWN)
        assertTrue("tilted $tilted, upright $upright", tilted > 2.5f * upright)
        assertEquals(upright, noTilt, 1e-3f)
        // The ballpoint keeps its width.
        val ballpoint = PenDefaults.defaultStyle(PenTool.Ballpoint)
        assertEquals(height(ballpoint, rad(80.0)), height(ballpoint, rad(10.0)), 1e-3f)
    }

    @Test
    fun theHoverTipShowsTheTiltedWidth() {
        val density = 2f
        val width = 2f
        val tilted = PencilTilt.hoverWidth(PenTool.Pencil, width, rad(10.0))
        assertEquals(3f * width, tilted, 1e-4f)
        val dot = HoverPreview.dot(0f, 0f, tilted, 0, density, density)
        assertEquals(3f * width * density, 2 * dot.radiusPx * density, 1e-3f)
        // Upright, without tilt, and for other pens: the pen's own width.
        assertEquals(width, PencilTilt.hoverWidth(PenTool.Pencil, width, rad(70.0)), 0f)
        assertEquals(width, PencilTilt.hoverWidth(PenTool.Pencil, width, StrokeInput.UNKNOWN), 0f)
        assertEquals(width, PencilTilt.hoverWidth(PenTool.Ballpoint, width, rad(10.0)), 0f)
        assertEquals(width, PencilTilt.hoverWidth(null, width, rad(10.0)), 0f)
    }
}
