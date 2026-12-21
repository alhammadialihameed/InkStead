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

    /**
     * #247: a finger that creeps up from (x, y) by [ptPer50ms] every 50 ms from [fromMs] to
     * [toMs], asking for a long press after each move from 500 ms, as the page does. Returns the
     * meanings and whether a long press was given.
     */
    private fun creep(x: Float, y: Float, ptPer50ms: Float, fromMs: Double, toMs: Double): Pair<List<TouchMeaning>, Boolean> {
        val meanings = ArrayList<TouchMeaning>()
        var pressed = false
        var t = fromMs
        var dy = 0f
        while (t + 50.0 <= toMs) {
            t += 50.0
            dy += ptPer50ms
            meanings += move(1, TouchPointer.Finger, t, x, y - dy)
            if (t >= 500.0) pressed = pressed || model.longPress(t + 5.0)
        }
        return meanings to pressed
    }

    @Test
    fun aSlowStartScrollsAndNeverBecomesALongPress() {
        down(1, TouchPointer.Finger, 0.0, x = 300f, y = 500f, onObject = true)
        val (meanings, pressed) = creep(300f, 500f, 0.75f, 0.0, 900.0)
        assertFalse("a slow start became a long press", pressed)
        assertTrue(meanings.toString(), meanings.all { it == TouchMeaning.Scroll })
        assertEquals(TouchMeaning.Scroll, up(1, TouchPointer.Finger, 1000.0, 300f, 380f))
    }

    @Test
    fun aSlightHoldThenAScrollIsAScroll() {
        for (speed in listOf(10f, 0.75f)) {
            val model = StubPageTouchModel()
            model.touch(1, TouchPointer.Finger, TouchPhase.Down, 300f, 500f, 8f, 0.0, true)
            model.touch(1, TouchPointer.Finger, TouchPhase.Move, 300.5f, 500f, 8f, 120.0, false)
            model.touch(1, TouchPointer.Finger, TouchPhase.Move, 300f, 500.5f, 8f, 250.0, false)
            var pressed = false
            var t = 300.0
            var dy = 0f
            while (t + 50.0 <= 1100.0) {
                t += 50.0
                dy += speed
                assertEquals(TouchMeaning.Scroll, model.touch(1, TouchPointer.Finger, TouchPhase.Move, 300f, 500f - dy, 8f, t, false))
                if (t >= 500.0) pressed = pressed || model.longPress(t + 5.0)
            }
            assertFalse("a slight hold then $speed pt per 50 ms became a long press", pressed)
            assertEquals(TouchMeaning.Scroll, model.touch(1, TouchPointer.Finger, TouchPhase.Up, 300f, 350f, null, 1150.0, false))
        }
    }

    @Test
    fun aFingerStartingToScrollIsNotHeldWhenThePenLands() {
        down(1, TouchPointer.Finger, 0.0, x = 400f, y = 600f)
        creep(400f, 600f, 1.25f, 0.0, 200.0)
        assertEquals(TouchMeaning.DrawingStroke, down(2, TouchPointer.Pen, 205.0))
        assertEquals(TouchMeaning.Scroll, move(1, TouchPointer.Finger, 215.0, 400f, 594f))
        assertNull("the scrolling finger became the held finger", model.heldFinger)
    }

    @Test
    fun aFingerRestingStillWhenThePenLandsIsHeld() {
        down(1, TouchPointer.Finger, 0.0)
        // Far from the pen: next to it, it would be the writing hand's palm (PEN-31).
        down(2, TouchPointer.Pen, 200.0, x = 500f, y = 500f)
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
    }

    @Test
    fun theWritingHandsPalmIsNeverTheHeldFinger() {
        model.setRules(PageTouchRules(writingHand = org.inkstead.app.ui.WritingHand.Right))
        down(1, TouchPointer.Pen, 0.0, x = 400f, y = 400f)
        // A small resting palm to the right of the pen, as the core's rule.
        assertEquals(TouchMeaning.Palm, down(2, TouchPointer.Finger, 50.0, x = 520f, y = 470f))
        assertNull(model.heldFinger)
        // A finger on the other side still holds.
        assertEquals(TouchMeaning.HeldFinger, down(3, TouchPointer.Finger, 60.0, x = 150f, y = 400f))
    }

    @Test
    fun aPalmRestingWhenThePenLandsIsAPalmAndALeftHandMirrors() {
        model.setRules(PageTouchRules(writingHand = org.inkstead.app.ui.WritingHand.Left))
        down(1, TouchPointer.Finger, 0.0, x = 200f, y = 500f)
        down(2, TouchPointer.Pen, 300.0, x = 400f, y = 400f)
        assertNull("the left hand's palm became the held finger", model.heldFinger)
        assertTrue(model.scrollBlocked(310.0))
    }

    @Test
    fun aHeldFingerLetsGoAndItsIdIsKnownUntilItLifts() {
        down(1, TouchPointer.Finger, 0.0)
        down(2, TouchPointer.Pen, 200.0, x = 500f, y = 500f)
        assertTrue(model.heldFinger != null)
        assertTrue(model.letGoHeldFinger(300.0))
        assertNull(model.heldFinger)
        assertFalse(model.letGoHeldFinger(310.0))
        assertEquals(listOf(1L, 2L), model.downIds.sorted())
        model.touch(1, TouchPointer.Finger, TouchPhase.Cancel, 100f, 100f, null, 400.0, false)
        assertEquals(listOf(2L), model.downIds)
    }

    @Test
    fun withoutAHandThePalmAreaIsOnBothSidesAndTheLittleFingerCounts() {
        down(1, TouchPointer.Pen, 0.0, x = 500f, y = 300f)
        assertEquals(TouchMeaning.Palm, down(2, TouchPointer.Finger, 20.0, x = 380f, y = 400f))
        assertEquals(TouchMeaning.HeldFinger, down(3, TouchPointer.Finger, 30.0, x = 100f, y = 600f))
        val right = StubPageTouchModel()
        right.setRules(PageTouchRules(writingHand = org.inkstead.app.ui.WritingHand.Right))
        right.touch(1, TouchPointer.Pen, TouchPhase.Down, 300f, 300f, null, 0.0, false)
        assertEquals(TouchMeaning.Palm, right.touch(2, TouchPointer.Finger, TouchPhase.Down, 295f, 380f, 8f, 20.0, false))
    }

    @Test
    fun withoutAHandAFingerLevelWithThePenStillHolds() {
        down(1, TouchPointer.Finger, 0.0, x = 49f, y = 320f)
        down(2, TouchPointer.Pen, 80.0, x = 156f, y = 320f)
        assertTrue(model.heldFinger != null)
    }

    @Test
    fun aPenGrazingTheGlassDuringAScrollNeverFreezesIt() {
        // #182: the fingers that scroll stay a scroll when the pen touches down next to them.
        model.setRules(PageTouchRules(writingHand = org.inkstead.app.ui.WritingHand.Right))
        down(1, TouchPointer.Finger, 0.0, x = 400f, y = 500f)
        move(1, TouchPointer.Finger, 40.0, 400f, 470f)
        move(1, TouchPointer.Finger, 70.0, 400f, 440f)
        down(2, TouchPointer.Pen, 80.0, x = 380f, y = 400f)
        up(2, TouchPointer.Pen, 100.0, x = 381f, y = 400f)
        assertEquals(TouchMeaning.Scroll, move(1, TouchPointer.Finger, 110.0, 400f, 410f))
        assertFalse("the scroll froze", model.scrollBlocked(401.0))
    }
}
