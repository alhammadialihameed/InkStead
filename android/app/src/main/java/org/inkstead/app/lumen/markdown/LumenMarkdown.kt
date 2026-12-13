// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import org.inkstead.app.design.ReadingFont
import androidx.compose.ui.text.style.TextDirection
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import org.inkstead.app.design.InkTokens

/**
 * The Markdown editor in the Lumen design (LumenFlags.markdown), as the editor provides it to its pieces: null while
 * the flag is off, so every piece draws as it did. [wide] is the tablet look: the floating formatting bar, the
 * side panels on the grouped canvas and the full title bar.
 */
@Immutable
data class LumenMarkdownLook(val wide: Boolean)

/** The Lumen look of the open note's editor, or null when its flag is off. */
val LocalLumenMarkdown = staticCompositionLocalOf<LumenMarkdownLook?> { null }

/**
 * The note text of the Lumen editor (board `Markdown`, tokens `md-*` and `ar-*`). Live uses system sans for Latin and Inkstead Text for Arabic,
 * whose Arabic is Markazi Text scaled to the Latin's optical size, so one size serves both scripts; Arabic lines get
 * the taller `ar-*` line heights. No letter spacing anywhere in the note: Arabic letters join, and spacing would
 * break them apart. The core's spans do the Markdown; this only looks at which script a line starts in.
 */
object LumenMarkdownText {
    /**
     * Whether Live draws a Markdown table as a grid of editable cells. Off in this round: after Redo of a cell edit
     * with a pipe the table can stay as text, so the editor shows tables as their text, as before, until that is fixed.
     */
    const val TABLE_GRID = false

    /**
     * Each paragraph takes the direction of its first strong letter (an Arabic line reads from the right in an
     * English interface, and an English line from the left in Arabic); a line without one follows the interface.
     */
    val direction: TextDirection = TextDirection.Content

    /** The body style on top of the editor's own (font and size from the `md-body` token). */
    fun body(base: TextStyle): TextStyle = base.copy(letterSpacing = 0.sp, textDirection = direction)

    /** Only replace the bundled reading default. Preserve a style supplied by the user. */
    fun liveBody(base: TextStyle, wide: Boolean): TextStyle {
        val size = if (wide) 17f else 16f
        return body(base).copy(
            fontFamily = if (base.fontFamily == null || base.fontFamily == ReadingFont) FontFamily.SansSerif else base.fontFamily,
            fontSize = size.sp,
            lineHeight = (size * 1.62f).sp,
            lineHeightStyle = liveLineHeight,
        )
    }

    /**
     * Minimum takes its height from the first line of a paragraph only. Live headings are their own paragraphs
     * (see styleMarkdown), so the 32 sp title on top of a note does not set the height of every body line.
     */
    val liveLineHeight = LineHeightStyle(
        alignment = LineHeightStyle.Alignment.Proportional,
        trim = LineHeightStyle.Trim.Both,
        mode = LineHeightStyle.Mode.Minimum,
    )

    /** The heading weight of the board: bold, where the classic editor uses semibold. */
    val headingWeight = androidx.compose.ui.text.font.FontWeight.Bold

    /**
     * Whether [line] reads right to left: its first strong letter is Arabic, Hebrew or another right-to-left
     * script. Null when it has no strong letter (an empty line, digits, punctuation, a Markdown mark alone).
     */
    fun firstStrongIsRtl(line: CharSequence): Boolean? {
        for (c in line) {
            when (Character.getDirectionality(c)) {
                Character.DIRECTIONALITY_LEFT_TO_RIGHT -> return false
                Character.DIRECTIONALITY_RIGHT_TO_LEFT, Character.DIRECTIONALITY_RIGHT_TO_LEFT_ARABIC -> return true
            }
        }
        return null
    }

    /** The line height of an Arabic line: `ar-heading` for a heading, `ar-body` for the rest. */
    fun arabicLineHeight(heading: Boolean): TextUnit =
        if (heading) InkTokens.LineHeight.arHeading else InkTokens.LineHeight.arBody

    /**
     * The reading view's Lumen style, after the classic one (board `md-read`): the reading face two points larger
     * with line height 1.7, bold and tighter headings, checked tasks struck through in the muted colour, and tables
     * on a rounded card with a quiet head row. Arabic paragraphs (each takes its own direction already) get more
     * room, and nothing in the note has letter spacing.
     */
    fun readingCss(ink: InkTokens.Colors): String {
        fun css(c: androidx.compose.ui.graphics.Color): String {
            val argb = c.toArgb()
            return "rgba(${(argb shr 16) and 0xFF}, ${(argb shr 8) and 0xFF}, ${argb and 0xFF}, ${"%.3f".format(java.util.Locale.ROOT, c.alpha)})"
        }
        val size = InkTokens.TypeSize.mdBody.value + 2
        return """
body { font-size: ${size}px; line-height: 1.7; letter-spacing: 0; }
:is(p, li, blockquote):dir(rtl) { line-height: 1.9; }
h1, h2, h3 { font-weight: 700; line-height: 1.2; margin: 1.1em 0 0.4em; letter-spacing: 0; }
li:has(> input[type=checkbox]:checked) { color: ${css(ink.onSurfaceMuted)}; text-decoration: line-through; }
table { border-collapse: separate; border-spacing: 0; border: 1px solid ${css(ink.outline)}; border-radius: 14px; }
td, th { border: 0; border-top: 1px solid ${css(ink.outline)}; padding: 9px 14px; }
tr:first-child > th, tr:first-child > td { border-top: 0; }
th { background: ${css(ink.surfaceGrouped)}; color: ${css(ink.onSurfaceMuted)}; font-weight: 600; text-align: start; }
""".trimIndent()
    }

    /**
     * Whether the note has nothing to read yet: no text at all, or only the `# Title` line a new note starts with.
     * Then the editor shows the board's empty note state under it.
     */
    fun isEmptyNote(text: String): Boolean {
        val lines = text.lineSequence().filter { it.isNotBlank() }.take(2).toList()
        return lines.isEmpty() || (lines.size == 1 && lines[0].trimStart().startsWith("# "))
    }
}
