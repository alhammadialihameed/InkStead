// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.TextEdit

/**
 * How the editor shows a note (#184, owner decision 10A). Both edit the same plain Markdown
 * file; the mode is only how the editor shows it.
 */
enum class EditorMode {
    /** Like a notes app: no marks, a row of worded buttons. The default. */
    Simple,

    /** Today's editor: Live, Source and Reading, property chips, the full bar. */
    Advanced,
    ;

    companion object {
        fun decode(value: String?): EditorMode? = entries.firstOrNull { it.name == value }
    }
}

/**
 * Which editor a note opens in: its own choice if it has one, else the device default, else
 * Simple, or Advanced while Lumen's Markdown is on (its Live view is the Advanced editor). Both are
 * app preferences on this device, keyed by the note's library path; [read] and [write] reach them
 * (a null value removes the key).
 */
class MarkdownEditorModeStore(
    private val read: (String) -> String?,
    private val write: (String, String?) -> Unit,
    private val lumenOn: () -> Boolean = { false },
) {
    /** The device default from More › Editor with "Use for every note", or Settings › Markdown. */
    var deviceDefault: EditorMode
        get() = EditorMode.decode(read(KEY_DEFAULT)) ?: if (lumenOn()) EditorMode.Advanced else EditorMode.Simple
        set(value) = write(KEY_DEFAULT, value.name)

    /** This note's own choice, null when it follows the device default. */
    fun override(path: String): EditorMode? = EditorMode.decode(read(KEY_NOTE + path))

    /** The mode a note opens in. */
    fun openMode(path: String): EditorMode = override(path) ?: deviceDefault

    /**
     * The choice from the mode sheet. With "Use for every note" on it becomes the device default
     * and this note follows it again; with it off it holds for this note only.
     */
    fun choose(mode: EditorMode, path: String, forEveryNote: Boolean) {
        if (forEveryNote) {
            deviceDefault = mode
            write(KEY_NOTE + path, null)
        } else {
            write(KEY_NOTE + path, mode.name)
        }
    }

    /** Settings › Markdown › Restore defaults: the default again; notes switched on their own keep their choice. */
    fun restoreDefault() = write(KEY_DEFAULT, null)

    companion object {
        const val KEY_DEFAULT = "markdown.editorMode"
        const val KEY_NOTE = "markdown.editorMode:"
    }
}

/** The text styles of the Aa button in Simple, as the heading control of the full bar offers them. */
enum class SimpleTextStyle(val prefix: String) {
    Title("# "),
    Heading("## "),
    Subheading("### "),
    Body(""),
    Quote("> "),
    ;

    companion object {
        private val marker = Regex("^(#{1,6} |> )")

        /** The style of a line. */
        fun of(line: String): SimpleTextStyle {
            val m = marker.find(line)?.value ?: return Body
            return when {
                m == "> " -> Quote
                m == "# " -> Title
                m == "## " -> Heading
                else -> Subheading
            }
        }

        /** The style of the line with the cursor. */
        fun current(text: String, offset: Int): SimpleTextStyle {
            val at = MarkdownEditing.lineStart(text, offset.coerceIn(0, text.length))
            return of(text.substring(at, MarkdownEditing.lineEnd(text, at)))
        }

        /** Sets every selected line to [style], in place of the heading or quote marker it had. */
        fun apply(e: TextEdit, style: SimpleTextStyle): TextEdit {
            var text = e.text
            var selStart = e.selStart
            var selEnd = e.selEnd
            var at = MarkdownEditing.lineStart(text, e.selMin)
            var lastEnd = e.selMax
            while (true) {
                val line = text.substring(at, MarkdownEditing.lineEnd(text, at))
                val oldLen = marker.find(line)?.value?.length ?: 0
                text = text.substring(0, at) + style.prefix + text.substring(at + oldLen)
                val shift = style.prefix.length - oldLen
                if (selStart >= at) selStart = (selStart + shift).coerceAtLeast(at)
                if (selEnd >= at) selEnd = (selEnd + shift).coerceAtLeast(at)
                lastEnd += shift
                val end = MarkdownEditing.lineEnd(text, at)
                if (end >= lastEnd || end >= text.length) break
                at = end + 1
            }
            return TextEdit(text, selStart, selEnd)
        }
    }
}

/** The plain Markdown edits of the Simple bar's Bold, List, Checklist and Link. */
object SimpleBarEdits {
    fun bold(e: TextEdit) = MarkdownEditing.wrap(e, "**")

    fun list(e: TextEdit) = MarkdownEditing.toggleLinePrefix(e, "- ")

    fun checklist(e: TextEdit) = MarkdownEditing.toggleLinePrefix(e, "- [ ] ")

    fun link(e: TextEdit) = MarkdownEditing.insertWikilink(e)
}
