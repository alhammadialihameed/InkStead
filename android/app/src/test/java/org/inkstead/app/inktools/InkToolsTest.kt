// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.inktools

import org.inkstead.app.editor.AnswerInk
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class InkToolsTest {
    @Test
    fun straightLinesSnapTo15Degrees() {
        val (x, y) = snapStraight(0f, 0f, 100f, 3f)
        assertEquals(100f, x, 0.2f)
        assertEquals(0f, y, 0.01f)
        val (dx, dy) = snapStraight(0f, 0f, 70f, 72f)
        assertEquals(dx, dy, 0.01f)
    }

    @Test
    fun aTwentyDegreeLineSnapsToFifteen() {
        // #336: the line StraightLineFingerTest writes (20°, a wobble), with the finger held from the first sample.
        val slope = Math.tan(Math.toRadians(20.0)).toFloat()
        val start = org.inkstead.app.ink.InkPoint(100f, 200f, 0.6f, -1f, Float.NaN, 0)
        val last = org.inkstead.app.ink.InkPoint(600f, 200f + 500f * slope + 6f * Math.sin(39.0).toFloat(), 0.6f, -1f, Float.NaN, 240)
        for (tail in listOf(straightTailOf(start, last, 2f), StubInkTools().straightTail(start, last, 2f))) {
            val end = tail.last()
            val deg = Math.toDegrees(Math.atan2((end.y - start.y).toDouble(), (end.x - start.x).toDouble()))
            assertEquals(15.0, deg, 0.05)
            assertTrue(tail.size > 200)
        }
    }

    @Test
    fun straightTailFollowsTheCoreRule() {
        // The core's straight_line_tail: snapped to 15° steps, a sample every step pt (at least two),
        // pressure from the last sample unless it has none, times rising to the pen's.
        val start = org.inkstead.app.ink.InkPoint(0f, 0f, 0.3f, 1.2f, 0.5f, 100)
        val last = org.inkstead.app.ink.InkPoint(10f, 0.4f, -1f, 1.0f, Float.NaN, 200)
        val tail = straightTailOf(start, last, 2f)
        assertEquals(5, tail.size)
        assertTrue(tail.all { it.y == 0f && it.pressure == 0.3f && it.azimuth == 0.5f && it.altitude == 1.0f })
        assertEquals(10f, tail.last().x, 0.01f)
        assertEquals(200, tail.last().tMs)
        assertEquals(listOf(120, 140, 160, 180, 200), tail.map { it.tMs })
        assertEquals(1, straightTailOf(start, last, 0f).size)
        assertEquals(StubInkTools().straightTail(start, last, 2f), tail)
    }

    @Test
    fun settingsRowsAndChoices() {
        val s = FingerModifiers()
        assertEquals(FingerModifiers.FILL, s.of("highlighter"))
        assertEquals(FingerModifiers.NOTHING, FingerModifiers.choices("lasso").last())
        assertEquals("pen", FingerModifiers.groupOf("softpaint"))
        assertNull(FingerModifiers.groupOf("tape"))
        assertEquals(FingerModifiers.FROM_CENTER, s.with("shapes", FingerModifiers.FROM_CENTER).shapes)
        // Without the core the highlighter draws straight lines instead of fills.
        val stub = StubInkTools()
        assertEquals(FingerModifiers.STRAIGHT_LINE, stub.behaviorFor(s, "highlighter", fingerDrawing = false, readMode = false))
        assertEquals(FingerModifiers.NOTHING, stub.behaviorFor(s, "ballpoint", fingerDrawing = true, readMode = false))
        assertEquals(FingerModifiers.NOTHING, stub.behaviorFor(s.copy(enabled = false), "eraser", fingerDrawing = false, readMode = false))
        assertTrue(FingerModifiers.wholeStroke(FingerModifiers.FILL))
    }

    @Test
    fun outlinesSplitIntoRings() {
        val flat = floatArrayOf(0f, 0f, 10f, 0f, 10f, 10f, Float.NaN, Float.NaN, 20f, 20f, 30f, 20f, 30f, 30f)
        val rings = outlineRings(flat)
        assertEquals(2, rings.size)
        assertEquals(20f, rings[1][0])
    }

    @Test
    fun keptAnswersBecomeStrokes() {
        val strokes = AnswerInk.strokes("12.5", 100f, 50f, 20f)
        // 1, 2, the point and 5: one stroke each.
        assertEquals(4, strokes.size)
        assertTrue(strokes.flatten().all { it.x >= 100f && it.y >= 50f && it.y <= 72f })
        assertEquals(LiveMathMode.Notebook, LiveMathMode.of("notebook"))
    }

    /** T1: turned on with nothing to read the handwriting, the app says so; off never needs a reader. */
    @Test
    fun liveMathNeedsAReaderOnlyWhenItIsOn() {
        assertTrue(liveMathNeedsReader(LiveMathMode.Page, canRead = false))
        assertTrue(liveMathNeedsReader(LiveMathMode.Notebook, canRead = false))
        assertFalse(liveMathNeedsReader(LiveMathMode.Off, canRead = false))
        assertFalse(liveMathNeedsReader(LiveMathMode.Page, canRead = true))
    }

    /** T4: a finger landing mid-stroke straightens it from that sample on; what was drawn before stays. */
    @Test
    fun aFingerLandingMidStrokeSwitchesFromThatSample() {
        val wavy = (0 until 40).map { i ->
            org.inkstead.app.ink.InkPoint(100f + i * 3f, 100f + kotlin.math.sin(i * 0.4f) * 4f, 0.5f, 1f, 0.5f, i * 8)
        }
        val out = straightenFrom(wavy, 20) { start, last -> straightTailOf(start, last, 0f) }
        assertEquals(wavy.subList(0, 21), out.subList(0, 21))
        assertEquals(22, out.size)
        // Almost level: snapped flat at the height where the finger landed.
        assertEquals(wavy[20].y, out.last().y, 0.001f)
        assertEquals(wavy.last().tMs, out.last().tMs)
        // At or past the last sample, and before the first, nothing changes.
        assertEquals(wavy, straightenFrom(wavy, 39) { _, _ -> error("no tail") })
        assertEquals(wavy, straightenFrom(wavy, -1) { _, _ -> error("no tail") })
    }
}
