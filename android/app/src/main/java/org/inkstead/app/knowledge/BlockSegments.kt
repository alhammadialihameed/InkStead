// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

/**
 * How the live view cuts a note into editable text and drawn blocks. Pure functions, so the
 * offsets are tested on the JVM.
 *
 * A drawn block hides its own lines, plus the line break before and after it, so the text
 * fields around it do not show an empty line for them. The text keeps them; only the view
 * leaves them out.
 */
object BlockSegments {
    sealed interface Segment {
        val start: Int
        val end: Int
    }

    /** Editable text from [start] to [end]. [trailing] is the empty field after a last block. */
    data class Text(override val start: Int, override val end: Int, val trailing: Boolean = false) : Segment

    data class Block(val block: MdBlock, val index: Int) : Segment {
        override val start: Int get() = block.start
        override val end: Int get() = block.end
    }

    /** The blocks not inside another block, in text order, with their index in [blocks]. */
    fun topLevel(blocks: List<MdBlock>): List<Pair<MdBlock, Int>> {
        val out = ArrayList<Pair<MdBlock, Int>>()
        var lastEnd = -1
        blocks.withIndex().sortedWith(compareBy<IndexedValue<MdBlock>> { it.value.start }.thenByDescending { it.value.end }).forEach { (i, b) ->
            if (b.start >= lastEnd && b.end > b.start) {
                out += b to i
                lastEnd = b.end
            }
        }
        return out
    }

    /**
     * The segments of [text] with [drawn] blocks drawn (top-level only, in order). A block that
     * holds the cursor should not be in [drawn]: it shows as text, so it can be edited.
     */
    fun segments(text: String, drawn: List<Pair<MdBlock, Int>>): List<Segment> {
        val out = ArrayList<Segment>()
        var pos = 0
        for ((b, i) in drawn) {
            val start = b.start.coerceIn(0, text.length)
            val end = b.end.coerceIn(start, text.length)
            if (start < pos) continue
            // Leave out the line break right before the block.
            val textEnd = if (start > pos && text[start - 1] == '\n') start - 1 else start
            if (start > pos) out += Text(pos, textEnd)
            out += Block(b.copy(start = start, end = end), i)
            pos = if (end < text.length && text[end] == '\n') end + 1 else end
        }
        if (pos < text.length || out.isEmpty()) {
            out += Text(pos, text.length)
        } else if (out.last() is Block) {
            out += Text(text.length, text.length, trailing = true)
        }
        return out
    }

    /**
     * Where the front matter of [text] ends: the end of its closing `---` (or `...`) line, before
     * the line break. Null when the note has none.
     */
    fun frontMatterEnd(text: String): Int? {
        if (!text.startsWith("---\n") && !text.startsWith("---\r\n")) return null
        var pos = text.indexOf('\n') + 1
        while (pos in 1..text.length) {
            val nl = text.indexOf('\n', pos).let { if (it < 0) text.length else it }
            val line = text.substring(pos, nl).trimEnd('\r')
            if (line == "---" || line == "...") return nl
            if (nl >= text.length) return null
            pos = nl + 1
        }
        return null
    }

    /** The front matter as a drawn block (the note's chip line), when the note has one. */
    fun frontMatterBlock(text: String): MdBlock? =
        frontMatterEnd(text)?.let { end -> MdBlock(0, end, 0, end, MdBlockKind.Properties) }

    /**
     * Flow 3: the chip line goes under the note's title. When the drawn front matter is followed
     * by a `# Title` line, the title's line comes first, then the chips, then the rest. Only the
     * order on screen changes; the offsets stay those of the text.
     */
    fun propertiesAfterTitle(text: String, segments: List<Segment>): List<Segment> {
        val first = segments.firstOrNull() as? Block ?: return segments
        if (first.block.kind != MdBlockKind.Properties) return segments
        val next = segments.getOrNull(1) as? Text ?: return segments
        if (next.start >= next.end || !Regex("^#[ \t]").containsMatchIn(text.substring(next.start, next.end))) return segments
        val nl = text.indexOf('\n', next.start).takeIf { it in next.start until next.end }
            ?: return listOf(next, first) + segments.drop(2)
        return listOf(Text(next.start, nl), first, Text(nl + 1, next.end, next.trailing)) + segments.drop(2)
    }

    /**
     * Moves [blocks] along with an edit that replaced [len] units at [at] with [inserted] units,
     * so the view stays right until the core has parsed the new text.
     */
    fun shift(blocks: List<MdBlock>, at: Int, len: Int, inserted: Int): List<MdBlock> {
        val delta = inserted - len
        if (delta == 0) return blocks
        fun move(p: Int) = if (p >= at + len) p + delta else if (p > at) at + inserted else p
        return blocks.map { b ->
            b.copy(
                start = move(b.start),
                end = maxOf(move(b.start), if (b.end >= at) b.end + delta else b.end),
                contentStart = move(b.contentStart),
                contentEnd = maxOf(move(b.contentStart), if (b.contentEnd >= at) b.contentEnd + delta else b.contentEnd),
                columns = b.columns.map { c -> c.copy(start = move(c.start), end = maxOf(move(c.start), if (c.end >= at) c.end + delta else c.end)) },
            )
        }
    }

    /**
     * Column widths as fractions that add up to 1 (MD-17): columns without a width share what is
     * left, and widths over 100% are scaled down.
     */
    fun widths(columns: List<MdColumn>): List<Float> {
        if (columns.isEmpty()) return emptyList()
        val given = columns.map { it.width.coerceAtLeast(0f) }
        val sum = given.sum()
        val missing = given.count { it == 0f }
        val raw = if (missing == 0) {
            given
        } else {
            val rest = if (sum < 1f) (1f - sum) / missing else (sum / (given.size - missing).coerceAtLeast(1))
            given.map { if (it == 0f) rest else it }
        }
        val total = raw.sum()
        return if (total <= 0f) columns.map { 1f / columns.size } else raw.map { it / total }
    }

    /** The lines of a callout's content without the `>` markers of its depth. */
    fun calloutBody(text: String, block: MdBlock): String {
        val start = block.contentStart.coerceIn(0, text.length)
        val end = block.contentEnd.coerceIn(start, text.length)
        if (start >= end) return ""
        val level = maxOf(1, block.depth)
        return text.substring(start, end).split('\n').joinToString("\n") { line ->
            var rest = line
            repeat(level) {
                val t = rest.trimStart(' ', '\t')
                rest = if (t.startsWith(">")) t.substring(1).let { if (it.startsWith(" ")) it.substring(1) else it } else t
            }
            rest
        }
    }

    /**
     * Which `base` block of the note starts at [start], counted from 0 among the note's `base`
     * blocks only: the core's `note.md#<index>` source for InkLibrary.baseQuery. Fences are
     * walked in order as the core does, so a fence inside another fence is not counted.
     */
    fun baseOrdinal(text: String, start: Int): Int {
        var n = 0
        var pos = 0
        var fence: String? = null
        for (line in text.split('\n')) {
            val lineStart = pos
            pos += line.length + 1
            if (lineStart >= start && fence == null) break
            val t = line.trimStart()
            val open = fence
            if (open == null) {
                val mark = when {
                    t.startsWith("```") -> "```"
                    t.startsWith("~~~") -> "~~~"
                    else -> continue
                }
                fence = mark
                if (t.trimStart(mark[0]).trim().split(Regex("\\s+")).firstOrNull() == "base") n++
            } else if (t.startsWith(open) && t.trimStart(open[0]).isBlank()) {
                fence = null
            }
        }
        return n
    }
}
