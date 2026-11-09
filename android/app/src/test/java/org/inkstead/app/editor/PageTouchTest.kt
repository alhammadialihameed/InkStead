// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The touch rules (ADR 0001, #179) as the page uses them, on the stub that follows the core. */
class PageTouchTest {
    private val model = StubPageTouchModel()

    private fun down(id: Long, pointer: TouchPointer, t: Double, x: Float = 100f, y: Float = 100f, radius: Float? = 8f, onObject: Boolean = false) =
        model.touch(id, pointer, TouchPhase.Down, x, y, radius, t, onObject)

    private fun move(id: Long, pointer: TouchPointer, t: Double, x: Float, y: Float, radius: Float? = 8f) =
        model.touch(id, pointer, TouchPhase.Move, x, y, radius, t, false)

    private fun up(id: Long, pointer: TouchPointer, t: Double, x: Float = 100f, y: Float = 100f) =
        model.touch(id, pointer, TouchPhase.Up, x, y, null, t, false)

    @Test
    fun aLoneFingerScrollsAndThePenDraws() {
        assertEquals(TouchMeaning.Scroll, down(1, TouchPointer.Finger, 0.0))
        assertEquals(TouchMeaning.Scroll, move(1, TouchPointer.Finger, 50.0, 100f, 200f))
        up(1, TouchPointer.Finger, 80.0)
        assertEquals(TouchMeaning.DrawingStroke, down(2, TouchPointer.Pen, 1000.0))
        // A mouse draws too (#197).
        up(2, TouchPointer.Pen, 1100.0)
        assertEquals(TouchMeaning.DrawingStroke, down(3, TouchPointer.Mouse, 2000.0))
    }

    @Test
    fun aFingerIsHeldOnlyWhileThePenWrites() {
        down(1, TouchPointer.Pen, 0.0)
        assertEquals(TouchMeaning.HeldFinger, down(2, TouchPointer.Finger, 10.0, x = 400f))
        assertEquals(400f to 100f, model.heldFinger)
        // A second finger is a palm, and fingers don't scroll meanwhile.
        assertEquals(TouchMeaning.Palm, down(3, TouchPointer.Finger, 20.0))
        assertTrue(model.scrollBlocked(30.0))
        up(1, TouchPointer.Pen, 100.0)
        up(2, TouchPointer.Finger, 110.0)
        up(3, TouchPointer.Finger, 110.0)
        // Just after the pen lifts a finger is still a palm; then it scrolls again.
        assertEquals(TouchMeaning.Palm, down(4, TouchPointer.Finger, 200.0))
        up(4, TouchPointer.Finger, 210.0)
        assertEquals(TouchMeaning.Scroll, down(5, TouchPointer.Finger, 1000.0))
        assertNull(model.heldFinger)
    }

    @Test
    fun aFingerRestingStillWhenThePenLandsIsHeld() {
        down(1, TouchPointer.Finger, 0.0)
        down(2, TouchPointer.Pen, 200.0)
        assertTrue(model.heldFinger != null)
    }

    @Test
    fun aPalmIsWideAndFollowsThePalmSize() {
        assertEquals(TouchMeaning.Palm, down(1, TouchPointer.Finger, 0.0, radius = 45f))
        up(1, TouchPointer.Finger, 10.0)
        model.setRules(PageTouchRules(palmRadius = 52f))
        assertEquals(TouchMeaning.Scroll, down(2, TouchPointer.Finger, 1000.0, radius = 45f))
        // A finger that grows into a palm leaves the scroll.
        assertEquals(TouchMeaning.Palm, move(2, TouchPointer.Finger, 1010.0, 100f, 101f, radius = 60f))
    }

    @Test
    fun withFingerDrawingOneFingerDrawsAndTheDoubleTapTakesTwo() {
        model.setRules(PageTouchRules(fingerDrawing = true))
        assertEquals(TouchMeaning.DrawingStroke, down(1, TouchPointer.Finger, 0.0))
        // A second finger scrolls with it.
        assertEquals(TouchMeaning.Scroll, down(2, TouchPointer.Finger, 10.0))
        assertEquals(2, model.doubleTapFingers)
        model.setRules(PageTouchRules())
        assertEquals(1, model.doubleTapFingers)
    }

    @Test
    fun tapsUndoRedoAndSwitchZoomUnlessThePenOrAPalmWasThere() {
        assertEquals(PageTapAction.Undo, model.tap(2, 1, 0.0, 100.0))
        assertEquals(PageTapAction.Redo, model.tap(3, 1, 0.0, 100.0))
        assertEquals(PageTapAction.SwitchZoom, model.tap(1, 2, 0.0, 100.0))
        model.setWhiteboard(true)
        assertEquals(PageTapAction.FitEverything, model.tap(1, 2, 0.0, 100.0))
        model.setWhiteboard(false)
        model.setRules(PageTouchRules(undoTap = false))
        assertEquals(PageTapAction.Nothing, model.tap(2, 1, 0.0, 100.0))
        model.setRules(PageTouchRules())
        // A tap while the pen writes or just after it is the hand, not a tap.
        down(1, TouchPointer.Pen, 1000.0)
        up(1, TouchPointer.Pen, 1100.0)
        assertEquals(PageTapAction.Nothing, model.tap(2, 1, 1150.0, 1250.0))
        assertEquals(PageTapAction.Undo, model.tap(2, 1, 2000.0, 2100.0))
    }

    @Test
    fun zoomStaysWithinTheLimitsAndADoubleTapGoesBack() {
        assertEquals(0.6f..4.8f, model.zoomLimits(1.2f, null))
        assertEquals(0.5f..4.8f, model.zoomLimits(1.2f, 0.5f))
        // From 2.0 to page width (1.2), then back to 2.0.
        assertEquals(1.2f, model.switchZoom(2.0f, 1.2f))
        assertEquals(2.0f, model.switchZoom(1.2f, 1.2f))
        model.setWhiteboard(true)
        assertEquals(0.1f..8f, model.zoomLimits(1.2f, null))
    }

    @Test
    fun inReadModeNothingDrawsAndThePenScrolls() {
        model.setRules(PageTouchRules(readMode = true, fingerDrawing = true))
        assertEquals(TouchMeaning.Scroll, down(1, TouchPointer.Pen, 0.0))
        assertFalse(model.wouldDraw(TouchPointer.Pen, null, 10.0))
    }

    @Test
    fun aFingerThatRestsBecomesALongPressAndAQuickTapOnAnObjectActs() {
        down(1, TouchPointer.Finger, 0.0)
        assertFalse(model.longPress(300.0))
        assertTrue(model.longPress(600.0))
        up(1, TouchPointer.Finger, 700.0)
        down(2, TouchPointer.Finger, 1000.0, onObject = true)
        assertEquals(TouchMeaning.ObjectTap, up(2, TouchPointer.Finger, 1100.0))
    }

    @Test
    fun withoutTheCoreTheStubIsUsed() {
        assertNull(PageTouches.load(coreIsNative = false))
        assertTrue(PageTouches.newModel() is PageTouchModel)
    }
}
