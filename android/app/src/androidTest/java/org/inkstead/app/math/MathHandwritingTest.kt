// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.ui.graphics.toArgb
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.design.InkTokens
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.PenTool
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.abs
import kotlin.math.min

/**
 * The math sheet's handwriting preview (docs/spec/tools/formula.md T3, #171): a known stroke set
 * drawn as the sheet draws it; pixels on a stroke have the theme's ink color, the rest is the
 * sheet's color, in light and dark, at two densities.
 */
@RunWith(AndroidJUnit4::class)
class MathHandwritingTest {

    /** A band 100 by 10 pt and a square 10 by 10 pt below it, as outlines. */
    private fun strokes(): List<StrokeView> {
        fun band(id: String, r: InkRect) = StrokeView(
            id, StrokeStyle(PenTool.Ballpoint, "#000000FF", 0.5f), r,
            floatArrayOf(r.x, r.y, r.right, r.y, r.right, r.bottom, r.x, r.bottom), 1f,
        )
        return listOf(band("s1", InkRect(200f, 300f, 100f, 10f)), band("s2", InkRect(240f, 320f, 10f, 10f)))
    }

    private fun close(a: Int, b: Int): Boolean =
        listOf(24, 16, 8, 0).all { shift -> abs(((a ushr shift) and 0xFF) - ((b ushr shift) and 0xFF)) <= 3 }

    @Test
    fun thePreviewDrawsTheStrokesInTheThemesInkOnTheSheet() {
        val strokes = strokes()
        val bounds = MathHandwriting.bounds(strokes)!!
        val (wDp, hDp) = MathHandwriting.size(bounds, 320f)!!
        for (tokens in listOf(InkTokens.light, InkTokens.dark)) {
            val ink = tokens.onSurface.toArgb()
            val sheet = tokens.surfaceRaised.toArgb()
            for (density in listOf(2f, 3f)) {
                val w = wDp * density
                val h = hDp * density
                val bitmap = Bitmap.createBitmap(w.toInt(), h.toInt(), Bitmap.Config.ARGB_8888)
                val margin = 4f * density
                MathHandwriting.draw(Canvas(bitmap), strokes, w, h, margin, ink, sheet)
                val fit = min((w - 2 * margin) / bounds.width, (h - 2 * margin) / bounds.height)
                val ox = (w - bounds.width * fit) / 2
                val oy = (h - bounds.height * fit) / 2
                // A third of the way along the band, in its middle.
                val on = bitmap.getPixel((ox + 33 * fit).toInt(), (oy + 5 * fit).toInt())
                assertTrue("the stroke is not in the theme's ink: ${Integer.toHexString(on)}", close(on, ink))
                for ((x, y) in listOf(1 to 1, w.toInt() - 2 to h.toInt() - 2, (ox + 80 * fit).toInt() to (oy + 25 * fit).toInt())) {
                    val off = bitmap.getPixel(x, y)
                    assertTrue("not the sheet's color at $x, $y: ${Integer.toHexString(off)}", close(off, sheet))
                }
                bitmap.recycle()
            }
        }
        // Without a background it stays clear, so the sheet shows through.
        val clear = Bitmap.createBitmap(100, 40, Bitmap.Config.ARGB_8888)
        MathHandwriting.draw(Canvas(clear), strokes, 100f, 40f, 4f, InkTokens.dark.onSurface.toArgb(), null)
        assertEquals(0, clear.getPixel(1, 1) ushr 24)
    }
}
