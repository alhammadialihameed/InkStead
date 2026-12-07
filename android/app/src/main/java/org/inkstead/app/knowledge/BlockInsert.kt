// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.TextEdit

/**
 * The formatting bar's and the Insert menu's blocks: callouts, formulas, tables, columns, code
 * blocks and handwriting blocks. Each takes the text with its selection and returns the new text and cursor. Blocks
 * go on lines of their own, so they never join the paragraph around them.
 */
object BlockInsert {
    private val TextEdit.collapsed: Boolean get() = selStart == selEnd

    /** Puts [block] on its own lines at the cursor (replacing the selection); [cursor] is inside [block]. */
    fun block(edit: TextEdit, block: String, cursor: Int): TextEdit {
        val text = edit.text
        val start = edit.selMin
        val end = edit.selMax
        val before = if (start > 0 && text[start - 1] != '\n') "\n" else ""
        val after = if (end < text.length && text[end] != '\n') "\n" else ""
        val out = text.substring(0, start) + before + block + after + text.substring(end)
        return TextEdit(out, start + before.length + cursor)
    }

    /**
     * A callout of [type]. With a selection, its lines become the body; without one, the cursor
     * waits on the empty body line.
     */
    fun callout(edit: TextEdit, type: String, folded: Boolean = false): TextEdit {
        val text = edit.text
        val header = "> [!$type]${if (folded) "-" else ""}\n"
        if (!edit.collapsed) {
            val last = if (edit.selMax > edit.selMin && text[edit.selMax - 1] == '\n') edit.selMax - 1 else edit.selMax
            val ls = MarkdownEditing.lineStart(text, edit.selMin)
            val le = MarkdownEditing.lineEnd(text, maxOf(edit.selMin, last))
            val body = text.substring(ls, le).split('\n').joinToString("\n") { if (it.isEmpty()) ">" else "> $it" }
            val out = text.substring(0, ls) + header + body + text.substring(le)
            return TextEdit(out, ls + header.length + body.length)
        }
        val head = header + "> "
        return block(edit, head, head.length)
    }

    fun embed(edit: TextEdit, path: String): TextEdit {
        val source = "![[$path]]"
        return block(edit, source, source.length)
    }

    /** A formula: `$…$` around a selection inside one line, else a `$$` block. */
    fun math(edit: TextEdit): TextEdit {
        val text = edit.text
        val inner = text.substring(edit.selMin, edit.selMax)
        if (!edit.collapsed && !inner.contains('\n')) {
            val out = text.substring(0, edit.selMin) + "$" + inner + "$" + text.substring(edit.selMax)
            return TextEdit(out, edit.selMin + 1, edit.selMin + 1 + inner.length)
        }
        return block(edit, "$$\n$inner\n$$", 3 + inner.length)
    }

    /** [n] columns of equal width (MD-17), the selection and the cursor in the first. */
    fun columns(edit: TextEdit, n: Int): TextEdit {
        val count = n.coerceIn(2, 4)
        val first = edit.text.substring(edit.selMin, edit.selMax).trimEnd('\n')
        val sb = StringBuilder(":::: {.columns}\n")
        var cursor = 0
        for (i in 0 until count) {
            sb.append("::: {.column}\n")
            if (i == 0) {
                sb.append(first)
                cursor = sb.length
            }
            sb.append("\n:::\n")
        }
        sb.append("::::")
        return block(edit, sb.toString(), cursor)
    }

    /** A fenced code block in [lang]; a selection becomes its code. */
    fun code(edit: TextEdit, lang: String): TextEdit {
        val inner = edit.text.substring(edit.selMin, edit.selMax).trimEnd('\n')
        val open = "```$lang\n"
        return block(edit, "$open$inner\n```", open.length + inner.length)
    }

    /** A table of two columns and one empty row, the cursor in its first cell. */
    fun table(edit: TextEdit): TextEdit {
        val head = "| Column | Column |\n| --- | --- |\n| "
        return block(edit, "$head |  |", head.length)
    }

    /** A Mermaid diagram with a small start, so the preview shows something right away. */
    fun mermaid(edit: TextEdit): TextEdit {
        val open = "```mermaid\n"
        val body = "flowchart LR\n  A --> B"
        return block(edit, "$open$body\n```", open.length + body.length)
    }

    /**
     * A handwriting block's embed line (from InkBlockHost.create), below the cursor's line. It
     * gets blank lines around it: right under a list item or a paragraph the embed was read as
     * part of that text, so the live view showed the raw line instead of the block.
     */
    fun inkBlock(edit: TextEdit, embed: String): TextEdit {
        val text = edit.text
        val at = MarkdownEditing.lineEnd(text, edit.selMax)
        val lineAbove = text.substring(MarkdownEditing.lineStart(text, at), at)
        val before = if (at > 0 && lineAbove.isNotBlank()) "\n" else ""
        val rest = text.substring(at).removePrefix("\n")
        val after = if (rest.isNotEmpty() && rest.substringBefore('\n').isNotBlank()) "\n" else ""
        return block(TextEdit(text, at), before + embed + after, before.length + embed.length)
    }
}
