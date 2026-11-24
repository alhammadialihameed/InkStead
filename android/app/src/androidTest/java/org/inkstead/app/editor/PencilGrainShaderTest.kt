// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Path
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PencilGrain
import org.inkstead.app.ink.PencilGrainShader
import org.inkstead.app.ink.WetPencilGrain
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test
import org.junit.runner.RunWith

/** The pencil's grain on the canvas (pencil T3): each 0.5 pt cell shows the core's grain for it. */
@RunWith(AndroidJUnit4::class)
class PencilGrainShaderTest {
    @Test
    fun eachCellShowsItsGrain() {
        val box = InkRect(10f, 20f, 20f, 12f)
        val shader = PencilGrainShader.forStroke("s-grain", box)
        assertNotNull(shader)
        // Two pixels per pt: one pixel per cell, as the canvas draws page points.
        val bitmap = Bitmap.createBitmap(80, 80, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(2f, 2f)
        val paint = Paint().apply { color = Color.BLACK; this.shader = shader; isFilterBitmap = false }
        canvas.drawRect(box.x, box.y, box.x + box.width, box.y + box.height, paint)
        val seed = PencilGrain.seed("s-grain")
        for ((x, y) in listOf(12.25 to 22.25, 20.75 to 25.25, 28.25 to 30.75, 15.75 to 21.25, 25.25 to 28.25)) {
            val expected = PencilGrain.at(seed, x, y)
            val alpha = Color.alpha(bitmap.getPixel((x * 2).toInt(), (y * 2).toInt())) / 255f
            assertEquals("cell at ($x, $y)", expected, alpha, 0.03f)
        }
    }

    @Test
    fun aStrokeTooBigForAGrainImageIsFilledPlainly() {
        assertEquals(null, PencilGrainShader.forStroke("s-big", InkRect(0f, 0f, 2000f, 2000f)))
    }

    /**
     * The wet pencil (pencil T3): a band across the border of two grain blocks shows each cell's
     * grain on both sides, with no seam, as the kept stroke will.
     */
    @Test
    fun theWetPencilShowsEachCellsGrainAcrossBlocks() {
        val grain = WetPencilGrain(PencilGrain.seed("s-wet"))
        val bitmap = Bitmap.createBitmap(200, 80, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(2f, 2f)
        val band = Path().apply { addRect(50f, 10f, 90f, 30f, Path.Direction.CW) }
        // The UI thread makes the grain the samples reach; the frame then only draws.
        val samples = listOf(sample(52f, 20f), sample(88f, 20f))
        grain.prepare(samples, samples.size, 4f)
        grain.draw(canvas, band, Color.BLACK)
        assertEquals(2, grain.blockCount)
        val seed = PencilGrain.seed("s-wet")
        for ((x, y) in listOf(55.25 to 12.25, 63.75 to 20.25, 64.25 to 20.25, 80.75 to 28.75)) {
            val expected = PencilGrain.at(seed, x, y)
            val alpha = Color.alpha(bitmap.getPixel((x * 2).toInt(), (y * 2).toInt())) / 255f
            assertEquals("cell at ($x, $y)", expected, alpha, 0.03f)
        }
        // Outside the band nothing is drawn.
        assertEquals(0, Color.alpha(bitmap.getPixel(2 * 40, 2 * 20)))
    }

    private fun sample(x: Float, y: Float) = InkPoint(x, y, 0.5f, Float.NaN, Float.NaN, 0)

    /** Counts the paths drawn on it. */
    private class CountingCanvas(bitmap: Bitmap) : Canvas(bitmap) {
        var paths = 0
        override fun drawPath(path: Path, paint: Paint) {
            paths++
            super.drawPath(path, paint)
        }
    }

    /**
     * #431's follow-up: the wet pencil draws its outline once per frame however many grain blocks it
     * crosses (it drew it once per block before), and a frame on paper it has reached makes no block.
     */
    @Test
    fun theWetPencilDrawsItsOutlineOncePerFrame() {
        val grain = WetPencilGrain(PencilGrain.seed("s-wet"))
        val bitmap = Bitmap.createBitmap(500, 120, Bitmap.Config.ARGB_8888)
        val canvas = CountingCanvas(bitmap)
        canvas.scale(2f, 2f)
        // Across four blocks (0 to 250 pt).
        val band = Path().apply { addRect(5f, 10f, 245f, 30f, Path.Direction.CW) }
        val samples = listOf(sample(10f, 20f), sample(240f, 20f))
        grain.prepare(samples, samples.size, 4f)
        grain.draw(canvas, band, Color.BLACK)
        assertEquals(1, canvas.paths)
        assertEquals(4, grain.blockCount)
        grain.prepare(samples, samples.size, 4f)
        // A new frame starts from a clear wet layer, as SceneRenderer clears it. Drawn over the first
        // frame, a cell of 0.884 read 1 - 0.116² = 0.984 (the phone gate's failure).
        bitmap.eraseColor(Color.TRANSPARENT)
        grain.draw(canvas, band, Color.BLACK)
        assertEquals(2, canvas.paths)
        assertEquals(4, grain.blockCount)
        val seed = PencilGrain.seed("s-wet")
        for ((x, y) in listOf(5.25 to 10.25, 130.75 to 20.25, 200.25 to 29.75)) {
            val alpha = Color.alpha(bitmap.getPixel((x * 2).toInt(), (y * 2).toInt())) / 255f
            assertEquals("cell at ($x, $y)", PencilGrain.at(seed, x, y), alpha, 0.03f)
        }
    }
}

