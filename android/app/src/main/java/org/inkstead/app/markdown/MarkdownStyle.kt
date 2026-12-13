// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.ParagraphStyle
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.OffsetMapping
import androidx.compose.ui.text.input.TransformedText
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.lumen.markdown.LumenMarkdownText

/** The colors the editor styles Markdown with, taken from the current theme's tokens. */
data class MarkdownColors(
    val text: Color,
    val muted: Color,
    val accent: Color,
    val tagBackground: Color,
    val tagText: Color,
    val codeBackground: Color,
    val highlight: Color,
    /** The syntax marks off the cursor's line in live view: the muted text mixed into the page, opaque. */
    val faded: Color = muted,
    /** Lumen Live: the marks on the cursor's line (board `.md-mk`, label 4), quieter than the words. */
    val mark: Color = muted,
) {
    companion object {
        fun from(ink: InkTokens.Colors, dark: Boolean) = MarkdownColors(
            text = ink.onSurface,
            muted = ink.onSurfaceMuted,
            accent = ink.accent,
            tagBackground = ink.accentContainer,
            tagText = ink.onAccentContainer,
            codeBackground = ink.surfaceSunken,
            // The yellow highlighter mixed into the page (opaque), dimmed in the dark theme so the light text stays readable.
            highlight = androidx.compose.ui.graphics.lerp(ink.surface, InkTokens.Ink.hlYellow, if (dark) 0.35f else 0.6f),
            faded = androidx.compose.ui.graphics.lerp(ink.surface, ink.onSurfaceMuted, FADED_MIX),
            mark = androidx.compose.ui.graphics.lerp(ink.surface, ink.onSurfaceMuted, MARK_MIX),
        )
    }
}

/** The base text style of the editor: Markdown body from the tokens. */
val MarkdownBodyStyle = TextStyle(
    fontFamily = ReadingFont,
    fontSize = InkTokens.TypeSize.mdBody,
    lineHeight = InkTokens.LineHeight.mdBody,
    fontWeight = InkTokens.FontWeights.mdBody,
)

/**
 * Builds the styled source for the source and live views from the core's spans (MD-01). The
 * text itself never changes, so offsets map one to one. In live view the syntax markers fade
 * except on the lines that hold the cursor or selection, like Obsidian's Live Preview.
 *
 * Spans may be from a slightly older text while the core catches up; every range is clamped.
 */
fun styleMarkdown(
    text: String,
    spans: List<MdSpan>,
    colors: MarkdownColors,
    live: Boolean,
    selection: IntRange,
    hideMarks: Boolean = false,
    /** The Lumen editor (LumenFlags.markdown): bold headings, and Arabic lines on the taller `ar-*` line heights. */
    lumen: Boolean = false,
    // Set by the incremental editor, whose spans and selection are local to one line.
    revealLine: Boolean? = null,
    wide: Boolean = false,
): AnnotatedString {
    val builder = AnnotatedString.Builder(text)
    val activeStart = MarkdownEditing.lineStart(text, selection.first.coerceIn(0, text.length))
    val activeEnd = MarkdownEditing.lineEnd(text, selection.last.coerceIn(0, text.length))
    val headingLines = HashSet<Int>()
    // Lines that already carry a paragraph style over several lines (folded front matter); Lumen adds none there.
    val foldedRanges = ArrayList<IntRange>()
    val code = SpanStyle(fontFamily = FontFamily.Monospace, fontSize = InkTokens.TypeSize.code, background = colors.codeBackground)

    val hidden = mutableListOf<MdSpan>()
    // Lumen Live task boxes, applied last like the hidden marks: (start, end, style).
    val taskMarks = mutableListOf<Triple<Int, Int, SpanStyle>>()
    val liveLine = revealLine != null
    val bodySize = if (wide) 17f else 16f
    if (liveLine && LumenMarkdownText.firstStrongIsRtl(text) == true) {
        builder.addStyle(SpanStyle(fontFamily = ReadingFont), 0, text.length)
    }
    for (s in spans) {
        val start = s.start.coerceIn(0, text.length)
        val end = s.end.coerceIn(start, text.length)
        if (start == end) continue
        val style: SpanStyle? = when (s.kind) {
            MdSpanKind.Heading -> {
                val lineStart = MarkdownEditing.lineStart(text, start)
                val lineEnd = MarkdownEditing.lineEnd(text, start)
                if (lineEnd > lineStart && headingLines.add(lineStart)) {
                    val arabic = lumen && LumenMarkdownText.firstStrongIsRtl(text.subSequence(lineStart, lineEnd)) == true
                    val height = if (arabic) LumenMarkdownText.arabicLineHeight(heading = true) else headingLineHeight(s.level)
                    // A paragraph ending just before a newline creates a second blank line in Compose.
                    if (!liveLine || arabic) {
                        builder.addStyle(ParagraphStyle(lineHeight = height), lineStart, lineEnd)
                    } else {
                        // A Live line ends with its newline: the paragraph takes it in, so no blank line follows.
                        val size = if (s.level == 1) 2 * bodySize else if (s.level == 2) 1.3f * bodySize else headingSize(s.level).value
                        builder.addStyle(
                            ParagraphStyle(lineHeight = (size * 1.25f).sp, lineHeightStyle = LumenMarkdownText.liveLineHeight),
                            lineStart, minOf(lineEnd + 1, text.length),
                        )
                    }
                }
                val latinHeading = lumen && live && LumenMarkdownText.firstStrongIsRtl(text.subSequence(lineStart, lineEnd)) == false
                SpanStyle(
                    fontSize = when {
                        liveLine && s.level == 1 -> (2 * bodySize).sp
                        liveLine && s.level == 2 -> (1.3f * bodySize).sp
                        else -> headingSize(s.level)
                    },
                    fontWeight = if (lumen) LumenMarkdownText.headingWeight else FontWeight.SemiBold,
                    fontFamily = if (latinHeading && !liveLine) FontFamily.SansSerif else null,
                )
            }
            MdSpanKind.Bold -> SpanStyle(fontWeight = FontWeight.Bold)
            MdSpanKind.Italic -> SpanStyle(fontStyle = FontStyle.Italic)
            MdSpanKind.Strike -> SpanStyle(textDecoration = TextDecoration.LineThrough)
            MdSpanKind.Highlight -> SpanStyle(background = colors.highlight)
            MdSpanKind.InlineCode, MdSpanKind.CodeBlock, MdSpanKind.Math -> code
            MdSpanKind.Quote -> SpanStyle(color = colors.muted, fontStyle = FontStyle.Italic)
            MdSpanKind.ListMarker -> SpanStyle(color = colors.accent, fontWeight = FontWeight.SemiBold)
            MdSpanKind.TaskOpen, MdSpanKind.TaskDone -> {
                if (lumen && liveLine && org.inkstead.app.lumen.markdown.LiveTasks.isBox(text, start)) {
                    val lineStart = MarkdownEditing.lineStart(text, start)
                    val lineEnd = MarkdownEditing.lineEnd(text, start)
                    if (lineEnd > lineStart && headingLines.add(lineStart)) {
                        // Board `.md-tasks li`: 38 px row height on 16 px body (2.375x), centered vertically.
                        builder.addStyle(
                            ParagraphStyle(lineHeight = (bodySize * 2.375f).sp, lineHeightStyle = LumenMarkdownText.liveLineHeight),
                            lineStart, minOf(lineEnd + 1, text.length),
                        )
                    }
                    if (revealLine == true) {
                        taskMarks += Triple(start, start + 3, SpanStyle(color = colors.mark))
                    } else {
                        // Off the cursor's line the box is drawn (LiveTasks): the bullet goes, the brackets stay in
                        // the text, clear, and make room for the box.
                        org.inkstead.app.lumen.markdown.LiveTasks.bulletBefore(text, start)?.let { bullet ->
                            taskMarks += Triple(bullet, start, HiddenMark)
                        }
                        taskMarks += Triple(start, start + 3, TaskBoxRoom)
                    }
                    if (s.kind == MdSpanKind.TaskDone) {
                        var word = start + 3
                        while (word < end && (text[word] == ' ' || text[word] == '\t')) word++
                        if (word < end) {
                            builder.addStyle(SpanStyle(color = colors.muted, textDecoration = TextDecoration.LineThrough), word, end)
                        }
                    }
                    null
                } else {
                    if (s.kind == MdSpanKind.TaskDone) SpanStyle(color = colors.muted, textDecoration = TextDecoration.LineThrough) else null
                }
            }
            MdSpanKind.Link, MdSpanKind.Url -> SpanStyle(color = colors.accent, textDecoration = TextDecoration.Underline)
            MdSpanKind.Wikilink, MdSpanKind.Embed -> if (lumen && live) {
                SpanStyle(color = colors.tagText, background = colors.tagBackground, fontWeight = FontWeight.Medium)
            } else SpanStyle(color = colors.accent)
            MdSpanKind.Tag -> SpanStyle(color = colors.tagText, background = colors.tagBackground)
            MdSpanKind.FrontMatter -> if (hideMarks) {
                // Simple (#184): the properties stay in Note info; their lines fold away.
                val foldEnd = MarkdownEditing.lineEnd(text, end - 1)
                builder.addStyle(ParagraphStyle(lineHeight = HIDDEN_SIZE), start, foldEnd)
                foldedRanges += start..foldEnd
                HiddenMark
            } else {
                SpanStyle(color = colors.muted, fontFamily = FontFamily.Monospace, fontSize = InkTokens.TypeSize.code)
            }
            MdSpanKind.Rule, MdSpanKind.Comment -> SpanStyle(color = colors.muted)
            MdSpanKind.Table -> SpanStyle(fontFamily = FontFamily.Monospace, fontSize = InkTokens.TypeSize.code)
            MdSpanKind.MathBlock, MdSpanKind.Mermaid -> code
            MdSpanKind.Callout -> SpanStyle(color = colors.accent, fontWeight = FontWeight.SemiBold)
            MdSpanKind.CodeLang, MdSpanKind.Div, MdSpanKind.ColumnBreak, MdSpanKind.SlideBreak ->
                SpanStyle(color = colors.muted, fontFamily = FontFamily.Monospace, fontSize = InkTokens.TypeSize.code)
            MdSpanKind.SpeakerNote -> SpanStyle(color = colors.muted, fontStyle = FontStyle.Italic)
            MdSpanKind.TaskField -> SpanStyle(color = colors.accent)
            MdSpanKind.Syntax -> {
                val active = revealLine ?: (start <= activeEnd && end >= activeStart)
                if (hideMarks) {
                    // Simple (#184): no marks on any line, the cursor's line too.
                    HiddenMark
                } else if (lumen && live && !active) {
                    // Apply last so a heading or link span cannot make its own marks visible.
                    hidden += s
                    null
                } else if (live && !active) {
                    SpanStyle(color = colors.faded)
                } else if (lumen && liveLine) {
                    // The board's active block: its marks quiet (label 4), never bold or italic with their words.
                    taskMarks += Triple(start, end, SpanStyle(color = colors.mark, fontWeight = FontWeight.Normal, fontStyle = FontStyle.Normal))
                    null
                } else {
                    SpanStyle(color = colors.muted)
                }
            }
        }
        if (style != null) builder.addStyle(style, start, end)
    }
    for (s in hidden) builder.addStyle(HiddenMark, s.start.coerceAtLeast(0), s.end.coerceAtMost(text.length))
    for ((from, to, style) in taskMarks) builder.addStyle(style, from.coerceIn(0, text.length), to.coerceIn(0, text.length))
    if (lumen) addArabicLines(builder, text, headingLines, foldedRanges)
    return builder.toAnnotatedString()
}

/**
 * Lumen: each line that starts in Arabic (or another right-to-left script) gets the `ar-body` line height, so its
 * marks above and below the letters have room. Headings have theirs already; folded lines keep theirs.
 */
private fun addArabicLines(builder: AnnotatedString.Builder, text: String, headingLines: Set<Int>, folded: List<IntRange>) {
    var lineStart = 0
    while (lineStart < text.length) {
        val lineEnd = MarkdownEditing.lineEnd(text, lineStart)
        if (lineEnd > lineStart && lineStart !in headingLines && folded.none { lineStart in it || lineEnd in it } &&
            LumenMarkdownText.firstStrongIsRtl(text.subSequence(lineStart, lineEnd)) == true
        ) {
            builder.addStyle(ParagraphStyle(lineHeight = LumenMarkdownText.arabicLineHeight(heading = false)), lineStart, lineEnd)
        }
        lineStart = lineEnd + 1
    }
}

private const val FADED_MIX = 0.18f
private const val MARK_MIX = 0.5f

/** The brackets of a drawn task box: clear, spaced out to the box's width and the board's 12 dp gap. */
private val TaskBoxRoom = SpanStyle(color = Color.Transparent, letterSpacing = 0.3.em)

/** A mark Simple hides: still in the text, one to one, drawn clear and almost without width. */
private val HIDDEN_SIZE = 0.1.sp
private val HiddenMark = SpanStyle(color = Color.Transparent, fontSize = HIDDEN_SIZE)

private fun headingSize(level: Int) = when (level) {
    1 -> InkTokens.TypeSize.mdH1
    2 -> InkTokens.TypeSize.mdH2
    3 -> InkTokens.TypeSize.mdH3
    else -> InkTokens.TypeSize.mdBody
}

private fun headingLineHeight(level: Int) = when (level) {
    1 -> InkTokens.LineHeight.mdH1
    2 -> InkTokens.LineHeight.mdH2
    3 -> InkTokens.LineHeight.mdH3
    else -> InkTokens.LineHeight.mdBody
}

/**
 * Shows [styled] when it matches the field's text, plain text otherwise. Offsets are unchanged,
 * except that in live view each of [formulas] stands in for its source (see [InlineMath]).
 */
class MarkdownTransformation(
    private val styled: AnnotatedString,
    private val formulas: InlineFormulas = InlineFormulas.Empty,
) : VisualTransformation {
    override fun filter(text: AnnotatedString): TransformedText {
        if (styled.text != text.text) return TransformedText(text, OffsetMapping.Identity)
        val t = text.text
        val fits = formulas.slots.all { it.end <= t.length && t[it.start] == '$' && t[it.end - 1] == '$' }
        return if (fits) InlineMath.transform(styled, formulas.slots) else TransformedText(styled, OffsetMapping.Identity)
    }

    override fun equals(other: Any?): Boolean = other is MarkdownTransformation && other.styled == styled && other.formulas === formulas

    override fun hashCode(): Int = styled.hashCode() * 31 + System.identityHashCode(formulas)
}
