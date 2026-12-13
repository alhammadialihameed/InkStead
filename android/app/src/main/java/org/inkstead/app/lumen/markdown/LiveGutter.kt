// SPDX-License-Identifier: GPL-3.0-or-later
package org.inkstead.app.lumen.markdown

import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.ResolvedTextDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.markdown.InlineFormulas
import org.inkstead.app.markdown.InlineMath
import org.inkstead.app.markdown.LiveLine

/** A first or second level heading in Live: the offset its line starts at and its level. */
internal data class LiveHeading(val start: Int, val level: Int)

internal object LiveGutter {
    /** The page's left margin the board's `.md-gut` needs: the label sits 46 dp before the text. */
    val reach = 46.dp

    /** The H1 and H2 lines of [lines], by where they start in the note. */
    fun headings(lines: List<LiveLine>): List<LiveHeading> {
        val out = ArrayList<LiveHeading>()
        var start = 0
        for (line in lines) {
            line.spans.firstOrNull { it.kind == MdSpanKind.Heading && it.level in 1..2 }?.let { out += LiveHeading(start, it.level) }
            start += line.source.length
        }
        return out
    }
}

/**
 * The tablet board's heading gutter (`.md-gut`): "H1" or "H2" in the margin before each such heading, centred on its
 * first line, in the quiet mark colour. Drawn outside the text, so the text and its offsets stay as they are.
 */
internal fun Modifier.liveHeadingGutter(
    headings: List<LiveHeading>,
    textLength: Int,
    formulas: InlineFormulas,
    color: Color,
    measurer: TextMeasurer,
    layout: () -> TextLayoutResult?,
): Modifier {
    if (headings.isEmpty()) return this
    val mapping = InlineMath.Mapping(formulas.slots.map { it.start to it.end }, textLength)
    val style = TextStyle(color = color, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, letterSpacing = 0.04.em)
    val labels = listOf("H1", "H2").map { measurer.measure(it, style) }
    return drawBehind {
        val result = layout() ?: return@drawBehind
        if (result.layoutInput.text.length != mapping.originalToTransformed(textLength)) return@drawBehind
        val reach = LiveGutter.reach.toPx()
        headings.forEach { h ->
            val o = mapping.originalToTransformed(h.start).coerceAtMost(result.layoutInput.text.length)
            val line = result.getLineForOffset(o)
            val mid = (result.getLineTop(line) + result.getLineBottom(line)) / 2f
            val label = labels[h.level - 1]
            val rtl = result.getParagraphDirection(o) == ResolvedTextDirection.Rtl
            val x = if (rtl) size.width + reach - label.size.width else -reach
            drawText(label, topLeft = Offset(x, mid - label.size.height / 2f))
        }
    }
}
