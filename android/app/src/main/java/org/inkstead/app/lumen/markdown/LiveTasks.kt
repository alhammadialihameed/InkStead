// SPDX-License-Identifier: GPL-3.0-or-later
package org.inkstead.app.lumen.markdown

import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.style.ResolvedTextDirection
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import org.inkstead.app.markdown.InlineFormulas
import org.inkstead.app.markdown.InlineMath
import org.inkstead.app.markdown.LiveLine
import org.inkstead.app.library.MdSpanKind

/** A task's box in Live: [start] is the offset of its `[`, [done] whether it holds an x. */
internal data class LiveTaskBox(val start: Int, val done: Boolean, val label: String)

/**
 * Live view tasks (board `.md-tasks`): off the cursor's line a `- [ ]` item shows a rounded box instead of its marks,
 * and a tap on the box writes `[x]` or `[ ]` back. The note's text is never rewritten: the marks stay in the text,
 * drawn clear, and a toggle changes the one character between the brackets (one undo step).
 */
internal object LiveTasks {
    /** True when [text] holds a task box `[ ]`, `[x]` or `[X]` at [at]. */
    fun isBox(text: CharSequence, at: Int): Boolean =
        at >= 0 && at + 2 < text.length && text[at] == '[' && text[at + 2] == ']' && text[at + 1] in " xX"

    /** The bullet (`-`, `*` or `+`) before the box at [box] when only indent, the bullet and spaces lie before it. */
    fun bulletBefore(text: CharSequence, box: Int): Int? {
        var i = box - 1
        if (i < 0 || text[i] != ' ' && text[i] != '\t') return null
        while (i >= 0 && (text[i] == ' ' || text[i] == '\t')) i--
        if (i < 0 || text[i] !in "-*+") return null
        val bullet = i
        i--
        while (i >= 0 && (text[i] == ' ' || text[i] == '\t')) i--
        return bullet.takeIf { i < 0 || text[i] == '\n' }
    }

    /** True when [line] holds a task item. */
    fun hasTask(line: LiveLine): Boolean = line.spans.any { it.kind == MdSpanKind.TaskOpen || it.kind == MdSpanKind.TaskDone }

    /**
     * The boxes to draw: every task on a line the cursor is not on ([active] as the styler gets it). Spans that are
     * older than the text (the core still parsing) are skipped when the brackets are no longer where they said.
     */
    fun boxes(lines: List<LiveLine>, active: IntRange): List<LiveTaskBox> {
        val out = ArrayList<LiveTaskBox>()
        var start = 0
        for (line in lines) {
            val end = start + line.source.length
            val isActive = active.last >= start && active.first < end
            if (!isActive) {
                line.spans.firstOrNull { it.kind == MdSpanKind.TaskOpen || it.kind == MdSpanKind.TaskDone }?.let { span ->
                    if (isBox(line.source, span.start)) {
                        val label = line.source.substring(span.start + 3).trim()
                        out += LiveTaskBox(start + span.start, line.source[span.start + 1] != ' ', label)
                    }
                }
            }
            start = end
        }
        return out
    }

    /** The text with the box at [box] ticked or unticked; null when no box is there any more. */
    fun toggled(text: String, box: Int): String? {
        if (!isBox(text, box)) return null
        val mark = if (text[box + 1] == ' ') 'x' else ' '
        return buildString(text.length) {
            append(text, 0, box + 1)
            append(mark)
            append(text, box + 2, text.length)
        }
    }
}

/** Colours of the drawn boxes: the open ring, the done fill and its check. */
internal data class LiveTaskColors(val ring: Color, val fill: Color, val check: Color)

/**
 * Draws [boxes] (offsets local to this field's [text]) over their clear marks and turns a tap on one into
 * [onToggle]. A box answers a 48 dp square around it; TalkBack gets one action per box.
 */
internal fun Modifier.liveTaskBoxes(
    boxes: List<LiveTaskBox>,
    textLength: Int,
    formulas: InlineFormulas,
    colors: LiveTaskColors,
    actionLabel: (LiveTaskBox) -> String,
    layout: () -> TextLayoutResult?,
    onToggle: (Int) -> Unit,
): Modifier {
    if (boxes.isEmpty()) return this
    val mapping = InlineMath.Mapping(formulas.slots.map { it.start to it.end }, textLength)
    fun rects(result: TextLayoutResult, density: Density): List<Pair<LiveTaskBox, Rect>> {
        if (result.layoutInput.text.length != mapping.originalToTransformed(textLength)) return emptyList()
        val size = with(density) { (result.layoutInput.style.fontSize.toPx() * 1.375f).coerceAtLeast(16.dp.toPx()) }
        return boxes.mapNotNull { box ->
            val o = mapping.originalToTransformed(box.start)
            if (o + 2 >= result.layoutInput.text.length) return@mapNotNull null
            val a = result.getBoundingBox(o)
            val b = result.getBoundingBox(o + 2)
            val line = result.getLineForOffset(o)
            val mid = (result.getLineTop(line) + result.getLineBottom(line)) / 2f
            val rtl = result.getParagraphDirection(o) == ResolvedTextDirection.Rtl
            val left = if (rtl) maxOf(a.right, b.right) - size else minOf(a.left, b.left)
            box to Rect(left, mid - size / 2f, left + size, mid + size / 2f)
        }
    }
    return this
        .semantics {
            customActions = boxes.take(MAX_ACTIONS).map { box ->
                CustomAccessibilityAction(actionLabel(box)) { onToggle(box.start); true }
            }
        }
        .pointerInput(boxes, textLength) {
            awaitEachGesture {
                val down = awaitFirstDown(requireUnconsumed = false, pass = PointerEventPass.Initial)
                val result = layout() ?: return@awaitEachGesture
                val reach = 48.dp.toPx()
                val hit = rects(result, this).firstOrNull { (_, r) ->
                    val dx = maxOf(0f, (reach - r.width) / 2f)
                    val dy = maxOf(0f, (reach - r.height) / 2f)
                    Rect(r.left - dx, r.top - dy, r.right + dx, r.bottom + dy).contains(down.position)
                }?.first ?: return@awaitEachGesture
                // The box is a control, not a place for the caret: the field never sees this tap.
                down.consume()
                var up = false
                while (true) {
                    val event = awaitPointerEvent(PointerEventPass.Initial)
                    event.changes.forEach { it.consume() }
                    val change = event.changes.firstOrNull { it.id == down.id } ?: break
                    if (!change.pressed) {
                        up = true
                        break
                    }
                }
                if (up) onToggle(hit.start)
            }
        }
        .drawWithContent {
            drawContent()
            val result = layout() ?: return@drawWithContent
            val stroke = 1.8.dp.toPx()
            rects(result, this).forEach { (box, r) ->
                val radius = CornerRadius(r.width * 8f / 24f)
                if (box.done) {
                    drawRoundRect(colors.fill, r.topLeft, r.size, radius)
                    val s = r.width
                    val check = Path().apply {
                        moveTo(r.left + s * .27f, r.top + s * .52f)
                        lineTo(r.left + s * .43f, r.top + s * .68f)
                        lineTo(r.left + s * .74f, r.top + s * .35f)
                    }
                    drawPath(check, colors.check, style = Stroke(2.2.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
                } else {
                    val inset = stroke / 2f
                    drawRoundRect(
                        colors.ring, Offset(r.left + inset, r.top + inset), Size(r.width - stroke, r.height - stroke),
                        CornerRadius(radius.x - inset), style = Stroke(stroke),
                    )
                }
            }
        }
}

private const val MAX_ACTIONS = 40
