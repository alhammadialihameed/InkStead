// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ModelTest {

    @Test
    fun colorsRoundTrip() {
        assertEquals(0xFF1F5FBF.toInt(), InkColor.toArgb("#1F5FBFFF"))
        assertEquals(0x801F5FBF.toInt(), InkColor.toArgb("#1F5FBF80"))
        assertEquals(0xFF1F5FBF.toInt(), InkColor.toArgb("#1f5fbf"))
        assertEquals("#1F5FBF80", InkColor.fromArgb(0x801F5FBF.toInt()))
        assertEquals("#FFE14DFF", InkColor.normalize("#ffe14d"))
    }

    @Test
    fun affineComposition() {
        val move = Affine.translate(10f, 0f)
        val scale = Affine.scale(2f, 2f, 0f, 0f)
        val m = move.after(scale)
        assertEquals(12f, m.mapX(1f, 1f), 1e-5f)
        assertEquals(2f, m.mapY(1f, 1f), 1e-5f)
        assertTrue(Affine().isIdentity)
    }

    @Test
    fun scaleKeepsItsAnchor() {
        val m = Affine.scale(3f, 3f, 5f, 7f)
        assertEquals(5f, m.mapX(5f, 7f), 1e-5f)
        assertEquals(7f, m.mapY(5f, 7f), 1e-5f)
        val r = m.mapRect(InkRect(5f, 7f, 1f, 2f))
        assertEquals(InkRect(5f, 7f, 3f, 6f), r)
    }

    @Test
    fun rectUnion() {
        val u = InkRect.unionOf(listOf(InkRect(0f, 0f, 1f, 1f), InkRect(5f, -2f, 1f, 1f)))
        assertEquals(InkRect(0f, -2f, 6f, 3f), u)
    }
}
