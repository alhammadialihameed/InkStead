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
    fun trackerFollowsTheCoreRules() {
        val t = StubModifierTracker()
        // A palm never counts (PEN-31).
        assertEquals(FingerVerdict.Ignore, t.fingerDown(1, 0f, 0f, 40f, onPage = true))
        // A touch on a toolbar is a gesture.
        assertEquals(FingerVerdict.Gesture, t.fingerDown(2, 0f, 0f, 5f, onPage = false))
        assertEquals(FingerVerdict.Modifier, t.fingerDown(3, 100f, 100f, 5f, onPage = true))
        assertEquals(100f to 100f, t.heldAt())
        // Only one finger counts.
        assertEquals(FingerVerdict.Gesture, t.fingerDown(4, 200f, 200f, 5f, onPage = true))
        assertEquals(FingerVerdict.Modifier, t.fingerMove(3, 106f, 104f))
        // Past 10 pt it becomes a normal gesture.
        assertEquals(FingerVerdict.Gesture, t.fingerMove(3, 115f, 100f))
        assertFalse(t.isHeld)
        assertEquals(FingerVerdict.Gesture, t.fingerUp(3))
        assertEquals(FingerVerdict.Modifier, t.fingerDown(5, 0f, 0f, null, onPage = true))
        assertEquals(FingerVerdict.Released, t.fingerUp(5))
        assertNull(t.heldAt())
    }

    @Test
    fun straightLinesSnapTo15Degrees() {
        val (x, y) = snapStraight(0f, 0f, 100f, 3f)
        assertEquals(100f, x, 0.2f)
        assertEquals(0f, y, 0.01f)
        val (dx, dy) = snapStraight(0f, 0f, 70f, 72f)
        assertEquals(dx, dy, 0.01f)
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
}
