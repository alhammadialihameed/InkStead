// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.knowledge.BlockSegments.Block
import org.inkstead.app.knowledge.BlockSegments.Text
import org.junit.Assert.assertEquals
import org.junit.Test

class BlockSegmentsTest {
    private fun segments(text: String) = BlockSegments.segments(text, BlockSegments.topLevel(StubBlocks.blocks(text)))

    @Test
    fun textAroundABlockLeavesOutItsLineBreaks() {
        val text = "Intro\n```js\nx\n```\nAfter"
        val s = segments(text)
        assertEquals(3, s.size)
        assertEquals("Intro", text.substring(s[0].start, s[0].end))
        assertEquals(MdBlockKind.Code, (s[1] as Block).block.kind)
        assertEquals("After", text.substring(s[2].start, s[2].end))
    }

    @Test
    fun blankLineBetweenBlocksIsAnEmptyField() {
        val text = "\$\$\na\n\$\$\n\n\$\$\nb\n\$\$"
        val s = segments(text)
        assertEquals(listOf(Block::class, Text::class, Block::class, Text::class), s.map { it::class })
        assertEquals(s[1].start, s[1].end)
        assertEquals(true, (s[3] as Text).trailing)
    }

    @Test
    fun nestedBlocksAreNotTopLevel() {
        val text = "> [!note]\n> > [!tip]\n> > x\n"
        assertEquals(1, BlockSegments.topLevel(StubBlocks.blocks(text)).size)
    }

    @Test
    fun shiftFollowsAnEdit() {
        val text = "Intro\n```js\nx\n```\n"
        val blocks = StubBlocks.blocks(text)
        val shifted = BlockSegments.shift(blocks, 0, 0, 3)
        assertEquals(blocks[0].start + 3, shifted[0].start)
        val inside = BlockSegments.shift(blocks, blocks[0].contentStart, 0, 2)
        assertEquals(blocks[0].start, inside[0].start)
        assertEquals(blocks[0].end + 2, inside[0].end)
        val after = BlockSegments.shift(blocks, text.length, 0, 5)
        assertEquals(blocks, after)
    }

    @Test
    fun columnWidths() {
        fun w(vararg f: Float) = BlockSegments.widths(f.map { MdColumn(0, 0, it) })
        assertEquals(listOf(0.4f, 0.6f), w(0.4f, 0.6f))
        assertEquals(listOf(0.5f, 0.5f), w(0f, 0f))
        assertEquals(listOf(0.3f, 0.35f, 0.35f).map { (it * 100).toInt() }, w(0.3f, 0f, 0f).map { (it * 100 + 0.5f).toInt() })
        assertEquals(listOf(0.5f, 0.5f), w(0.8f, 0.8f))
    }

    @Test
    fun calloutBodyWithoutMarkers() {
        val text = "> [!info] T\n> line one\n> > [!tip]\n> > inner\n"
        val block = StubBlocks.blocks(text).first()
        assertEquals("line one\n> [!tip]\n> inner", BlockSegments.calloutBody(text, block))
    }

    @Test
    fun baseBlocksAreNumberedAmongBaseBlocks() {
        val text = "```python\nx\n```\n$$\nE\n$$\n```base\nviews: []\n```\n~~~md\n```base\nno\n```\n~~~\n~~~base\nfilters: []\n~~~\n"
        // The python block, the formula and the fence inside ~~~md do not count.
        assertEquals(0, BlockSegments.baseOrdinal(text, text.indexOf("```base")))
        assertEquals(1, BlockSegments.baseOrdinal(text, text.indexOf("~~~base")))
    }
}
