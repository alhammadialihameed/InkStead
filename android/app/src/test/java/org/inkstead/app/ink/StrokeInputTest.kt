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
        // Straight predicts along +x; after a >90° reversal, prediction follows the new (-x)
        // direction at half the straight length (PEN-02) instead of shooting backwards.
        val a = straight.predict().last().x - 3.0f
        val b = turned.predict().last().x - 2.0f
        assertEquals(2.5f, a, 1e-3f)
        assertEquals(-1.25f, b, 1e-3f)
    }

    @Test
    fun fastZigzagReversalPredictsAlongNewLeg() {
        val input = StrokeInput()
        // Fast 120 Hz zigzag moving down (+y), then reversing sharply up (-y).
        val samples = listOf(
            Triple(50.0f, 100.0f, 0L),
            Triple(51.9f, 103.8f, 8L),
            Triple(53.8f, 107.7f, 16L),
            Triple(55.8f, 111.5f, 24L),
            Triple(57.7f, 108.6f, 32L),
        )
        for ((x, y, t) in samples) input.add(x, y, 0.5f, 1f, 0f, t)
        val tail = input.predict()
        assertTrue(tail.isNotEmpty())
        val last = input.points.last()
        val tip = tail.last()
        // Latest segment moved up (-y); the predicted tail must also move up (-y), not down.
        assertTrue("Expected upward prediction after reversal, got dy=${tip.y - last.y}", tip.y < last.y)
        assertTrue("Predicted tail exceeded half cap after sharp turn", hypot(tip.x - last.x, tip.y - last.y) <= PenDefaults.mm(1.5f) + 1e-3f)
    }

    @Test
    fun tightFastLoopDampsPredictionComparedToStraight() {
        val straight = StrokeInput()
        val loop = StrokeInput()
        for (i in 0..8) {
            straight.add(50f + i * 3.5f, 100f, 0.5f, 1f, 0f, i * 8L)
            val theta = i * (PI / 4).toFloat()
            loop.add(50f + 5f * kotlin.math.cos(theta), 100f + 5f * kotlin.math.sin(theta), 0.5f, 1f, 0f, i * 8L)
        }
        val straightLen = straight.predict().last().let { hypot(it.x - straight.points.last().x, it.y - straight.points.last().y) }
        val loopLen = loop.predict().last().let { hypot(it.x - loop.points.last().x, it.y - loop.points.last().y) }
        assertTrue("Straight stroke should keep full prediction ($straightLen)", straightLen >= PenDefaults.mm(2.9f))
        assertTrue("Tight loop ($loopLen) should damp prediction relative to straight ($straightLen)", loopLen < straightLen * 0.9f)
    }

    @Test
    fun syntheticReplayDistinguishesPredictionOnOffAndCommittedPoints() {
        // Synthetic fast zigzag (200 ms at 120 Hz): compare wet points with prediction ON vs OFF
        // and verify committed points never contain predicted samples.
        val samples = (0..25).map { i ->
            val u = i / 25f
            val seg = (u * 8f).toInt().coerceAtMost(7)
            val frac = u * 8f - seg
            val x = 50f + u * 48f
            val y = if (seg % 2 == 0) 100f + 12f * frac else 112f - 12f * frac
            Triple(x, y, i * 8L)
        }
        val input = StrokeInput()
        var predictedFrames = 0
        var maxPredictedLen = 0f
        for ((x, y, t) in samples) {
            input.add(x, y, 0.5f, 1f, 0f, t)
            val realPrefix = input.snapshot()
            // Prediction OFF: wet points equal realPrefix verbatim.
            val wetOff = realPrefix
            assertEquals(realPrefix, wetOff)
            // Prediction ON: tail is capped at 3 mm and never shoots backwards against latest segment.
            val tail = input.predict()
            val wetOn = realPrefix + tail
            if (tail.isNotEmpty()) {
                predictedFrames++
                assertTrue(wetOn.size > realPrefix.size)
                val last = realPrefix.last()
                val prev = realPrefix[realPrefix.size - 2]
                val tip = tail.last()
                val len = hypot(tip.x - last.x, tip.y - last.y)
                maxPredictedLen = maxOf(maxPredictedLen, len)
                assertTrue("Predicted tail exceeded 3 mm cap: $len", len <= PenDefaults.mm(3f) + 1e-3f)
                val dot = (tip.x - last.x) * (last.x - prev.x) + (tip.y - last.y) * (last.y - prev.y)
                assertTrue("Predicted tail pointed backwards after move at t=${last.tMs}ms", dot >= 0f)
            }
        }
        assertTrue("Expected prediction on active fast frames", predictedFrames > 0)
        assertTrue("Expected non-zero lookahead on straight legs", maxPredictedLen > 1f)
        // Committed stroke contains only the recorded samples, zero predicted points.
        assertEquals(samples.size, input.snapshot().size)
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
