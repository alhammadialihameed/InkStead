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
import org.inkstead.app.ink.PaperColors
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
 * pens look different. Pencil T2: a tilted pencil is wider. Highlighter T2 and T3: a highlight
 * that crosses itself has one color, and it is screened on a dark page. Strokes come from the
 * core's stub through the editor, as on the page.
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

    /** A highlighter line from (40, 40) down to (160, 160), across to (160, 40) and back down to (40, 160): it crosses itself at (100, 100). */
    private fun crossing(): List<InkPoint> {
        val corners = listOf(40f to 40f, 160f to 160f, 160f to 40f, 40f to 160f)
        val out = ArrayList<InkPoint>()
        for (k in 0 until corners.size - 1) {
            val (x0, y0) = corners[k]
            val (x1, y1) = corners[k + 1]
            for (i in 0 until 20) out += InkPoint(x0 + (x1 - x0) * i / 20, y0 + (y1 - y0) * i / 20, 0.5f, Float.NaN, Float.NaN, (k * 20 + i) * 8)
        }
        out += InkPoint(40f, 160f, 0.5f, Float.NaN, Float.NaN, 60 * 8)
        return out
    }

    /** Highlighter T2: where a highlight crosses itself it has the same color as where it does not. */
    @Test
    fun aSelfCrossingHighlightHasOneColor() {
        val c = controller()
        val highlight = draw(c, EditorTool.Highlighter, crossing())
        val b = dry(listOf(highlight))
        val once = b.getPixel(70, 70)
        val twice = b.getPixel(100, 100)
        assertTrue("no highlight at (70, 70)", once != Color.WHITE)
        val d = maxOf(kotlin.math.abs(Color.red(once) - Color.red(twice)), kotlin.math.abs(Color.green(once) - Color.green(twice)), kotlin.math.abs(Color.blue(once) - Color.blue(twice)))
        assertTrue("the crossing is darker: ${Integer.toHexString(twice)} against ${Integer.toHexString(once)}", d <= 3)
    }

    /**
     * Highlighter T3: on a light page a highlight is multiplied (darker than the paper), on a dark
     * page it is screened, so it is lighter than the paper and stays visible.
     */
    @Test
    fun aHighlightIsScreenedOnADarkPage() {
        val c = controller()
        val highlight = draw(c, EditorTool.Highlighter, wave())
        val x = (highlight.bbox.x + highlight.bbox.width / 2).toInt()
        fun brightness(p: Int) = Color.red(p) + Color.green(p) + Color.blue(p)
        val dark = PaperColors.argb("#1E2526FF")
        val onDark = dry(listOf(highlight), page = dark)
        val onWhite = dry(listOf(highlight))
        // The column through the middle of the stroke: somewhere in it the highlight is.
        val column = (highlight.bbox.y.toInt() until (highlight.bbox.y + highlight.bbox.height).toInt().coerceAtMost(SIZE - 1))
        assertTrue("the highlight is not lighter than the dark page", column.any { brightness(onDark.getPixel(x, it)) > brightness(dark) + 60 })
        assertTrue("the highlight is not darker than the white page", column.any { brightness(onWhite.getPixel(x, it)) < 3 * 255 - 30 })
    }

    companion object {
        const val SIZE = 200
    }
}
