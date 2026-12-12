// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.StubPage
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** "Math" on a selection of strokes: when it shows, and what the sheet gets from reading them. */
class MathReadingTest {
    private val page = StubPage("p-1", "blank")
    private val settings = MathSettings()

    /** Math whose recognizer answers [read]: a reading, null (no recognizer) or a thrown error. */
    private class FakeMath(override val canRecognize: Boolean, val read: () -> MathRecognition?) : MathSupport {
        var asked: List<String>? = null

        override fun recognize(page: InkPageHandle, ids: List<String>, settings: MathSettings): MathRecognition? {
            asked = ids
            return read()
        }

        override val hasMathModel = false
        override fun evaluate(formula: String, settings: MathSettings) = throw UnsupportedOperationException()
        override fun solve(formula: String, settings: MathSettings, from: Double, to: Double) = throw UnsupportedOperationException()
        override fun latex(formula: String, settings: MathSettings) = formula
        override fun displayText(formula: String, settings: MathSettings) = formula
        override fun abilities(formula: String, settings: MathSettings) = MathAbilities()
        override fun formatNumber(value: Double, settings: MathSettings) = value.toString()
        override fun mathObjectJson(latex: String, x: Float, y: Float, fromStrokes: List<String>) = "{}"
        override fun plot(objectJson: String, widthPx: Int, heightPx: Int, settings: MathSettings) = throw UnsupportedOperationException()
        override fun features(objectJson: String, settings: MathSettings) = emptyList<GraphFeature>()
        override fun trace(objectJson: String, series: Int, x: Double, y: Double, settings: MathSettings): GraphPoint? = null
        override fun graphObjectJson(exprs: List<String>, x: Float, y: Float, settings: MathSettings) = "{}"
        override fun parameters(exprs: List<String>, settings: MathSettings) = emptyList<String>()
    }

    private fun fromText(vararg latex: String) =
        MathRecognition(latex.map { MathCandidate(it, 0.9) }, engine = "handwriting", fromText = true)

    @Test
    fun mathShowsOnlyWithAHandwritingRecognizerAndStrokes() {
        val reads = FakeMath(canRecognize = true) { null }
        val cannot = FakeMath(canRecognize = false) { null }
        assertTrue(MathActions.offersMath(reads, listOf("s-1")))
        assertFalse(MathActions.offersMath(reads, emptyList()))
        // No recognizer and no math model: the action is hidden instead of a sheet that can't read.
        assertFalse(MathActions.offersMath(cannot, listOf("s-1")))
        assertTrue(MathActions.offersMath(cannot, listOf("s-1"), allowTranscription = true))
        assertFalse(MathActions.offersMath(cannot, emptyList(), allowTranscription = true))
        // Bindings without the M5 math.
        assertFalse(MathActions.offersMath(null, listOf("s-1")))
    }

    @Test
    fun theBestReadingGoesInTheFormulaField() {
        val math = FakeMath(canRecognize = true) { fromText("2x+3=7", "2x+3=1") }
        val read = readSelection(math, page, listOf("s-1", "s-2"), settings)
        assertEquals(listOf("s-1", "s-2"), math.asked)
        read as MathReading.Read
        assertEquals("2x+3=7", read.formula)
        assertTrue(read.recognition.fromText)
        assertEquals(2, read.recognition.candidates.size)
    }

    @Test
    fun noReadingOrAFailingRecognizerAsksToTypeIt() {
        assertEquals(MathReading.Failed, readSelection(FakeMath(true) { fromText() }, page, listOf("s-1"), settings))
        val offline = FakeMath(true) { throw IllegalStateException("no handwriting model for [nl-NL]") }
        assertEquals(MathReading.Failed, readSelection(offline, page, listOf("s-1"), settings))
    }

    @Test
    fun withoutARecognizerTheFormulaIsTyped() {
        assertEquals(MathReading.NoReader, readSelection(FakeMath(false) { null }, page, listOf("s-1"), settings))
    }
}
