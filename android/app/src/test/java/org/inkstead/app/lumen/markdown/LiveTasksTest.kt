// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import org.inkstead.app.ink.StubCore
import org.inkstead.app.markdown.LiveDocument
import org.inkstead.app.markdown.LiveMarkdownStyler
import org.inkstead.app.markdown.MarkdownColors
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LiveTasksTest {
    private val mark = Color(0xFF999999)
    private val colors = MarkdownColors(Color.Black, Color.Gray, Color.Blue, Color.Cyan, Color.Blue, Color.LightGray, Color.Yellow, mark = mark)
    private val core = StubCore()
    private fun lines(text: String) = LiveDocument(text, core.markdownSpans(text)).lines
    private fun AnnotatedString.clear() = spanStyles.filter { it.item.color == Color.Transparent }.map { text.substring(it.start, it.end) }

    private val text = "# Errands\n- [ ] Buy milk\n- [x] Call the dentist\nplain line\n"

    @Test
    fun boxesAreDrawnOffTheCursorsLineOnly() {
        val end = text.length
        val boxes = LiveTasks.boxes(lines(text), end..end)
        assertEquals(listOf(LiveTaskBox(text.indexOf("[ ]"), false, "Buy milk"), LiveTaskBox(text.indexOf("[x]"), true, "Call the dentist")), boxes)
        // The caret on the first task's line: that line shows its source.
        val first = text.indexOf("Buy")
        val active = first..first
        assertEquals(listOf(text.indexOf("[x]")), LiveTasks.boxes(lines(text), lineRange(text, active)).map { it.start })
    }

    @Test
    fun aToggleChangesOnlyTheCharacterBetweenTheBrackets() {
        val open = text.indexOf("[ ]")
        val ticked = requireNotNull(LiveTasks.toggled(text, open))
        assertEquals(text.replaceFirst("- [ ] Buy", "- [x] Buy"), ticked)
        assertEquals(text, LiveTasks.toggled(ticked, open))
        val done = text.indexOf("[x]")
        assertEquals(text.replace("- [x] Call", "- [ ] Call"), LiveTasks.toggled(text, done))
        assertEquals("- [ ] A", LiveTasks.toggled("- [X] A", 2))
        // A box that moved (the text changed under the spans) is left alone.
        assertNull(LiveTasks.toggled(text, open + 1))
        assertNull(LiveTasks.toggled("- [-] A", 2))
    }

    @Test
    fun theBulletGoesOnlyBeforeABoxOfABulletItem() {
        assertEquals(0, LiveTasks.bulletBefore("- [ ] a", 2))
        assertEquals(2, LiveTasks.bulletBefore("  * [ ] a", 4))
        assertEquals(4, LiveTasks.bulletBefore("x\n\t + [ ] a", 6))
        assertNull(LiveTasks.bulletBefore("1. [ ] a", 3))
        assertNull(LiveTasks.bulletBefore("a - [ ] b", 4))
        assertTrue(LiveTasks.isBox("[x]", 0))
        assertFalse(LiveTasks.isBox("[x", 0))
    }

    @Test
    fun offTheLineTheMarksAreClearAndOnItTheyAreQuiet() {
        val styler = LiveMarkdownStyler(colors, wide = false)
        val ls = lines(text)
        val end = text.length
        val off = styler.style(ls, end..end)
        assertEquals(off.text, text)
        val clear = off.clear()
        assertTrue(clear.toString(), clear.containsAll(listOf("- ", "[ ]", "[x]")))
        val first = text.indexOf("Buy")
        val on = styler.style(ls, lineRange(text, first..first))
        assertTrue(on.clear().none { it == "[ ]" })
        val box = text.indexOf("[ ]")
        assertTrue(on.spanStyles.any { it.start == box && it.end == box + 3 && it.item.color == mark })
    }

    @Test
    fun theGutterLabelsTheFirstTwoHeadingLevels() {
        val note = "# Thesis outline\nText\n## Method\n### Detail\n"
        assertEquals(
            listOf(LiveHeading(0, 1), LiveHeading(note.indexOf("## Method"), 2)),
            LiveGutter.headings(lines(note)),
        )
    }

    private fun lineRange(text: String, sel: IntRange): IntRange {
        val start = text.lastIndexOf('\n', sel.first - 1) + 1
        val end = text.indexOf('\n', sel.last).let { if (it < 0) text.length else it }
        return start..end
    }
}
