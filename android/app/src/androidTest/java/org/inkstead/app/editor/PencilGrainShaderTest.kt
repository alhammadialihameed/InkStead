// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PencilGrain
import org.inkstead.app.ink.PencilGrainShader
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
}
