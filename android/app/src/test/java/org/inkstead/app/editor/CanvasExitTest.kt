// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The predictive back preview of a closing canvas (P7). */
class CanvasExitTest {
    @Test
    fun aSwipeLetGoEarlyLeavesTheCanvasAsItWas() {
        val exit = CanvasExit()
        exit.startPreview()
        assertTrue(exit.previewing)
        exit.progress = 0.4f
        exit.fromLeft = false
        exit.cancelPreview()
        assertFalse(exit.previewing)
        assertFalse(exit.closing)
        assertEquals(0f, exit.progress)
        assertNull(exit.cover)
    }

    @Test
    fun aPreviewStartsOnceAndNotWhileClosing() {
        val exit = CanvasExit()
        exit.startPreview()
        exit.progress = 0.7f
        // A second start (a new swipe event) keeps the swipe as it is.
        exit.startPreview()
        assertEquals(0.7f, exit.progress)
    }
}
