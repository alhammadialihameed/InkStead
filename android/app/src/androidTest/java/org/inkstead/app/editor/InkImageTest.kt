// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.StubCore
import org.inkstead.app.ink.Templates
import org.inkstead.app.ink.ViewTransform
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/**
 * The dry layer's pictures of the pens. Pen T3 (docs/spec/tools/pen.md): what [SceneRenderer]
 * draws for a ballpoint and a fountain stroke is the outline the core gives, filled, and the two
 * pens look different. Pencil T2: a tilted pencil is wider. Strokes come from the core's stub
 * through the editor, as on the page.
 */
@RunWith(AndroidJUnit4::class)
class InkImageTest {

    private object NoSaves : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = Unit
        override fun flush() = Unit
        override fun shutdown() = Unit
    }

    private fun controller(): EditorController {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Images").id)
        return EditorController(core, lib, nb, NoSaves, { it.run() })
    }

    /** A slow wave across the picture with rising pressure, in page pt. */
    private fun wave(y: Float = 100f, altitude: Float = Float.NaN) = (0..40).map { i ->
        InkPoint(20f + i * 4f, y + 12f * kotlin.math.sin(i / 6f), 0.2f + 0.6f * i / 40f, altitude, if (altitude.isNaN()) Float.NaN else 0f, i * 8)
    }

    private fun draw(c: EditorController, tool: EditorTool, points: List<InkPoint>): StrokeView {
        c.selectTool(tool)
        return requireNotNull(c.commitStroke(points)) { "no $tool stroke" }
    }

    /** The dry layer with [strokes] on a page of [page] (ARGB), at 100 %. */
    private fun dry(strokes: List<StrokeView>, page: Int = Color.WHITE): Bitmap {
        val b = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
        val colors = CanvasColors(desk = page, page = page, pageEdge = page, templateLine = page, lasso = 0, accent = 0, handleFill = 0)
        val snapshot = DrySnapshot(
            transform = ViewTransform(1f, 0f, 0f),
            pageWidth = SIZE.toFloat(),
            pageHeight = SIZE.toFloat(),
            pattern = Templates.Pattern(emptyList(), emptyList(), 0f),
            strokes = strokes.map { SceneRenderer.renderStroke(it) },
            colors = colors,
        )
        SceneRenderer.drawDry(Canvas(b), snapshot)
        return b
    }

    /** The core's outline itself, filled with the nonzero rule in the stroke's color. */
    private fun outline(view: StrokeView, page: Int = Color.WHITE): Bitmap {
        val b = Bitmap.createBitmap(SIZE, SIZE, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(b)
        canvas.drawColor(page)
        val path = android.graphics.Path().apply { fillType = android.graphics.Path.FillType.WINDING }
        val o = view.outline
        path.moveTo(o[0], o[1])
        for (k in 1 until o.size / 2) path.lineTo(o[2 * k], o[2 * k + 1])
        path.close()
        val color = InkColor.toArgb(view.style.color)
        val alpha = (((color ushr 24) and 0xFF) * view.opacity.coerceIn(0f, 1f)).toInt()
        canvas.drawPath(path, Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = (alpha shl 24) or (color and 0xFFFFFF) })
        return b
    }

    /** The share of pixels that differ by more than a few levels in any channel. */
    private fun mismatch(a: Bitmap, b: Bitmap): Float {
        var off = 0
        for (y in 0 until SIZE) for (x in 0 until SIZE) {
            val p = a.getPixel(x, y)
            val q = b.getPixel(x, y)
            val d = maxOf(
                kotlin.math.abs(Color.red(p) - Color.red(q)),
                kotlin.math.abs(Color.green(p) - Color.green(q)),
                kotlin.math.abs(Color.blue(p) - Color.blue(q)),
            )
            if (d > 8) off++
        }
        return off.toFloat() / (SIZE * SIZE)
    }

    /** Where the picture has ink, whatever its color. */
    private fun inked(b: Bitmap): BooleanArray = BooleanArray(SIZE * SIZE) { k -> b.getPixel(k % SIZE, k / SIZE) != Color.WHITE }

    @Test
    fun theBallpointAndFountainAreDrawnAsTheCoresOutline() {
        val c = controller()
        val ballpoint = draw(c, EditorTool.Ballpoint, wave(70f))
        val fountain = draw(c, EditorTool.Fountain, wave(130f))
        for (view in listOf(ballpoint, fountain)) {
            val m = mismatch(dry(listOf(view)), outline(view))
            assertTrue("${view.style.tool} differs from the core's outline in ${m * 100} % of the pixels", m < 0.002f)
        }
        // Each pen has its own character: the same line looks different.
        val sameLine = draw(c, EditorTool.Fountain, wave(70f))
        assertFalse("the fountain pen has the ballpoint's shape", inked(dry(listOf(ballpoint))).contentEquals(inked(dry(listOf(sameLine)))))
    }

    /**
     * Pencil T2 (docs/spec/tools/pencil.md): tilted under 30° the pencil shades with the side of
     * its tip, so the dry layer shows a wider line than for the pencil held upright.
     */
    @Test
    fun aTiltedPencilIsDrawnWiderThanAnUprightOne() {
        val c = controller()
        val upright = draw(c, EditorTool.Pencil, wave(70f, altitude = Math.toRadians(80.0).toFloat()))
        val tilted = draw(c, EditorTool.Pencil, wave(130f, altitude = Math.toRadians(10.0).toFloat()))
        val a = inked(dry(listOf(upright))).count { it }
        val b = inked(dry(listOf(tilted))).count { it }
        assertTrue("the tilted pencil covers $b px, the upright one $a px", b > 2 * a)
        assertTrue("the upright pencil drew nothing", a > 50)
    }

    companion object {
        const val SIZE = 200
    }
}
