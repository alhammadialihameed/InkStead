// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.ui.TipId
import org.inkstead.app.ui.Tips
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Live math's one-time "Turn on live math?" (owner, 2026-11-27): what counts as a sum, and once per device. */
class LiveMathTipTest {
    @Test
    fun aSumEndsInAnEqualsSignAfterDigitsAndAnOperator() {
        assertTrue(looksLikeSum("12 + 30 ="))
        assertTrue(looksLikeSum("Notes\n3.5 × 4="))
        assertTrue(looksLikeSum("100/4 ="))
        assertFalse(looksLikeSum("12 + 30"))
        assertFalse(looksLikeSum("x = 4"))
        assertFalse(looksLikeSum("Total ="))
        assertFalse(looksLikeSum("12 + 30 =\nand then more words"))
    }

    @Test
    fun theTipShowsOnceAndNotWithTipsOff() {
        val store = HashMap<String, String>()
        val tips = Tips({ store[it] }, { k, v -> store[k] = v })
        assertTrue(tips.once(TipId.LiveMathOff))
        assertFalse(tips.once(TipId.LiveMathOff))
        val again = Tips({ store[it] }, { k, v -> store[k] = v })
        assertFalse("seen stays seen on this device", again.once(TipId.LiveMathOff))
        val off = Tips({ if (it == Tips.KEY_ON) "false" else null }, { _, _ -> })
        assertFalse(off.once(TipId.LiveMathOff))
    }
}
