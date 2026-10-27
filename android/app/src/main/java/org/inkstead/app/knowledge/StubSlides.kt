// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.library.StubMarkdown

/**
 * Slides for the stub (MD-20, LRN-12): Obsidian Slides' split on a `---` line with a blank line
 * before and after, outside code; front matter is not a slide. Speaker notes in all three forms:
 * `%% ... %%`, a `note:` line (to the end of the slide) and `<!-- ... -->`.
 */
object StubSlides {
    private val fence = Regex("^[ \\t]{0,3}(```|~~~)")
    private val notesComment = Regex("%%([\\s\\S]*?)%%|<!--([\\s\\S]*?)-->")
    private val noteLine = Regex("(?m)^note:[ \\t]*")

    /** Source ranges of the slides of [text], as start (inclusive) to end (exclusive). */
    fun ranges(text: String): List<Pair<Int, Int>> {
        val fm = StubMarkdown.frontMatterEnd(text)
        val body = if (fm > 0 && fm < text.length && text[fm] == '\n') fm + 1 else fm
        val lines = text.substring(body).split('\n')
        val out = ArrayList<Pair<Int, Int>>()
        var start = body
        var offset = body
        var inCode = false
        for ((i, l) in lines.withIndex()) {
            if (fence.containsMatchIn(l)) inCode = !inCode
            val isBreak = !inCode && l.trimEnd() == "---" &&
                lines.getOrNull(i - 1)?.isBlank() == true && lines.getOrNull(i + 1)?.isBlank() != false
            if (isBreak) {
                out += start to offset
                start = (offset + l.length + 1).coerceAtMost(text.length)
            }
            offset += l.length + 1
        }
        out += start to text.length
        return out
    }

    fun deck(text: String): SlideDeck {
        val props = StubMarkdown.properties(text).associate { it.key to it.value }
        val slides = ranges(text).map { (start, end) ->
            val source = text.substring(start, end)
            val notes = StringBuilder()
            var shown = notesComment.replace(source) { m ->
                notes.append((m.groupValues[1] + m.groupValues[2]).trim()).append('\n')
                ""
            }
            val note = noteLine.find(shown)
            if (note != null) {
                notes.append(shown.substring(note.range.last + 1).trim())
                shown = shown.substring(0, note.range.first)
            }
            Slide(start, end, StubMarkdown.html(shown) { null }, notes.toString().trim())
        }
        return SlideDeck(props["aspect"] ?: "16:9", props["theme"] ?: "default", isRtl(text), slides)
    }

    /** True when the first strong non-ASCII-Latin letter of [text] is right to left. */
    fun isRtl(text: String): Boolean {
        for (c in text) {
            when (Character.getDirectionality(c)) {
                Character.DIRECTIONALITY_RIGHT_TO_LEFT, Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC -> return true
                // Front matter keys and Markdown are Latin; only letters outside ASCII count.
                Character.DIRECTIONALITY_LEFT_TO_RIGHT -> if (c.code >= 0x80) return false
            }
        }
        return false
    }
}
