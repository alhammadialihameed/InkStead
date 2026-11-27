// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class MarkdownEditingTest {

    @Test
    fun diffFindsTheSmallestChange() {
        assertEquals(TextChange(6, 0, "big "), MarkdownEditing.diff("Hello world", "Hello big world"))
        assertEquals(TextChange(0, 6, ""), MarkdownEditing.diff("Hello world", "world"))
        assertEquals(TextChange(1, 1, "o"), MarkdownEditing.diff("bat", "bot"))
        assertNull(MarkdownEditing.diff("same", "same"))
    }

    @Test
    fun diffKeepsSurrogatePairsWhole() {
        // Two emoji that share their high surrogate.
        val change = MarkdownEditing.diff("a😀b", "a😁b")!!
        assertEquals(1, change.start)
        assertEquals(2, change.len)
        assertEquals("😁", change.inserted)
    }

    @Test
    fun wrapAndUnwrap() {
        val bold = MarkdownEditing.wrap(TextEdit("make it bold", 8, 12), "**")
        assertEquals("make it **bold**", bold.text)
        assertEquals("bold", bold.selected)
        assertEquals("make it bold", MarkdownEditing.wrap(bold, "**").text)
        val empty = MarkdownEditing.wrap(TextEdit("x ", 2), "`")
        assertEquals("x ``", empty.text)
        assertEquals(3, empty.selStart)
    }

    @Test
    fun linePrefixes() {
        val list = MarkdownEditing.toggleLinePrefix(TextEdit("one\ntwo", 0, 7), "- ")
        assertEquals("- one\n- two", list.text)
        assertEquals("one\ntwo", MarkdownEditing.toggleLinePrefix(list, "- ").text)
        val tasks = MarkdownEditing.toggleLinePrefix(list, "- [ ] ")
        assertEquals("- [ ] one\n- [ ] two", tasks.text)
        val numbered = MarkdownEditing.toggleLinePrefix(TextEdit("a\nb\nc", 0, 5), "1. ")
        assertEquals("1. a\n2. b\n3. c", numbered.text)
    }

    @Test
    fun headingCycles() {
        var e = TextEdit("Title", 2)
        e = MarkdownEditing.cycleHeading(e)
        assertEquals("# Title", e.text)
        assertEquals(4, e.selStart)
        e = MarkdownEditing.cycleHeading(MarkdownEditing.cycleHeading(e))
        assertEquals("### Title", e.text)
        assertEquals("Title", MarkdownEditing.cycleHeading(e).text)
    }

    @Test
    fun enterContinuesAndEndsLists() {
        val next = MarkdownEditing.continueList(TextEdit("- milk\n", 7))!!
        assertEquals("- milk\n- ", next.text)
        assertEquals(9, next.selStart)
        val number = MarkdownEditing.continueList(TextEdit("9. nine\n", 8))!!
        assertEquals("9. nine\n10. ", number.text)
        val task = MarkdownEditing.continueList(TextEdit("  - [x] done\n", 13))!!
        assertEquals("  - [x] done\n  - [ ] ", task.text)
        val end = MarkdownEditing.continueList(TextEdit("- milk\n- \n", 10))!!
        assertEquals("- milk\n", end.text)
        assertEquals(7, end.selStart)
        assertNull(MarkdownEditing.continueList(TextEdit("plain\n", 6)))
    }

    @Test
    fun indentAndOutdent() {
        val e = MarkdownEditing.indent(TextEdit("- a\n- b", 0, 7), outdent = false)
        assertEquals("  - a\n  - b", e.text)
        assertEquals("- a\n- b", MarkdownEditing.indent(e, outdent = true).text)
    }

    @Test
    fun wikilinkCompletion() {
        val text = "See [[Simp]] here"
        val query = MarkdownEditing.wikilinkQuery(text, 10)!!
        assertEquals("Simp", text.substring(query))
        val done = MarkdownEditing.completeWikilink(TextEdit(text, 10), query, "Simple harmonic motion")
        assertEquals("See [[Simple harmonic motion]] here", done.text)
        assertEquals(30, done.selStart)
        assertNull(MarkdownEditing.wikilinkQuery("See [[Done]] x", 14))
        assertEquals("Note", MarkdownEditing.wikilinkAt("a [[Note#Part|alias]] b", 5))
        assertNull(MarkdownEditing.wikilinkAt("a [[Note]] b", 0))
        // A time link keeps its moment, so the note can play the recording from there (AUD-02).
        assertEquals(
            "Biology.ink/audio/r_01JB9W6Q3K7Z.m4a#t=754",
            MarkdownEditing.wikilinkAt("x [[Biology.ink/audio/r_01JB9W6Q3K7Z.m4a#t=754|12:34]] y", 6),
        )
    }

    @Test
    fun linesAndOutline() {
        val text = "# One\nbody\n## Two"
        assertEquals(2, MarkdownEditing.lineOf(text, text.length))
        assertEquals(11, MarkdownEditing.offsetOfLine(text, 2))
        val spans = listOf(MdSpan(0, 5, MdSpanKind.Heading, 1), MdSpan(11, 17, MdSpanKind.Heading, 2))
        assertEquals(
            listOf(MarkdownEditing.Heading("One", 1, 0), MarkdownEditing.Heading("Two", 2, 11)),
            MarkdownEditing.outline(text, spans),
        )
    }

    /** Flow 3 (`f3_md_heading`): the Heading level menu sets a level, or Body, on the cursor's line. */
    @Test
    fun setHeadingSetsOrClearsTheLevel() {
        var e = TextEdit("Intro\nTitle", 8)
        e = MarkdownEditing.setHeading(e, 2)
        assertEquals("Intro\n## Title", e.text)
        assertEquals(11, e.selStart)
        e = MarkdownEditing.setHeading(e, 1)
        assertEquals("Intro\n# Title", e.text)
        e = MarkdownEditing.setHeading(e, 0)
        assertEquals("Intro\nTitle", e.text)
        assertEquals(8, e.selStart)
    }
}
