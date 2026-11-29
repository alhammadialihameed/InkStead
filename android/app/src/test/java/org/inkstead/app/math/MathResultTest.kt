// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Owner-kept rows, flow 12: what Insert result puts on the page. */
class MathResultTest {
    @Test
    fun answersAndSolutionsBecomeOneLine() {
        assertEquals("= 12.5", MathResult.text(MathOutcome.Answer("12.5")))
        assertEquals("t = −2; t = 3", MathResult.text(MathOutcome.Solutions("t", listOf("−2", "3"), exact = true)))
        assertNull(MathResult.text(MathOutcome.Solutions("t", emptyList(), exact = true)))
        assertNull(MathResult.text(MathOutcome.Failed("undefined", "")))
    }
}
