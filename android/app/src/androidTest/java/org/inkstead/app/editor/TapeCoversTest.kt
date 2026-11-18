// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Tape covers (docs/spec/tools/tape.md T1): a pixel under a closed strip has the tape's color,
 * not the ink's; an open strip shows the ink. Drawn the way the page draws its strokes.
 */
@RunWith(AndroidJUnit4::class)
class TapeCoversTest {

    private fun band(id: String, tool: PenTool, color: String, r: InkRect): StrokeView {
        val outline = floatArrayOf(r.x, r.y, r.right, r.y, r.right, r.bottom, r.x, r.bottom)
        return StrokeView(id, StrokeStyle(tool, color, 4f), r, outline, 1f)
    }

    private fun pixel(open: Boolean): Int {
        val ink = SceneRenderer.renderStroke(band("ink", PenTool.Ballpoint, "#000000FF", InkRect(20f, 40f, 160f, 20f)))
        val tape = SceneRenderer.renderStroke(band("tape", PenTool.Tape, "#FFE9A8FF", InkRect(10f, 30f, 180f, 40f)))
        val layer = CanvasLayer(layers = listOf(LayerDraw(1f, listOf(ink, tape))), openTape = if (open) setOf("tape") else emptySet())
        val bitmap = Bitmap.createBitmap(200, 100, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(0xFFFFFFFF.toInt())
        val highlighter = Paint()
        CanvasPainter.drawStroke(canvas, ink, layer, faded = false, highlighter = highlighter, eraseLayer = false, scale = 1f)
        CanvasPainter.drawStroke(canvas, tape, layer, faded = false, highlighter = highlighter, eraseLayer = false, scale = 1f)
        return bitmap.getPixel(100, 50)
    }

    @Test
    fun aPixelUnderAClosedTapeHasTheTapesColor() {
        assertEquals(0xFFFFE9A8.toInt(), pixel(open = false))
    }

    @Test
    fun anOpenTapeShowsTheInk() {
        val p = pixel(open = true)
        val sum = (p shr 16 and 0xFF) + (p shr 8 and 0xFF) + (p and 0xFF)
        assertTrue("an open strip still hides the ink: ${Integer.toHexString(p)}", sum < 120)
    }
}
