// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class StubBlocksTest {
    private fun kinds(text: String) = StubBlocks.blocks(text).map { it.kind }

    @Test
    fun fencesByLanguage() {
        val text = "```math\nx^2\n```\n\n```mermaid\ngraph TD\nA-->B\n```\n\n```python\nprint(1)\n```\n\n```base\nviews: []\n```\n\n```dataview\nLIST\n```\n"
        assertEquals(
            listOf(MdBlockKind.Math, MdBlockKind.Mermaid, MdBlockKind.Code, MdBlockKind.Base, MdBlockKind.Dataview),
            kinds(text),
        )
        val code = StubBlocks.blocks(text)[2]
        assertEquals("print(1)", text.substring(code.contentStart, code.contentEnd))
        assertEquals("python", code.info)
    }

    @Test
    fun dollarMath() {
        val text = "Before\n\$\$\na + b\n\$\$\nAfter \$x\$ inline\n\$\$ c \$\$\n"
        val blocks = StubBlocks.blocks(text)
        assertEquals(2, blocks.size)
        assertEquals("\na + b\n", text.substring(blocks[0].contentStart, blocks[0].contentEnd))
        assertEquals(" c ", text.substring(blocks[1].contentStart, blocks[1].contentEnd))
    }

    @Test
    fun calloutsWithFoldMetadataAndNesting() {
        val text = "> [!WARNING|red]- Careful\n> body\n> > [!info] Inner\n> > more\n\n> [!tip]\n> x\n"
        val blocks = StubBlocks.blocks(text).filter { it.kind == MdBlockKind.Callout }
        assertEquals(3, blocks.size)
        val outer = blocks[0]
        assertEquals("warning", outer.info)
        assertEquals(-1, outer.fold)
        assertEquals("Careful", outer.title)
        assertEquals("red", outer.color)
        assertEquals(1, outer.depth)
        assertEquals("info", blocks[1].info)
        assertEquals(2, blocks[1].depth)
        assertEquals(0, blocks[2].fold)
        assertEquals("", blocks[2].title)
    }

    @Test
    fun pandocColumnsWithWidths() {
        val text = ":::: {.columns}\n::: {.column width=\"40%\"}\nLeft\n:::\n::: {.column width=\"60%\"}\nRight\n:::\n::::\n"
        val block = StubBlocks.blocks(text).single()
        assertEquals(MdBlockKind.Columns, block.kind)
        assertEquals(listOf(0.4f, 0.6f), block.columns.map { it.width })
        assertEquals("Left", text.substring(block.columns[0].start, block.columns[0].end))
        assertEquals("Right", text.substring(block.columns[1].start, block.columns[1].end))
    }

    @Test
    fun shortColumnsFormAndOtherDivs() {
        val text = "::: columns\n::: column\nA\n:::\n::: column\nB\n:::\n:::\n\n::: {.warning}\nHi\n:::\n"
        val blocks = StubBlocks.blocks(text)
        assertEquals(listOf(MdBlockKind.Columns, MdBlockKind.Div), blocks.map { it.kind })
        assertEquals(listOf(0f, 0f), blocks[0].columns.map { it.width })
        assertEquals("warning", blocks[1].info)
    }

    @Test
    fun unclosedDivRunsToTheEnd() {
        val text = ":::: {.columns}\n::: {.column}\nA\n"
        val block = StubBlocks.blocks(text).single()
        assertEquals(text.length, block.end)
        assertEquals(1, block.columns.size)
    }

    @Test
    fun nothingInsideCode() {
        val text = "```\n> [!note]\n::: {.columns}\n```\n"
        assertEquals(listOf(MdBlockKind.Code), kinds(text))
    }

    @Test
    fun calloutTypesAndAliasesResolve() {
        val all = Callouts.defaults.flatMap { t -> (listOf(t.name) + t.aliases).map { it to t.name } }
        for ((name, type) in all) {
            assertEquals(type, Callouts.resolve(name.uppercase()).first.name)
            assertTrue(Callouts.resolve(name).second)
        }
        val (unknown, known) = Callouts.resolve("recipe")
        assertEquals("note", unknown.name)
        assertEquals(false, known)
        assertEquals(0xFFE93147.toInt(), Callouts.parseColor("233, 49, 71"))
        assertEquals(0xFF086DDD.toInt(), Callouts.parseColor("blue"))
        assertEquals(0xFFAABBCC.toInt(), Callouts.parseColor("#abc"))
    }
}
