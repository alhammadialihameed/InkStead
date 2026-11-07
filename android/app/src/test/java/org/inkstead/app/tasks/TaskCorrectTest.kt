// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.RecognizedWordInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** "Correct" under "Read as" (flow 9): the words a handwritten task was read from. */
class TaskCorrectTest {
    private val box = InkRect(40f, 100f, 20f, 20f)

    private fun word(text: String, x: Float, w: Float = 50f, y: Float = 100f, strokes: List<String> = listOf("s-$text")) =
        RecognizedWordInfo(text, InkRect(x, y, w, 20f), 0, strokes)

    @Test
    fun theWordsBesideTheBoxUpToAGapOrTheNextBox() {
        val words = listOf(
            word("Buy", 70f), word("milk", 130f),
            // Too far after "milk".
            word("later", 330f),
            // Another line.
            word("other", 70f, y = 200f),
        )
        assertEquals(listOf("Buy", "milk"), TaskWords.of(box, emptyList(), emptyList(), words).map { it.text })
        // A second box on the line ends the task before it.
        val next = InkRect(120f, 100f, 20f, 20f)
        assertEquals(listOf("Buy"), TaskWords.of(box, emptyList(), listOf(next), words).map { it.text })
    }

    @Test
    fun theStrokesTheBoxNamesComeFirstAndRightToLeftWordsReadFromTheRight() {
        val words = listOf(word("one", 70f, strokes = listOf("a")), word("two", 400f, strokes = listOf("b")))
        assertEquals(listOf("two"), TaskWords.of(box, listOf("b"), emptyList(), words).map { it.text })
        val arabic = listOf(word("حليب", -60f), word("اشتر", -120f))
        assertEquals(listOf("حليب", "اشتر"), TaskWords.of(box, emptyList(), emptyList(), arabic).map { it.text })
    }

    @Test
    fun onlyChangedWordsAreStoredAndEmptyTakesTheCorrectionOff() {
        val words = listOf(word("Buy", 70f), word("mlik", 130f), word("now", 190f))
        val changes = TaskWords.changes(words, listOf("Buy ", "milk", ""))
        assertEquals(listOf(listOf("s-mlik") to "milk", listOf("s-now") to ""), changes)
        assertTrue(TaskWords.changes(words, listOf("Buy", "mlik", "now")).isEmpty())
    }
}
