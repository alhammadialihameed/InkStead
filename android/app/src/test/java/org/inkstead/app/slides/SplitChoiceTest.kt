// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.slides

import org.inkstead.app.knowledge.KnowledgeCore
import org.inkstead.app.knowledge.SlideSplit
import org.inkstead.app.knowledge.SlideSplitInfo
import org.inkstead.app.knowledge.StubKnowledge
import org.inkstead.app.library.TextChange
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SplitChoiceTest {
    private val counts = mapOf(SlideSplit.Breaks to 14, SlideSplit.HeadingOne to 4, SlideSplit.HeadingTwo to 9, SlideSplit.Scroll to 1)

    /** The core's answers for a note whose property is the first line here; null is a value it does not know. */
    private class Core(val counts: Map<SlideSplit, Int>) : KnowledgeCore by StubKnowledge {
        private fun value(text: String) = text.lineSequence().first().removePrefix("slides: ").takeIf { text.startsWith("slides: ") }

        override fun slideSplitInfo(text: String) =
            SlideSplitInfo(SlideSplit.entries.firstOrNull { it.value == value(text) } ?: SlideSplit.Breaks, counts)

        override fun slideSplitPatch(text: String, choice: SlideSplit): TextChange? {
            val old = value(text) ?: return TextChange(0, 0, "slides: ${choice.value}\n")
            if (SlideSplit.entries.none { it.value == old }) return null
            return if (old == choice.value) TextChange(0, 0, "") else TextChange("slides: ".length, old.length, choice.value)
        }
    }

    private val core = Core(counts)

    @Test
    fun theNotesChoiceAndTheRealCountsComeFromTheCore() {
        val choice = SplitChoice.of("slides: h2\n# Talk", core)
        assertEquals(PresentationSplit.H2, choice.selected)
        assertEquals(listOf(14, 4, 9, 1), PresentationSplit.entries.map { choice.counts!![it] })
        assertTrue(choice.saves && choice.stated)
        val none = SplitChoice.of("# Talk", core)
        assertEquals(PresentationSplit.Manual, none.selected)
        assertTrue(none.saves)
        assertFalse(none.stated)
    }

    @Test
    fun aValueTheCoreDoesNotKnowStaysAndCannotBeSaved() {
        val text = "slides: future\n# Talk"
        val choice = SplitChoice.of(text, core)
        assertEquals(PresentationSplit.Manual, choice.selected)
        assertFalse(choice.saves || choice.stated)
        assertEquals(text, atBreaks(text, core))
    }

    @Test
    fun theAppsOwnSplitStartsFromTheBreaks() {
        assertEquals("slides: breaks\n# Talk", atBreaks("slides: h1\n# Talk", core))
        assertEquals("# Talk", atBreaks("# Talk", core))
    }

    @Test
    fun withoutTheNativeCoreNothingIsPromised() {
        val choice = SplitChoice.of("# Talk", StubKnowledge)
        assertNull(choice.counts)
        assertFalse(choice.saves)
    }

    @Test
    fun theValuesAreTheOnesInTheNote() {
        assertEquals(listOf("breaks", "h1", "h2", "scroll"), PresentationSplit.entries.map { it.saved.value })
    }
}
