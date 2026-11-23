// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.ink.CanvasPage
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.PenStyle
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeView
import org.junit.After
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import java.nio.ByteBuffer

/**
 * The watercolor brush on screen against the core's reference render (PEN-34 T5): the same stroke
 * drawn by [WatercolorRenderer] differs from `watercolor_reference` in under 2 % of its pixels,
 * dry and wet, with and without the paper. Skipped with the stub core.
 */
@RunWith(AndroidJUnit4::class)
class WatercolorRenderTest {

    private lateinit var base: File
    private lateinit var page: CanvasPage

    @Before
    fun setUp() {
        val core = CoreBridge.core
        assumeTrue("needs the native core", core.isNative)
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        base = File(context.cacheDir, "watercolor-${System.nanoTime()}")
        val root = File(base, "lib").apply { mkdirs() }
        val data = File(base, "data").apply { mkdirs() }
        val lib = core.openLibraryWith(root.path, data.path, core.newDeviceId())
        val nb = lib.openNotebook(lib.createNotebook("Watercolor").id)
        val handle = nb.openPage(nb.pages().first().id)
        page = CanvasBridge.support.page(handle) ?: error("no canvas page")
    }

    @After
    fun tearDown() {
        if (::base.isInitialized) base.deleteRecursively()
    }

    private fun stroke(wetness: Float, texture: Boolean): StrokeView {
        val pts = (0..60).map { i -> InkPoint(40f + i * 3f, 80f + 20f * kotlin.math.sin(i / 9f), 0.5f, Float.NaN, Float.NaN, i * 8) }
        val style = PenStyle(PenTool.Watercolor, "#286EC8FF", 24f, wetness = wetness, texture = texture)
        return page.commit(style, pts, org.inkstead.app.ink.CommitOptions()).change.added.single()
    }

    private fun diff(wetness: Float, texture: Boolean): Float {
        val view = stroke(wetness, texture)
        val scale = 2f
        val x = 0f
        val y = 30f
        val w = 520
        val h = 200
        val reference = page.watercolorReference(view.id, x, y, w, h, scale, false)
        assertNotNull(reference)
        WatercolorRenderer.prefetch(listOf(view), page, CanvasBridge.support.geometry, dark = false, eInk = false)
        val paint = WatercolorRenderer.paintOf(view)
        assertNotNull(paint)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.drawColor(0xFFFFFFFF.toInt())
        canvas.scale(scale, scale)
        canvas.translate(-x, -y)
        val layer = CanvasLayer(layers = listOf(LayerDraw(1f, listOf(SceneRenderer.renderStroke(view)))))
        CanvasPainter.drawStroke(canvas, SceneRenderer.renderStroke(view), layer, faded = false, highlighter = Paint(), eraseLayer = false, scale = scale)
        val ours = ByteArray(w * h * 4)
        bitmap.copyPixelsToBuffer(ByteBuffer.wrap(ours))
        return CanvasBridge.support.geometry.watercolorImageDiff(ours, reference!!, 24)
    }

    @Test
    fun aMediumStrokeOnPaperMatchesTheCore() {
        val d = diff(0.5f, texture = true)
        assertTrue("differs in ${d * 100} % of the pixels", d < 0.02f)
    }

    @Test
    fun dryAndWetStrokesWithoutPaperMatchTheCore() {
        for (w in listOf(0f, 1f)) {
            val d = diff(w, texture = false)
            assertTrue("wetness $w differs in ${d * 100} % of the pixels", d < 0.02f)
        }
    }
}
