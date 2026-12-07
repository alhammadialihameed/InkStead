// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.library.TextEdit
import org.junit.Assert.assertEquals
import org.junit.Test

class BlockInsertTest {
    @Test
    fun embedReplacesTheSelectionWithTheSelectedLibraryPath() {
        val edit = BlockInsert.embed(TextEdit("Before target after", 7, 13), "Books/Notes.md")
        assertEquals("Before \n![[Books/Notes.md]]\n after", edit.text)
        assertEquals(edit.text.indexOf("\n after"), edit.selStart)
    }

    @Test
    fun foldableCalloutStartsClosedAndPreservesSelectedLines() {
        val edit = BlockInsert.callout(TextEdit("one\ntwo", 0, 7), "tip", folded = true)
        assertEquals("> [!tip]-\n> one\n> two", edit.text)
        assertEquals(-1, StubBlocks.blocks(edit.text).single().fold)
        val empty = BlockInsert.callout(TextEdit("", 0), "note", folded = true)
        assertEquals("> [!note]-\n> ", empty.text)
        assertEquals(empty.text.length, empty.selStart)
    }
    @Test
    fun calloutOnItsOwnLine() {
        val r = BlockInsert.callout(TextEdit("Intro", 5), "tip")
        assertEquals("Intro\n> [!tip]\n> ", r.text)
        assertEquals(r.text.length, r.selStart)
        val blocks = StubBlocks.blocks(r.text + "body")
        assertEquals(MdBlockKind.Callout, blocks.single().kind)
    }

    @Test
    fun calloutAroundSelectedLines() {
        val text = "a\nb\nc"
        val r = BlockInsert.callout(TextEdit(text, 2, 5), "note")
        assertEquals("a\n> [!note]\n> b\n> c", r.text)
    }

    @Test
    fun inlineMathWrapsTheSelection() {
        val r = BlockInsert.math(TextEdit("x = y", 0, 5))
        assertEquals("\$x = y\$", r.text)
        assertEquals(1, r.selStart)
        assertEquals(6, r.selEnd)
    }

    @Test
    fun mathBlockKeepsTheCursorInside() {
        val r = BlockInsert.math(TextEdit("Before\nAfter", 6))
        assertEquals("Before\n\$\$\n\n\$\$\nAfter", r.text)
        assertEquals(10, r.selStart)
    }

    @Test
    fun columnsParseAsColumns() {
        val r = BlockInsert.columns(TextEdit("", 0), 3)
        val block = StubBlocks.blocks(r.text).first()
        assertEquals(MdBlockKind.Columns, block.kind)
        assertEquals(3, block.columns.size)
        assertEquals(":::: {.columns}\n::: {.column}\n".length, r.selStart)
    }

    @Test
    fun codeBlockTakesTheSelection() {
        val r = BlockInsert.code(TextEdit("let x = 1", 0, 9), "rust")
        assertEquals("```rust\nlet x = 1\n```", r.text)
        val block = StubBlocks.blocks(r.text).single()
        assertEquals(MdBlockKind.Code, block.kind)
        assertEquals("rust", block.info)
    }

    @Test
    fun inkBlockGoesAfterTheSelection() {
        val r = BlockInsert.inkBlock(TextEdit("abc", 0, 1), "![[ink.svg]]")
        assertEquals("abc\n\n![[ink.svg]]", r.text)
    }

    @Test
    fun inkBlockStandsApartFromAList() {
        val r = BlockInsert.inkBlock(TextEdit("- [ ] milk\nnext", 3), "![[ink.svg]]")
        assertEquals("- [ ] milk\n\n![[ink.svg]]\n\nnext", r.text)
        assertEquals("- [ ] milk\n\n![[ink.svg]]".length, r.selStart)
    }

    @Test
    fun inkBlockOnAnEmptyNote() {
        assertEquals("![[ink.svg]]", BlockInsert.inkBlock(TextEdit("", 0), "![[ink.svg]]").text)
    }
}
