// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.listen

import android.speech.tts.Voice
import org.junit.Assert.assertEquals
import org.junit.Test

class ListenMathTest {
    @Test
    fun speedStaysInRange() {
        assertEquals(1f, ListenMath.rate(1f))
        assertEquals(0.5f, ListenMath.rate(0.1f))
        assertEquals(2f, ListenMath.rate(9f))
    }

    @Test
    fun networkVoicesAreNotOffered() {
        assertEquals(0, ListenMath.quality(Voice.QUALITY_VERY_HIGH, needsNetwork = true))
        assertEquals(3, ListenMath.quality(Voice.QUALITY_VERY_HIGH, needsNetwork = false))
        assertEquals(2, ListenMath.quality(Voice.QUALITY_HIGH, needsNetwork = false))
        assertEquals(1, ListenMath.quality(Voice.QUALITY_NORMAL, needsNetwork = false))
    }

    @Test
    fun headingsPauseLonger() {
        assertEquals(600L, ListenMath.pauseMs(ListenUtterance("Cells", "en", heading = true)))
        assertEquals(250L, ListenMath.pauseMs(ListenUtterance("The nucleus.", "en")))
    }
}
