// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.RulerPose
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The ruler's moves on screen (docs/spec/tools/ruler.md T5, T7), without Android. */
class RulerRulesTest {
    private val screen = InkRect(0f, 0f, 800f, 1000f)

    @Test
    fun theRulerKeepsTwoCentimetresOnEachSide() {
        val start = RulerPose("ruler", 200f, 400f, 0f)
        // A move on screen is left alone.
        val moved = start.copy(x = 300f)
        assertEquals(moved, RulerMath.limited(start, moved, screen))
        for ((dx, dy) in listOf(3000f to 0f, -3000f to 0f, 0f to 3000f, 0f to -3000f)) {
            val kept = RulerMath.limited(start, start.copy(x = start.x + dx, y = start.y + dy), screen)
            val (w, h) = RulerMath.visibleSize(RulerMath.outline(kept), screen)
            assertTrue("$dx, $dy: $w x $h", RulerMath.showsEnough(kept, screen))
            assertEquals("$dx, $dy: more than 2 cm stayed", RulerMath.KEEP_VISIBLE, if (dx != 0f) w else h, 1f)
        }
        // Turned, and the set square and protractor too.
        for (pose in listOf(start.copy(angleDeg = 30f), start.copy(kind = "setsquare"), start.copy(kind = "protractor", x = 400f))) {
            val kept = RulerMath.limited(pose, pose.copy(x = pose.x + 3000f), screen)
            assertTrue(pose.kind, RulerMath.showsEnough(kept, screen))
        }
    }

    @Test
    fun aRulerOffScreenAfterAZoomMayComeBack() {
        val off = RulerPose("ruler", 5000f, 400f, 0f)
        val back = off.copy(x = 4000f)
        assertEquals(back, RulerMath.limited(off, back, screen))
    }

    @Test
    fun aTypedAngleReadsCommasDegreesAndEasternDigits() {
        assertEquals(37.5f, RulerMath.typedAngle("37.5")!!, 0.001f)
        assertEquals(37.5f, RulerMath.typedAngle(" 37,5° ")!!, 0.001f)
        assertEquals(37.5f, RulerMath.typedAngle("٣٧٫٥")!!, 0.001f)
        assertEquals(330f, RulerMath.typedAngle("-30")!!, 0.001f)
        assertEquals(12.3f, RulerMath.typedAngle("12.34")!!, 0.001f)
        assertNull(RulerMath.typedAngle("steep"))
        assertNull(RulerMath.typedAngle(""))
    }
}
