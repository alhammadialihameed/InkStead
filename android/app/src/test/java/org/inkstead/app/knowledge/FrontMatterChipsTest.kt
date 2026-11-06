// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.knowledge.BlockSegments.Block
import org.inkstead.app.knowledge.BlockSegments.Text
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class FrontMatterChipsTest {
    private val note = "---\nstatus: draft\ncourse: Physics 2\n---\n# The pendulum\n\nSecond lab."

    @Test
    fun frontMatterEndsAtItsClosingLine() {
        assertEquals(note.indexOf("---\n# ") + 3, BlockSegments.frontMatterEnd(note))
        assertNull(BlockSegments.frontMatterEnd("# Title\n---\n"))
        assertNull(BlockSegments.frontMatterEnd("---\nstatus: draft\n"))
        assertEquals(15, BlockSegments.frontMatterEnd("---\r\na: 1\r\n...\r\nx"))
    }

    @Test
    fun chipsGoUnderTheTitle() {
        val block = BlockSegments.frontMatterBlock(note)!!
        val s = BlockSegments.propertiesAfterTitle(note, BlockSegments.segments(note, listOf(block to -1)))
        assertEquals(listOf(Text::class, Block::class, Text::class), s.map { it::class })
        assertEquals("# The pendulum", note.substring(s[0].start, s[0].end))
        assertEquals("\nSecond lab.", note.substring(s[2].start, s[2].end))
    }

    @Test
    fun withoutATitleTheChipsStayFirst() {
        val text = "---\na: 1\n---\nPlain text"
        val block = BlockSegments.frontMatterBlock(text)!!
        val s = BlockSegments.propertiesAfterTitle(text, BlockSegments.segments(text, listOf(block to -1)))
        assertEquals(listOf(Block::class, Text::class), s.map { it::class })
        val onlyTitle = "---\na: 1\n---\n# T"
        val t = BlockSegments.propertiesAfterTitle(onlyTitle, BlockSegments.segments(onlyTitle, listOf(BlockSegments.frontMatterBlock(onlyTitle)!! to -1)))
        assertEquals(listOf(Text::class, Block::class), t.map { it::class })
    }

    @Test
    fun statusCycleWritesTheFrontMatter() {
        val next = FrontMatter.set(note, "status", BaseLook.nextStatus("draft"))
        assertEquals(note.replace("status: draft", "status: In review"), next)
    }
}
