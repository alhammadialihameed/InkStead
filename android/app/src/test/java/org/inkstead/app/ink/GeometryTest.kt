// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

class GeometryTest {

    private val square = floatArrayOf(0f, 0f, 10f, 0f, 10f, 10f, 0f, 10f)

    private fun pt(x: Float, y: Float, p: Float = 0.5f, t: Int = 0) = InkPoint(x, y, p, -1f, -1f, t)

    @Test
    fun pointInPolygon() {
        assertTrue(Geometry.pointInPolygon(5f, 5f, square))
        assertFalse(Geometry.pointInPolygon(15f, 5f, square))
        assertFalse(Geometry.pointInPolygon(5f, 5f, floatArrayOf(0f, 0f, 1f, 1f)))
    }

    @Test
    fun distanceToSegment() {
        assertEquals(5f, Geometry.distanceToSegment(5f, 5f, 0f, 0f, 10f, 0f), 1e-4f)
        assertEquals(5f, Geometry.distanceToSegment(-3f, 4f, 0f, 0f, 10f, 0f), 1e-4f)
    }

    @Test
    fun simpleOutlineSurroundsThePoints() {
        val style = StrokeStyle(PenTool.Ballpoint, "#000000FF", 4f)
        val pts = (0..10).map { pt(it * 10f, 50f) }
        val outline = Geometry.simpleOutline(style, pts)
        assertTrue(outline.size >= pts.size * 4)
        for (p in pts.drop(1).dropLast(1)) assertTrue(Geometry.pointInPolygon(p.x, p.y, outline))
        val box = assertNotNull(Geometry.boundsOf(outline)).let { Geometry.boundsOf(outline)!! }
        assertTrue(box.y < 50f && box.bottom > 50f)
        assertTrue(box.bottom - box.y < 6f)
    }

    @Test
    fun singlePointGivesADot() {
        val outline = Geometry.simpleOutline(StrokeStyle(PenTool.Ballpoint, "#000000FF", 4f), listOf(pt(5f, 5f)))
        assertTrue(Geometry.pointInPolygon(5f, 5f, outline))
    }

    @Test
    fun eraserPathTouchesOutline() {
        val box = InkRect(0f, 0f, 10f, 10f)
        assertTrue(Geometry.pathTouchesOutline(listOf(pt(5f, 5f)), 1f, square, box))
        assertTrue(Geometry.pathTouchesOutline(listOf(pt(12f, 5f)), 2.5f, square, box))
        assertFalse(Geometry.pathTouchesOutline(listOf(pt(20f, 5f)), 2.5f, square, box))
        // A fast swipe from left to right of the square, with no sample inside it.
        assertTrue(Geometry.pathTouchesOutline(listOf(pt(-20f, 5f), pt(30f, 5f)), 1f, square, box))
    }
}
