// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.PI
import kotlin.math.hypot

class StrokeInputTest {

    @Test
    fun keepsEverySampleButExactDuplicates() {
        val input = StrokeInput()
        input.add(1f, 1f, 0.5f, 1f, 0f, 1000)
        input.add(1f, 1f, 0.5f, 1f, 0f, 1004)
        input.add(2f, 1f, 0.5f, 1f, 0f, 1008)
        assertEquals(2, input.points.size)
        assertEquals(0, input.points[0].tMs)
        assertEquals(8, input.points[1].tMs)
        assertEquals(4, input.toPolygon().size)
    }

    @Test
    fun predictionIsCappedAndNotStored() {
        val input = StrokeInput()
        for (i in 0..10) input.add(i * 5f, 0f, 0.5f, 1f, 0f, i * 4L)
        val tail = input.predict()
        assertTrue(tail.isNotEmpty())
        val last = input.points.last()
        val end = tail.last()
        assertTrue(end.x > last.x)
        assertTrue(hypot(end.x - last.x, end.y - last.y) <= PenDefaults.mm(3f) + 1e-3f)
        assertEquals(11, input.points.size)
    }

    @Test
    fun sharpTurnHalvesThePrediction() {
        val straight = StrokeInput()
        val turned = StrokeInput()
        for (i in 0..5) {
            straight.add(i * 0.5f, 0f, 0.5f, 1f, 0f, i * 4L)
            turned.add(i * 0.5f, 0f, 0.5f, 1f, 0f, i * 4L)
        }
        straight.add(3.0f, 0f, 0.5f, 1f, 0f, 24)
        turned.add(2.0f, 0f, 0.5f, 1f, 0f, 24)
        // Both use the velocity of the last 16 ms; the turned one is halved.
        val a = straight.predict().last().x - 3.0f
        val b = turned.predict().last().x - 2.0f
        assertEquals(2.5f, a, 1e-3f)
        assertEquals(0.625f, b, 1e-3f)
    }

    @Test
    fun tiltAndOrientationToAltitudeAndAzimuth() {
        val (alt, azi) = StrokeInput.altitudeAzimuth(0f, 0f)
        assertEquals((PI / 2).toFloat(), alt, 1e-5f)
        // Pointing up (orientation 0) is -y, which is 270 degrees from +x.
        assertEquals((3 * PI / 2).toFloat(), azi, 1e-5f)
        val (alt2, azi2) = StrokeInput.altitudeAzimuth((PI / 3).toFloat(), (PI / 2).toFloat())
        assertEquals((PI / 6).toFloat(), alt2, 1e-5f)
        assertEquals(0f, azi2, 1e-5f)
    }
}
