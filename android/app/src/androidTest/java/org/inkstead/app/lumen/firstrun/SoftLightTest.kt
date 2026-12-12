// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.firstrun

import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Canvas
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.drawscope.CanvasDrawScope
import androidx.compose.ui.graphics.toPixelMap
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.LayoutDirection
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** The welcome's lights fade out without a ring where they end. */
@RunWith(AndroidJUnit4::class)
class SoftLightTest {
    @Test
    fun theLightLeavesNoRingAtItsEdge() {
        val image = ImageBitmap(200, 200)
        CanvasDrawScope().draw(Density(1f), LayoutDirection.Ltr, Canvas(image), Size(200f, 200f)) {
            softLight(Color.Blue, Color.Black, Offset(100f, 100f), 80f, 0f to 0.7f, 1f to 0f)
        }
        val pixels = image.toPixelMap()
        assertTrue("the light is there", pixels[100, 100].alpha > 0.6f)
        for (x in 0 until 200) for (y in 0 until 200) {
            val far = Offset(x + 0.5f - 100f, y + 0.5f - 100f).getDistance()
            // The fade is down to 2.6 % at 77 px; the ring was up to a quarter of the full color, at 80 px.
            if (far > 77f) assertTrue("($x, $y), $far px out: ${pixels[x, y].alpha}", pixels[x, y].alpha < 0.04f)
        }
    }
}
