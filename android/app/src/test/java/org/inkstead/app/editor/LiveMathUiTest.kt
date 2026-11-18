// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ink.InkRect
import org.inkstead.app.inktools.LiveMathLine
import org.inkstead.app.inktools.LiveMathPage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** Where live math answers are tapped, and the card they open (docs/spec/tools/live-math.md T5). */
class LiveMathUiTest {

    private fun line(n: Int, answer: String, x: Float, y: Float, status: String = "ok") = LiveMathLine(
        line = n, text = "m = p + 4 =", bbox = InkRect(72f, y, 200f, 40f), strokes = listOf("s$n"),
        name = null, nameSpan = null, showsAnswer = true, status = status, value = null, answer = answer,
        answerX = x, answerY = y, missing = emptyList(), loopLines = emptyList(), duplicates = emptyList(),
        active = true, uses = listOf("p"), latex = "p+4", filled = "7 + 4 =", detail = "",
    )

    @Test
    fun aTapOnAnAnswerOpensItsCardAndASecondTapClosesIt() {
        val ui = LiveMathUi()
        val answer = line(1, "11", 300f, 100f)
        ui.page = LiveMathPage(on = true, lines = listOf(answer, line(2, "?", 300f, 200f, status = "missing")))
        val r = ui.answerRect(answer)
        assertEquals(296f, r.x)
        // Two digits, 40 pt high: about 44 pt wide, with room around them.
        assertEquals(44f + 8f, r.width, 0.01f)

        liveMathTap(ui, 310f, 120f)
        assertEquals(1, ui.card?.line)
        liveMathTap(ui, 310f, 220f)
        assertEquals(2, ui.card?.line)
        liveMathTap(ui, 310f, 220f)
        assertNull(ui.card)
    }

    @Test
    fun aHiddenAnswerTakesNoTaps() {
        val ui = LiveMathUi()
        val answer = line(1, "11", 300f, 100f)
        ui.page = LiveMathPage(on = true, lines = listOf(answer))
        ui.hidden = setOf(ui.key(answer))
        assertNull(ui.answerAt(310f, 120f))
    }
}
