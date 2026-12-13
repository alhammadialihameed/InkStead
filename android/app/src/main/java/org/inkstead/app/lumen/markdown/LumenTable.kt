// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.markdown

import androidx.compose.foundation.ScrollState
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.waitForUpOrCancellation
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.isShiftPressed
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CollectionInfo
import androidx.compose.ui.semantics.CollectionItemInfo
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.collectionInfo
import androidx.compose.ui.semantics.collectionItemInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.knowledge.MdAlignment
import org.inkstead.app.knowledge.MdRange
import org.inkstead.app.knowledge.MdTable
import org.inkstead.app.library.MarkdownEditing
import org.inkstead.app.library.MdSpanKind
import org.inkstead.app.lumen.reader.needsEdge
import org.inkstead.app.markdown.LiveLine
import org.inkstead.app.markdown.MarkdownColors
import org.inkstead.app.markdown.styleMarkdown
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.LumenTones

/** The note's styled lines with the place each starts, so a row finds its own. */
internal class LiveLines(val lines: List<LiveLine>) {
    private val starts = IntArray(lines.size).also { out ->
        var at = 0
        lines.forEachIndexed { i, line -> out[i] = at; at += line.source.length }
    }

    /** The line that holds [offset], and where it starts. */
    fun at(offset: Int): Pair<LiveLine, Int>? {
        val i = starts.binarySearch(offset).let { if (it >= 0) it else -it - 2 }
        return lines.getOrNull(i)?.let { it to starts[i] }
    }
}

/** What the live view needs to draw and edit the note's tables. */
internal class LiveTables(
    val tables: List<MdTable>,
    val lines: LiveLines,
    val colors: MarkdownColors,
    val editing: LiveTableEditing,
)

/**
 * A table of the live view (board `md-tbl`): a rounded card with a quiet head row. A tap on a cell edits that cell where
 * it stands, with the caret where the tap was. Enter goes down a row, Tab to the next cell. The whole table reads in the
 * direction of its first words, and each cell in that of its own, so Arabic and Latin keep their order side by side.
 */
@Composable
internal fun LumenTable(table: MdTable, text: String, live: LiveTables, style: TextStyle, onSource: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val focus = LocalFocusManager.current
    val editing = live.editing
    val shape = RoundedCornerShape(14.dp)
    val columns = table.rows.maxOf { it.cells.size }
    val source = text.substring(table.start, table.rows.first().end.coerceAtLeast(table.start))
    val direction = when (remember(source) { LumenMarkdownText.firstStrongIsRtl(source) }) {
        true -> LayoutDirection.Rtl
        false -> LayoutDirection.Ltr
        null -> LocalLayoutDirection.current
    }
    val asText = stringResource(R.string.lumen_md_table_as_text)
    fun open(range: MdRange, at: Int = range.end - range.start) {
        // What the patch cannot write back exactly (an escape, TeX) is edited as the text it is.
        if (!editing.open(range, at, base = text)) onSource()
    }
    fun go(row: Int, column: Int) {
        val next = table.rows.getOrNull(row)?.cells?.getOrNull(column)
        if (next != null) open(next) else {
            editing.leave()
            focus.clearFocus()
        }
    }
    val scroll = rememberScrollState()
    Column(modifier.fillMaxWidth()) {
        CompositionLocalProvider(LocalLayoutDirection provides direction) {
            BoxWithConstraints(
                Modifier.fillMaxWidth().clip(shape).border(1.dp, if (needsEdge()) ink.onSurface else ink.outline, shape)
                    .semantics { collectionInfo = CollectionInfo(table.rows.size, columns) }.testTag("liveTable"),
            ) {
                TableGrid(columns, constraints.maxWidth, scroll) {
                    table.rows.forEachIndexed { r, row ->
                        val found = live.lines.at(row.start)
                        val lineStart = found?.second ?: row.start
                        val cells = row.cells.map { MdRange(it.start - lineStart, it.end - lineStart) }
                        // A row restyles only when its own line changed, however much is typed around the table.
                        val shown = remember(found?.first, cells, live.colors) { cells.map { display(found?.first, it, live.colors) } }
                        for (c in 0 until columns) {
                            key(r, c) {
                                val range = row.cells.getOrNull(c)
                                val align = table.alignments.getOrElse(c) { MdAlignment.Unspecified }
                                Cell(
                                    range = range, display = shown.getOrNull(c), text = text, editing = editing, direction = direction, align = align,
                                    style = cellStyle(style, row.header, first = c == 0), header = row.header, row = r, column = c,
                                    asText = asText, onSource = onSource,
                                    onOpen = { at -> range?.let { open(it, at) } },
                                    onNext = { go(r + (c + 1) / columns, (c + 1) % columns) },
                                    onPrevious = { if (r > 0 || c > 0) go(if (c > 0) r else r - 1, if (c > 0) c - 1 else columns - 1) },
                                    onDown = { go(r + 1, c) },
                                )
                            }
                        }
                    }
                }
            }
        }
        // A new row or column is a change of the table itself: that is done in its text.
        val editingHere = table.rows.any { row -> row.cells.any { editing.isActive(it, text) != null } }
        if (editingHere) InkButton(asText, onSource, Modifier.align(Alignment.End).testTag("tableAsText"), InkButtonStyle.Quiet)
    }
}

@Composable
private fun cellStyle(base: TextStyle, header: Boolean, first: Boolean): TextStyle {
    val ink = LocalInkColors.current
    return base.copy(
        color = if (first && !header) ink.onSurface else ink.onSurfaceMuted,
        fontSize = if (header) 13.sp else 15.sp, lineHeight = if (header) 18.sp else 22.sp,
        fontWeight = if (header) FontWeight.SemiBold else FontWeight.Medium, fontFeatureSettings = "tnum",
    )
}

/** The words of one cell: the line's own styles, without the marks and without the table's code face. */
private fun display(line: LiveLine?, cell: MdRange, colors: MarkdownColors): CellDisplay {
    if (line == null || cell.start !in 0..cell.end || cell.end > line.source.length) return CellDisplay.of(AnnotatedString(""), emptyList())
    val source = line.source.substring(cell.start, cell.end)
    val spans = line.spans.mapNotNull { s ->
        val start = maxOf(s.start, cell.start) - cell.start
        val end = minOf(s.end, cell.end) - cell.start
        if (end > start && s.kind != MdSpanKind.Table) s.copy(start = start, end = end) else null
    }
    return CellDisplay.of(styleMarkdown(source, spans, colors, live = true, selection = 0..0, lumen = true, revealLine = true), spans)
}

@Composable
private fun Cell(
    range: MdRange?, display: CellDisplay?, text: String, editing: LiveTableEditing, direction: LayoutDirection, align: MdAlignment,
    style: TextStyle, header: Boolean, row: Int, column: Int, asText: String, onSource: () -> Unit,
    onOpen: (Int) -> Unit, onNext: () -> Unit, onPrevious: () -> Unit, onDown: () -> Unit,
) {
    val ink = LocalInkColors.current
    val line = ink.outline
    val edge = needsEdge()
    val active = range?.let { editing.isActive(it, text) }
    val waiting = range?.let { editing.waiting(it, text) }
    val words = waiting?.let(::AnnotatedString) ?: display?.text ?: AnnotatedString("")
    val rtl = LumenMarkdownText.firstStrongIsRtl(active?.field?.text ?: words) == true
    val textStyle = style.copy(
        fontFamily = if (rtl) ReadingFont else style.fontFamily,
        lineHeight = if (rtl) 26.sp else style.lineHeight,
        textDirection = LumenMarkdownText.direction,
        // The column stays straight: without an alignment its words start where the table's columns start.
        textAlign = when (align) {
            MdAlignment.Left -> TextAlign.Left
            MdAlignment.Right -> TextAlign.Right
            MdAlignment.Center -> TextAlign.Center
            MdAlignment.Unspecified -> if (direction == LayoutDirection.Rtl) TextAlign.Right else TextAlign.Left
        },
    )
    val box = Modifier
        .background(
            when {
                active != null -> ink.accentContainer
                header -> LumenTones.searchSurface(ink)
                else -> ink.surface
            },
        )
        .drawBehind { if (row > 0) drawLine(line, Offset.Zero, Offset(size.width, 0f), 1.dp.toPx()) }
        .then(if (active != null && edge) Modifier.border(2.dp, ink.accent) else Modifier)
        .testTag("cell-$row-$column")
    if (active != null) {
        val emptyLabel = stringResource(R.string.lumen_md_cell_empty)
        val requester = remember(active) { FocusRequester() }
        var had by remember(active) { mutableStateOf(false) }
        LaunchedEffect(active) { runCatching { requester.requestFocus() } }
        Box(box.padding(horizontal = 14.dp, vertical = 10.dp), contentAlignment = Alignment.CenterStart) {
            BasicTextField(
                value = active.field,
                onValueChange = { next ->
                    val change = MarkdownEditing.diff(active.field.text, next.text)
                    if (change != null && change.len == 0 && change.inserted == "\n") onDown() else active.field = next
                },
                textStyle = textStyle.copy(color = ink.onSurface),
                cursorBrush = SolidColor(ink.accent),
                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Next),
                keyboardActions = KeyboardActions(onNext = { onNext() }),
                modifier = Modifier.fillMaxWidth().focusRequester(requester)
                    .onFocusChanged { if (it.isFocused) had = true else if (had) editing.close(active) }
                    .onPreviewKeyEvent { e ->
                        if (e.type != KeyEventType.KeyDown) return@onPreviewKeyEvent false
                        when (e.key) {
                            Key.Tab -> { if (e.isShiftPressed) onPrevious() else onNext(); true }
                            Key.Enter, Key.NumPadEnter -> if (e.isShiftPressed) false else { onDown(); true }
                            Key.Escape -> { editing.cancel(); true }
                            else -> false
                        }
                    }
                    .semantics {
                        collectionItemInfo = CollectionItemInfo(row, 1, column, 1)
                        if (header) heading()
                        if (active.field.text.isEmpty()) contentDescription = emptyLabel
                    }
                    .testTag("cellField"),
            )
        }
        return
    }
    val edit = stringResource(R.string.lumen_md_cell_edit)
    val empty = stringResource(R.string.lumen_md_cell_empty)
    var layout by remember { mutableStateOf<TextLayoutResult?>(null) }
    var tapped by remember { mutableIntStateOf(-1) }
    val pad = 14.dp
    Box(
        box
            .then(
                if (range == null) Modifier else Modifier
                    // Only looks where the finger came down; the click itself stays one for touch, keys and TalkBack.
                    .pointerInput(display, waiting) {
                        awaitEachGesture {
                            val down = awaitFirstDown(requireUnconsumed = false)
                            val at = layout
                            tapped = if (at == null || display == null || waiting != null) -1 else {
                                val top = (size.height - at.size.height) / 2f
                                display.sourceAt(at.getOffsetForPosition(Offset(down.position.x - pad.toPx(), down.position.y - top)))
                            }
                            waitForUpOrCancellation()
                        }
                    }
                    .clickable(onClickLabel = edit, role = Role.Button) {
                        onOpen(if (tapped < 0) range.end - range.start else tapped)
                        tapped = -1
                    }
                    .semantics(mergeDescendants = true) {
                        collectionItemInfo = CollectionItemInfo(row, 1, column, 1)
                        if (header) heading()
                        if (words.isEmpty()) contentDescription = empty
                        customActions = listOf(CustomAccessibilityAction(asText) { onSource(); true })
                    },
            )
            .padding(horizontal = pad, vertical = 10.dp),
        contentAlignment = Alignment.CenterStart,
    ) {
        Text(words, Modifier.fillMaxWidth(), style = textStyle, onTextLayout = { layout = it })
    }
}

/**
 * Lays the cells out row by row. Columns share the width by what is in them, as a web table does; when even narrow
 * columns do not fit, the table scrolls sideways under the same card.
 */
@Composable
private fun TableGrid(columns: Int, available: Int, scroll: ScrollState, content: @Composable () -> Unit) {
    Box(Modifier.horizontalScroll(scroll)) {
        Layout(content) { measurables, _ ->
            val widest = 320.dp.roundToPx()
            val narrow = 96.dp.roundToPx()
            val wanted = IntArray(columns) { c ->
                var w = 48.dp.roundToPx()
                for (i in c until measurables.size step columns) w = maxOf(w, measurables[i].maxIntrinsicWidth(Constraints.Infinity))
                w.coerceAtMost(widest)
            }
            val widths = columnWidths(wanted, narrow, available)
            val least = 48.dp.roundToPx()
            val heights = IntArray(measurables.size / columns)
            val placed = measurables.chunked(columns).mapIndexed { r, row ->
                heights[r] = row.withIndex().maxOf { (c, m) -> m.maxIntrinsicHeight(widths[c]) }.coerceAtLeast(least)
                row.mapIndexed { c, m -> m.measure(Constraints.fixed(widths[c], heights[r])) }
            }
            layout(widths.sum(), heights.sum()) {
                var y = 0
                placed.forEachIndexed { r, row ->
                    var x = 0
                    row.forEachIndexed { c, p ->
                        p.placeRelative(x, y)
                        x += widths[c]
                    }
                    y += heights[r]
                }
            }
        }
    }
}

/** Fills [available] with the columns in proportion to what they want, and never makes one narrower than [narrow] needs. */
internal fun columnWidths(wanted: IntArray, narrow: Int, available: Int): IntArray {
    val total = wanted.sum()
    if (total == 0) return wanted
    if (total <= available) {
        val out = IntArray(wanted.size) { (wanted[it].toLong() * available / total).toInt() }
        out[out.lastIndex] += available - out.sum()
        return out
    }
    val least = IntArray(wanted.size) { minOf(wanted[it], narrow) }
    val room = available - least.sum()
    if (room <= 0) return least
    val give = total - least.sum()
    val out = IntArray(wanted.size) { least[it] + ((wanted[it] - least[it]).toLong() * room / give).toInt() }
    out[out.lastIndex] += available - out.sum()
    return out
}
