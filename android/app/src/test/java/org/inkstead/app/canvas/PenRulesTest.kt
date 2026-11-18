// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import android.view.HapticFeedbackConstants
import android.view.MotionEvent
import org.inkstead.app.ink.PenDefaults
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The pen's own rules on Android (docs/spec/tools/pen.md): a pointer taken back (T4) and the hover tip (T6). */
class PenRulesTest {

    @Test
    fun aPointerTheSystemTakesBackIsCancelled() {
        assertTrue(CancelledPointer.isCancelled(MotionEvent.ACTION_CANCEL, 0, 30))
        assertTrue(CancelledPointer.isCancelled(MotionEvent.ACTION_POINTER_UP, MotionEvent.FLAG_CANCELED, 33))
        assertTrue(CancelledPointer.isCancelled(MotionEvent.ACTION_UP, MotionEvent.FLAG_CANCELED, 35))
        // Before Android 13 there is no such flag; a plain lift keeps its stroke.
        assertFalse(CancelledPointer.isCancelled(MotionEvent.ACTION_UP, MotionEvent.FLAG_CANCELED, 32))
        assertFalse(CancelledPointer.isCancelled(MotionEvent.ACTION_UP, 0, 35))
        assertFalse(CancelledPointer.isCancelled(MotionEvent.ACTION_POINTER_UP, 0, 35))
        assertFalse(CancelledPointer.isCancelled(MotionEvent.ACTION_MOVE, MotionEvent.FLAG_CANCELED, 35))
    }

    @Test
    fun theHoverTipIsAsWideAsTheLineAt50100And400Percent() {
        val density = 2.625f
        // A 3 mm pen; 100 % is one pt to one dp.
        val width = 3f * PenDefaults.PT_PER_MM
        for (zoom in listOf(0.5f, 1f, 4f)) {
            val scale = zoom * density
            val dot = HoverPreview.dot(10f, 20f, width, 0x99000000.toInt(), scale, density)
            assertEquals("at ${zoom * 100} %", width * scale, 2 * dot.radiusPx * density, 0.001f)
            assertFalse("at ${zoom * 100} % the tip is a ring", dot.ring)
            assertEquals(10f, dot.x, 0f)
            assertEquals(20f, dot.y, 0f)
        }
        // A hairline at 50 % would vanish under the pen: it shows as a small ring.
        val thin = HoverPreview.dot(0f, 0f, 0.3f, 0, 0.5f * density, density)
        assertEquals(HoverPreview.MIN_RADIUS_DP, thin.radiusPx, 0f)
        assertTrue(thin.ring)
    }

    /** Shapes T1: the snap uses the system's confirm haptic, which the person's setting can turn off. */
    @Test
    fun aShapeSnapUsesTheSystemsConfirmHaptic() {
        assertEquals(HapticFeedbackConstants.GESTURE_THRESHOLD_ACTIVATE, ShapeSnapHaptic.constant(34))
        assertEquals(HapticFeedbackConstants.CONFIRM, ShapeSnapHaptic.constant(30))
        assertEquals(HapticFeedbackConstants.CLOCK_TICK, ShapeSnapHaptic.constant(29))
    }
}
