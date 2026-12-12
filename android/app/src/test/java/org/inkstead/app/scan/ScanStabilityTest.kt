// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import java.io.File
import org.junit.Assert.*
import org.junit.Test

class ScanStabilityTest {
    private val gate = ScanStability()
    private val page = ScanQuad.WHOLE

    @Test fun requiresContinuousSharpFramesAndMovementToRearm() {
        for (i in 0L..6) assertFalse(gate.ready(page, true, i * 140))
        assertFalse(gate.ready(page, false, 980))
        for (i in 10L..16) assertFalse(gate.ready(page, true, i * 140))
        assertTrue(gate.ready(page, true, 2380))
        gate.captured(page)
        gate.reset()
        assertFalse(gate.ready(null, false, 2600))
        for (i in 20L..32) assertFalse(gate.ready(page, true, i * 140))
        val moved = page.move(0, 0.1f, 0.1f)
        for (i in 33L..40) assertFalse(gate.ready(moved, true, i * 140))
        assertTrue(gate.ready(moved, true, 41 * 140L))
    }

    @Test fun manualCaptureWithoutAnOutlineDoesNotImmediatelyRepeat() {
        gate.captured(null)
        for (i in 0L..12) assertFalse(gate.ready(page, true, i * 150))
        assertTrue(gate.waitingForMovement)
    }

    @Test fun slowDriftAndGapsResetTimer() {
        for (i in 0L..15) assertFalse(gate.ready(page.move(0, i * 0.005f, 0f), true, i * 150))
        assertFalse(gate.ready(page, true, 4000))
        assertFalse(gate.ready(page, true, 5100))
    }

    @Test fun presetsAndFold() {
        val flow = ScanFlow(ScanOrigin.Library(""), File("unused"), smartScan = true)
        flow.chooseMode(ScanMode.Whiteboard)
        assertEquals(ScanFilter.Colour, flow.cameraFilter)
        flow.chooseMode(ScanMode.Book)
        assertEquals(ScanFilter.Original, flow.cameraFilter)
        val (left, right) = page.splitAt(0.48f)
        assertEquals(left.corners[1], right.corners[0])
        assertEquals(left.corners[2], right.corners[3])
        assertTrue(CropMath.usable(left) && CropMath.usable(right))
    }
}
