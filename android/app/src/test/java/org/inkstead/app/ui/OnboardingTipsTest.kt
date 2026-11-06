// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Flow 11: the writing hand, the first run's steps and the contextual tips. */
class OnboardingTipsTest {
    private class Store {
        val map = HashMap<String, String>()
        fun tips(session: TipSession) = Tips({ map[it] }, { k, v -> map[k] = v }, session)
    }

    @Test
    fun writingHandIsStoredAndNotSetMeansTheOldLayout() {
        WritingHand.entries.forEach { assertEquals(it, WritingHand.fromStored(it.stored)) }
        assertNull(WritingHand.fromStored(null))
        assertNull(WritingHand.fromStored(""))
        // Not set: the panel stays at the start of the reading direction, pop-ups in the middle.
        assertFalse(HandSides.panelOnRight(null, rtl = false))
        assertTrue(HandSides.panelOnRight(null, rtl = true))
        assertFalse(HandSides.panelAtEnd(null, rtl = false))
        assertFalse(HandSides.panelAtEnd(null, rtl = true))
        assertEquals(PopoverSide.Center, HandSides.popover(null))
    }

    @Test
    fun whatOpensBesideThePageMovesAwayFromTheHandOnThePhysicalSide() {
        // Right hand: the panel on the left, in English and in Arabic.
        assertFalse(HandSides.panelOnRight(WritingHand.Right, rtl = false))
        assertFalse(HandSides.panelOnRight(WritingHand.Right, rtl = true))
        assertFalse(HandSides.panelAtEnd(WritingHand.Right, rtl = false))
        assertTrue(HandSides.panelAtEnd(WritingHand.Right, rtl = true))
        assertEquals(PopoverSide.Left, HandSides.popover(WritingHand.Right))
        // Left hand: the panel on the right.
        assertTrue(HandSides.panelOnRight(WritingHand.Left, rtl = false))
        assertTrue(HandSides.panelOnRight(WritingHand.Left, rtl = true))
        assertTrue(HandSides.panelAtEnd(WritingHand.Left, rtl = false))
        assertFalse(HandSides.panelAtEnd(WritingHand.Left, rtl = true))
        assertEquals(PopoverSide.Right, HandSides.popover(WritingHand.Left))
    }

    @Test
    fun aPalmRightOfThePenSuggestsTheRightHand() {
        assertEquals(WritingHand.Right, PalmGuess.hand(penX = 200f, palmX = 320f))
        assertEquals(WritingHand.Left, PalmGuess.hand(penX = 200f, palmX = 60f))
    }

    @Test
    fun stepLabelsAndSkips() {
        assertEquals(1 to 3, FirstRunSteps.label(FirstRunStep.Welcome, withSync = true))
        assertEquals(1 to 3, FirstRunSteps.label(FirstRunStep.Library, withSync = true))
        assertEquals(2 to 3, FirstRunSteps.label(FirstRunStep.Hand, withSync = true))
        assertEquals(3 to 3, FirstRunSteps.label(FirstRunStep.Sync, withSync = true))
        assertEquals(2 to 2, FirstRunSteps.label(FirstRunStep.Hand, withSync = false))
        assertFalse(FirstRunSteps.canSkip(FirstRunStep.Library))
        assertFalse(FirstRunSteps.canSkip(FirstRunStep.Welcome))
        assertTrue(FirstRunSteps.canSkip(FirstRunStep.Hand))
        assertTrue(FirstRunSteps.canSkip(FirstRunStep.Sync))
    }

    @Test
    fun atMostOneTipEachTimeTheAppOpens() {
        val session = TipSession()
        val tips = Store().tips(session)
        assertTrue(tips.on)
        assertTrue(tips.offer(TipId.TwoFingerUndo))
        assertEquals(TipId.TwoFingerUndo, tips.showing)
        tips.dismiss()
        // The same open: the lasso tip waits.
        assertFalse(tips.offer(TipId.LassoDrag))
        assertNull(tips.showing)
        session.newOpen()
        assertTrue(tips.offer(TipId.LassoDrag))
    }

    @Test
    fun aSeenTipNeverComesBackUntilReset() {
        val store = Store()
        val session = TipSession()
        val tips = store.tips(session)
        assertTrue(tips.offer(TipId.LassoDrag))
        tips.dismiss()
        session.newOpen()
        assertFalse(tips.offer(TipId.LassoDrag))
        // Seen tips are kept on the device: a new start of the app remembers them.
        val again = store.tips(TipSession())
        assertEquals(setOf(TipId.LassoDrag), again.seen)
        assertFalse(again.offer(TipId.LassoDrag))
        again.reset()
        assertTrue(again.seen.isEmpty())
        assertTrue(again.offer(TipId.LassoDrag))
    }

    @Test
    fun theWriteHintShowsOnceAndNeverAgain() {
        val store = Store()
        val session = TipSession()
        val tips = store.tips(session)
        assertTrue(tips.offer(TipId.WriteHint))
        tips.dismiss()
        // Another notebook in the same open, or a later open: it never comes back once seen.
        assertFalse(tips.offer(TipId.WriteHint))
        session.newOpen()
        assertFalse(store.tips(TipSession()).offer(TipId.WriteHint))
        assertEquals(setOf(TipId.WriteHint), Tips.parse(store.map[Tips.KEY_SEEN]))
        // With Show tips off it does not show at all.
        val off = Store().tips(TipSession())
        off.turnOff()
        assertFalse(off.offer(TipId.WriteHint))
    }

    @Test
    fun tipsOffShowNothingAndStayOff() {
        val store = Store()
        val tips = store.tips(TipSession())
        tips.turnOff()
        assertFalse(tips.offer(TipId.TwoFingerUndo))
        assertFalse(store.tips(TipSession()).on)
        tips.updateOn(true)
        assertTrue(tips.offer(TipId.TwoFingerUndo))
        assertEquals(setOf(TipId.TwoFingerUndo), Tips.parse(store.map[Tips.KEY_SEEN]))
    }

    @Test
    fun appSettingsKeepTheHandAndRestoreDefaultsClearsIt() {
        val settings = AppSettings.inMemory()
        assertNull(settings.writingHand)
        settings.updateWritingHand(WritingHand.Left)
        assertEquals(WritingHand.Left, settings.writingHand)
        settings.restoreDefaults(SettingsGroup.Pen)
        assertNull(settings.writingHand)
    }
}
