// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.markdown

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.unit.dp
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.MdSpan
import org.inkstead.app.library.MdSpanKind

/** Line-local offsets let an insertion above a paragraph reuse all its styles. */
internal data class LiveLine(val source: String, val spans: List<MdSpan>)

/** Index the core result on the parser's dispatcher, including spans crossing line breaks. */
internal class LiveDocument(val text: String, spans: List<MdSpan>) {
    val starts = buildList {
        add(0)
        text.forEachIndexed { at, c -> if (c == '\n') add(at + 1) }
    }
    val lines: List<LiveLine>

    init {
        val byLine = Array(starts.size) { mutableListOf<MdSpan>() }
        for (span in spans) {
            if (span.start !in text.indices || span.end !in (span.start + 1)..text.length) continue
            var i = lineAt(span.start)
            while (i < starts.size && starts[i] < span.end) {
                val start = starts[i]
                val from = maxOf(start, span.start)
                val to = minOf(span.end, starts.getOrNull(i + 1)?.minus(1) ?: text.length)
                if (to > from) byLine[i].add(span.copy(start = from - start, end = to - start))
                i++
            }
        }
        lines = starts.mapIndexed { i, start ->
            LiveLine(text.substring(start, starts.getOrNull(i + 1) ?: text.length), byLine[i])
        }
    }

    private fun lineAt(offset: Int) = starts.binarySearch(offset).let { if (it >= 0) it else -it - 2 }

    /** Never apply stale syntax offsets to newly inserted prose while waiting for the parser. */
    fun forText(now: String): List<LiveLine> {
        val edit = MarkdownEditing.diff(text, now) ?: return lines
        val first = lineAt(edit.start)
        val after = lineAt(edit.start + edit.len) + 1
        val end = (starts.getOrNull(after) ?: text.length) + edit.inserted.length - edit.len
        return buildList {
            addAll(lines.subList(0, first))
            // Preserve emphasis around a single-line edit. Drop any syntax mark hit by the edit.
            val sameLine = after == first + 1 && '\n' !in edit.inserted
            var pos = starts[first]
            while (pos < end) {
                val next = minOf(end, MarkdownEditing.lineEnd(now, pos) + 1)
                val spans = if (sameLine) {
                    val at = edit.start - pos
                    val delta = edit.inserted.length - edit.len
                    lines[first].spans.mapNotNull { span ->
                        when {
                            span.end <= at -> span
                            span.start >= at + edit.len -> span.copy(start = span.start + delta, end = span.end + delta)
                            span.kind == MdSpanKind.Syntax -> null
                            span.start < at && span.end >= at + edit.len -> span.copy(end = span.end + delta)
                            else -> null
                        }
                    }
                } else emptyList()
                add(LiveLine(now.substring(pos, next), spans))
                pos = next
            }
            addAll(lines.subList(after, lines.size))
        }
    }
}

/**
 * Keep only this note's current line styles. Rebuilding the field's AnnotatedString still copies
 * ranges, but does not rerun styling, script detection or mark handling for unchanged blocks.
 */
internal class LiveMarkdownStyler(private val colors: MarkdownColors, private val wide: Boolean) {
    private data class Key(val line: LiveLine, val reveal: Boolean)
    private var cache = emptyMap<Key, AnnotatedString>()
    var styledLines = 0
        private set

    fun style(lines: List<LiveLine>, selection: IntRange): AnnotatedString {
        val next = HashMap<Key, AnnotatedString>()
        val result = AnnotatedString.Builder()
        styledLines = 0
        for (line in lines) {
            val end = result.length + line.source.length
            val active = selection.last >= result.length && selection.first < end
            val syntax = line.spans.any { it.kind == MdSpanKind.Syntax }
            // Tables stay editable as source until the core exposes cell ranges.
            // A task line shows its source on the cursor's line and a drawn box elsewhere (LiveTasks).
            val task = org.inkstead.app.lumen.markdown.LiveTasks.hasTask(line)
            val reveal = (syntax || task) && (active || line.spans.any { it.kind == MdSpanKind.Table })
            val key = Key(line, reveal)
            val part = next.getOrPut(key) {
                cache[key] ?: run {
                    styledLines++
                    styleMarkdown(line.source, line.spans, colors, live = true, selection = 0..0,
                        lumen = true, revealLine = reveal, wide = wide)
                }
            }
            result.append(part)
        }
        cache = next
        return result.toAnnotatedString()
    }
}

/** Draw behind the actual wrapped lines, leaving selection, accessibility and IME text untouched. */
internal fun Modifier.liveCursorBlock(
    text: String,
    cursor: Int?,
    formulas: InlineFormulas,
    tint: Color,
    dark: Boolean,
    layout: () -> TextLayoutResult?,
): Modifier {
    if (cursor == null || cursor !in 0..text.length) return this
    val start = MarkdownEditing.lineStart(text, cursor)
    val end = MarkdownEditing.lineEnd(text, cursor)
    if (start == end) return this
    val mapping = InlineMath.Mapping(formulas.slots.map { it.start to it.end }, text.length)
    return drawBehind {
        val result = layout() ?: return@drawBehind
        if (result.layoutInput.text.length != mapping.originalToTransformed(text.length)) return@drawBehind
        val top = result.getLineTop(result.getLineForOffset(mapping.originalToTransformed(start)))
        val bottom = result.getLineBottom(result.getLineForOffset(mapping.originalToTransformed(end - 1)))
        val x = 12.dp.toPx()
        val y = 6.dp.toPx()
        drawRoundRect(tint, Offset(-x, top - y), Size(size.width + 2 * x, bottom - top + 2 * y),
            cornerRadius = CornerRadius(10.dp.toPx()), alpha = if (dark) .36f else .18f)
    }
}
