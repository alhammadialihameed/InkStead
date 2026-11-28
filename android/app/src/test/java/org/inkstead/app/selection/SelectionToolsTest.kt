// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.selection

import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** UI-28: Look up, Translate and Search the web from a selection, as Apple's SelectionToolsTests (#864). */
class SelectionToolsTest {
    @Test
    fun theTextIsOneLineAndCutAtAWord() {
        assertEquals("the nucleus holds DNA", SelectionText.clean("  the\nnucleus\t holds  DNA ", 300))
        assertEquals("alpha beta", SelectionText.clean("alpha beta gamma delta", 13))
        // No space past half way: cut at the limit.
        assertEquals("abcde", SelectionText.clean("abcdefghijklmnop", 5))
        assertEquals("الخلية والنواة", SelectionText.clean("الخلية والنواة", 300))
    }

    @Test
    fun onlyWordsAreLookedUpTranslatedOrSearched() {
        assertTrue(SelectionText.hasWords("mitochondria"))
        assertTrue(SelectionText.hasWords("C++"))
        assertFalse(SelectionText.hasWords("  — "))
        assertTrue(SelectionText.canLookUp("the cell wall"))
        assertFalse("Look up is for a word or a short phrase", SelectionText.canLookUp("the cell makes energy from sugar"))
    }

    @Test
    fun theQuestionQuotesAtMostFortyCharacters() {
        assertEquals("pendulum", SelectionText.quote("pendulum"))
        val long = SelectionText.quote("a".repeat(80))
        assertEquals(40, long.length)
        assertTrue(long.endsWith("…"))
    }

    @Test
    fun theSelectionIsReadAndReplacedInPlace() {
        val v = TextFieldValue("The cell wall is thick.", TextRange(13, 4))
        assertEquals("cell wall", SelectionText.selected(v))
        val r = SelectionText.replaced(v, "celwand")
        assertEquals("The celwand is thick.", r.text)
        assertEquals(TextRange(4, 11), r.selection)
        assertEquals("", SelectionText.selected(TextFieldValue("abc", TextRange(2))))
    }

    @Test
    fun handwritingHasNoReplace() {
        assertNull(SelectionToolCall(SelectionTool.Translate, "Zelle").replace)
    }
}
