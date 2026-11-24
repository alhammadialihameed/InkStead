// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.design.InkTokens

/**
 * The group 5 things the canvas draws on the page (Lasso selection, Ruler, Guide line, Laser pointer, Finger chip,
 * Text box, Table, Link chip, Whiteboard minimap, Connector, Tape strip, Presence cursor, Sticky note, Video on the
 * page, Live math answer, Formula and graph): drawing helpers the canvas renderer calls in its DrawScope, every color
 * from the element's tokens in the current theme ([ink]). Positions are in px of the canvas; sizes are dp. Marks on the
 * page get a halo under them so they read on a tinted page. The screen reader reaches them through
 * [InkCanvasReaderLayer]. The same names and scope as HarmonyOS's InkCanvasHelpers.
 */
object InkCanvasDraw {
    // Shared pieces.

    /** A line through [points] with its halo under it, 2 dp wider each side; [dash] in dp, empty for solid. */
    fun DrawScope.haloLine(points: List<Offset>, color: Color, halo: Color, width: Dp, dash: List<Dp> = emptyList()) {
        if (points.size < 2) return
        val path = Path().apply {
            moveTo(points[0].x, points[0].y)
            for (p in points.drop(1)) lineTo(p.x, p.y)
        }
        drawPath(path, halo, style = Stroke((width + 4.dp).toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round))
        val effect = if (dash.isEmpty()) null else PathEffect.dashPathEffect(dash.map { it.toPx() }.toFloatArray())
        drawPath(path, color, style = Stroke(width.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = effect))
    }

    /** A dashed frame with its halo (Lasso selection, a placed sticker, the zoom box). */
    fun DrawScope.dashedFrame(r: Rect, color: Color, halo: Color) =
        haloLine(listOf(r.topLeft, r.topRight, r.bottomRight, r.bottomLeft, r.topLeft), color, halo, 1.5.dp, listOf(5.dp, 4.dp))

    /** A round handle: its fill and 1.5 dp edge. */
    fun DrawScope.handle(at: Offset, fill: Color, edge: Color) {
        drawCircle(fill, 6.dp.toPx(), at)
        drawCircle(edge, 6.dp.toPx(), at, style = Stroke(1.5.dp.toPx()))
    }

    /** The four corner handles of a frame. */
    fun DrawScope.corners(r: Rect, fill: Color, edge: Color) {
        for (p in listOf(r.topLeft, r.topRight, r.bottomLeft, r.bottomRight)) handle(p, fill, edge)
    }

    /** A pill with words, centred on [at]: the measure chips, a link chip, the answer chip. Returns where it is. */
    fun DrawScope.chip(text: TextMeasurer, words: String, at: Offset, fill: Color, label: Color): Rect {
        val layout = text.measure(words, TextStyle(fontSize = 12.sp, color = label))
        val w = layout.size.width + 16.dp.toPx()
        val h = 22.dp.toPx()
        val r = Rect(Offset(at.x - w / 2, at.y - h / 2), Size(w, h))
        drawRoundRect(fill, r.topLeft, r.size, CornerRadius(h / 2))
        drawText(layout, topLeft = Offset(at.x - layout.size.width / 2f, at.y - layout.size.height / 2f))
        return r
    }

    // The elements.

    /** Lasso selection: the dashed frame, its handles, and the chip with what is chosen ("3 strokes"). */
    fun DrawScope.lasso(ink: InkTokens.Colors, text: TextMeasurer, r: Rect, words: String, active: Boolean) {
        dashedFrame(r, LassoSelectionTokens.line(ink), LassoSelectionTokens.halo(ink))
        corners(r, if (active) LassoSelectionTokens.handleActive(ink) else LassoSelectionTokens.handle(ink), LassoSelectionTokens.handleEdge(ink))
        if (words.isNotEmpty()) chip(text, words, Offset(r.center.x, r.top - 18.dp.toPx()), LassoSelectionTokens.chip(ink), LassoSelectionTokens.chipLabel(ink))
    }

    /** Ruler: its body along the angle from [at], a mark every 5 mm ([mm] px between marks), and the angle chip. */
    fun DrawScope.ruler(ink: InkTokens.Colors, text: TextMeasurer, at: Offset, length: Float, degrees: Float, mm: Float, words: String) {
        translate(at.x, at.y) {
            rotate(degrees, pivot = Offset.Zero) {
                drawRoundRect(RulerTokens.body(ink), Offset.Zero, Size(length, 56.dp.toPx()), CornerRadius(8.dp.toPx()))
                var i = 0
                while (i * mm <= length) {
                    val tall = (if (i % 2 == 0) 14.dp else 8.dp).toPx()
                    drawLine(RulerTokens.mark(ink), Offset(i * mm, 0f), Offset(i * mm, tall), 1.dp.toPx())
                    i++
                }
            }
        }
        if (words.isNotEmpty()) chip(text, words, Offset(at.x, at.y - 20.dp.toPx()), RulerTokens.chip(ink), RulerTokens.chipLabel(ink))
    }

    /** Guide line: across the page with its halo, a handle at each end and its chip ("Horizontal"). */
    fun DrawScope.guideLine(ink: InkTokens.Colors, text: TextMeasurer, from: Offset, to: Offset, words: String) {
        haloLine(listOf(from, to), GuideLineTokens.line(ink), GuideLineTokens.halo(ink), 1.dp, listOf(6.dp, 4.dp))
        handle(from, GuideLineTokens.handle(ink), GuideLineTokens.handleIcon(ink))
        handle(to, GuideLineTokens.handle(ink), GuideLineTokens.handleIcon(ink))
        if (words.isNotEmpty()) chip(text, words, Offset((from.x + to.x) / 2, (from.y + to.y) / 2 - 16.dp.toPx()), GuideLineTokens.chip(ink), GuideLineTokens.chipLabel(ink))
    }

    /** Laser pointer: the trail in the pen's [color] on its halo. */
    fun DrawScope.laser(ink: InkTokens.Colors, color: Color, points: List<Offset>) =
        haloLine(points, color, LaserPointerTokens.halo(ink), 4.dp)

    /** Finger chip: the pill near the finger that says what a finger does now ("Finger draws"). */
    fun DrawScope.fingerChip(ink: InkTokens.Colors, text: TextMeasurer, words: String, at: Offset) {
        val layout = text.measure(words, TextStyle(fontSize = 13.sp, color = FingerChipTokens.label(ink)))
        val w = layout.size.width + 24.dp.toPx()
        val h = 32.dp.toPx()
        val tl = Offset(at.x - w / 2, at.y - h / 2)
        drawRoundRect(FingerChipTokens.halo(ink), tl, Size(w, h), CornerRadius(h / 2), style = Stroke(4.dp.toPx()))
        drawRoundRect(FingerChipTokens.pill(ink), tl, Size(w, h), CornerRadius(h / 2))
        drawRoundRect(FingerChipTokens.ring(ink), tl, Size(w, h), CornerRadius(h / 2), style = Stroke(1.dp.toPx()))
        drawText(layout, topLeft = Offset(at.x - layout.size.width / 2f, at.y - layout.size.height / 2f))
    }

    /** Text box: its frame (dashed until it is edited), its handle, and the cursor while editing. */
    fun DrawScope.textBox(ink: InkTokens.Colors, r: Rect, editing: Boolean, cursor: Rect?) {
        val dash = if (editing) null else PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))
        drawRect(TextBoxTokens.frame(ink), r.topLeft, r.size, style = Stroke(1.dp.toPx(), pathEffect = dash))
        if (editing) {
            handle(Offset(r.right, r.center.y), TextBoxTokens.handle(ink), TextBoxTokens.frame(ink))
            if (cursor != null) drawRect(TextBoxTokens.cursor(ink), cursor.topLeft, cursor.size)
        }
    }

    /** Table: the chosen cells' frame and the + to add a row or a column at their ends. */
    fun DrawScope.table(ink: InkTokens.Colors, chosen: Rect, addRowAt: Offset? = null, addColumnAt: Offset? = null) {
        drawRect(TableTokens.selected(ink), chosen.topLeft, chosen.size, style = Stroke(2.dp.toPx()))
        for (at in listOfNotNull(addRowAt, addColumnAt)) {
            drawCircle(TableTokens.add(ink), 10.dp.toPx(), at)
            val s = 5.dp.toPx()
            drawLine(TableTokens.addIcon(ink), Offset(at.x - s, at.y), Offset(at.x + s, at.y), 1.5.dp.toPx())
            drawLine(TableTokens.addIcon(ink), Offset(at.x, at.y - s), Offset(at.x, at.y + s), 1.5.dp.toPx())
        }
    }

    /** Link chip: the page link as a chip with its edge; [pressed] while the finger is on it. */
    fun DrawScope.linkChip(ink: InkTokens.Colors, text: TextMeasurer, words: String, at: Offset, pressed: Boolean): Rect {
        val r = chip(text, words, at, if (pressed) LinkChipTokens.pressedFill(ink) else LinkChipTokens.fill(ink), if (pressed) LinkChipTokens.pressedText(ink) else LinkChipTokens.text(ink))
        drawRoundRect(LinkChipTokens.edge(ink), r.topLeft, r.size, CornerRadius(r.height / 2), style = Stroke(1.dp.toPx()))
        return r
    }

    /** Whiteboard minimap: its card, the board's content as dots, and the visible frame. */
    fun DrawScope.minimap(ink: InkTokens.Colors, card: Rect, content: List<Offset>, view: Rect) {
        drawRoundRect(WhiteboardMinimapTokens.fill(ink), card.topLeft, card.size, CornerRadius(8.dp.toPx()))
        drawRoundRect(WhiteboardMinimapTokens.edge(ink), card.topLeft, card.size, CornerRadius(8.dp.toPx()), style = Stroke(1.dp.toPx()))
        val d = 2.dp.toPx()
        for (p in content) drawRect(WhiteboardMinimapTokens.content(ink), p, Size(d, d))
        drawRect(WhiteboardMinimapTokens.frame(ink), view.topLeft, view.size, style = Stroke(1.5.dp.toPx()))
    }

    /** Connector: its points (the [active] one filled) and its label plate. */
    fun DrawScope.connector(ink: InkTokens.Colors, text: TextMeasurer, points: List<Offset>, active: Int, words: String, labelAt: Offset) {
        points.forEachIndexed { i, p -> handle(p, if (i == active) ConnectorTokens.pointActive(ink) else ConnectorTokens.pointFill(ink), ConnectorTokens.point(ink)) }
        if (words.isNotEmpty()) chip(text, words, labelAt, ConnectorTokens.labelPlate(ink), ConnectorTokens.label(ink))
    }

    /** Tape strip: the cover over what it hides and its number on a plate; [peeled] shows the edge only. */
    fun DrawScope.tape(ink: InkTokens.Colors, text: TextMeasurer, r: Rect, number: String, peeled: Boolean, cover: Color? = null) {
        if (peeled) {
            drawRect(TapeStripTokens.peeledEdge(ink), r.topLeft, r.size, style = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))))
        } else {
            drawRect(cover ?: TapeStripTokens.cover(ink), r.topLeft, r.size)
            if (number.isNotEmpty()) chip(text, number, Offset(r.left + 14.dp.toPx(), r.center.y), TapeStripTokens.numberPlate(ink), TapeStripTokens.number(ink))
        }
    }

    /** Presence cursor: someone's pointer in their [color] with its edge, and the tag with their [name]. */
    fun DrawScope.presenceCursor(ink: InkTokens.Colors, text: TextMeasurer, color: Color, name: String, at: Offset) {
        val path = Path().apply {
            moveTo(at.x, at.y)
            lineTo(at.x, at.y + 18.dp.toPx())
            lineTo(at.x + 5.dp.toPx(), at.y + 13.dp.toPx())
            lineTo(at.x + 12.dp.toPx(), at.y + 13.dp.toPx())
            close()
        }
        drawPath(path, color)
        drawPath(path, PresenceCursorTokens.pointerEdge(ink), style = Stroke(1.5.dp.toPx()))
        if (name.isNotEmpty()) {
            val layout = text.measure(name, TextStyle(fontSize = 12.sp, color = PresenceCursorTokens.tag(ink)))
            val tag = Rect(Offset(at.x + 10.dp.toPx(), at.y + 16.dp.toPx()), Size(layout.size.width + 12.dp.toPx(), 20.dp.toPx()))
            drawRoundRect(color, tag.topLeft, tag.size, CornerRadius(6.dp.toPx()))
            drawText(layout, topLeft = Offset(tag.left + 6.dp.toPx(), tag.center.y - layout.size.height / 2f))
        }
    }

    /** Sticky note: its move handle, with the ring while it is chosen. */
    fun DrawScope.stickyHandle(ink: InkTokens.Colors, at: Offset, chosen: Boolean) =
        handle(at, StickyNoteTokens.handle(ink), if (chosen) StickyNoteTokens.handleRing(ink) else StickyNoteTokens.handle(ink))

    /** Video on the page: the progress (played up to [share], 0 to 1) and the time plate. */
    fun DrawScope.videoBar(ink: InkTokens.Colors, text: TextMeasurer, r: Rect, time: String, share: Float) {
        val h = 4.dp.toPx()
        drawRect(VideoOnPageTokens.track(ink), Offset(r.left, r.bottom - h), Size(r.width, h))
        drawRect(VideoOnPageTokens.played(ink), Offset(r.left, r.bottom - h), Size(r.width * share.coerceIn(0f, 1f), h))
        if (time.isNotEmpty()) chip(text, time, Offset(r.right - 30.dp.toPx(), r.bottom - 18.dp.toPx()), VideoOnPageTokens.plate(ink), VideoOnPageTokens.time(ink))
    }

    /** Live math answer: the answer after "=" in its color, with the ring while it is focused. */
    fun DrawScope.mathAnswer(ink: InkTokens.Colors, text: TextMeasurer, answer: String, at: Offset, size: Float, focused: Boolean) {
        val layout = text.measure(answer, TextStyle(fontSize = (size / density / fontScale).sp, color = LiveMathAnswerTokens.answer(ink)))
        drawText(layout, topLeft = at)
        if (focused) {
            val pad = 4.dp.toPx()
            drawRect(LiveMathAnswerTokens.ring(ink), Offset(at.x - pad, at.y - pad), Size(layout.size.width + 2 * pad, layout.size.height + 2 * pad), style = Stroke(2.dp.toPx()))
        }
    }

    /** Formula and graph: the grid every [step] px inside the plot and the handle at [handleAt]. */
    fun DrawScope.graphGrid(ink: InkTokens.Colors, plot: Rect, step: Float, handleAt: Offset) {
        var x = plot.left
        while (x <= plot.right) { drawLine(FormulaGraphTokens.grid(ink), Offset(x, plot.top), Offset(x, plot.bottom), 1.dp.toPx()); x += step }
        var y = plot.top
        while (y <= plot.bottom) { drawLine(FormulaGraphTokens.grid(ink), Offset(plot.left, y), Offset(plot.right, y), 1.dp.toPx()); y += step }
        handle(handleAt, FormulaGraphTokens.handle(ink), FormulaGraphTokens.handleRing(ink))
    }
}

/**
 * One thing on the canvas for the screen reader: where it is ([bounds], dp, relative to the canvas), what it says
 * ("Lasso selection, 3 strokes"), whether it is [selected] (null: not selectable) and what a double tap does
 * ([onActivate], null: nothing).
 */
class InkCanvasNode(val bounds: androidx.compose.ui.unit.DpRect, val says: String, val selected: Boolean? = null, val onActivate: (() -> Unit)? = null)

/**
 * The canvas's things for the screen reader: the canvas draws them, so this lays an invisible, focusable box over each
 * one in reading order, which TalkBack and the keyboard reach. It draws nothing; touches go through to the canvas
 * except on a box with [InkCanvasNode.onActivate]. Put it in a Box over the canvas, the same size.
 */
@Composable
fun InkCanvasReaderLayer(nodes: List<InkCanvasNode>, modifier: Modifier = Modifier) {
    Box(modifier) {
        for (node in nodes) {
            Box(
                Modifier
                    .offset(node.bounds.left, node.bounds.top)
                    .size(node.bounds.right - node.bounds.left, node.bounds.bottom - node.bounds.top)
                    .let { m -> node.onActivate?.let { act -> m.clickable(interactionSource = null, indication = null, role = Role.Button, onClick = act) } ?: m }
                    .semantics {
                        contentDescription = node.says
                        node.selected?.let { selected = it }
                    },
            )
        }
    }
}
