// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.isSpecified
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.FieldKind
import org.inkstead.app.document.FormField
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.HighlightColor
import org.inkstead.app.document.hitTest
import org.inkstead.app.document.hitTestTap
import org.inkstead.app.ink.ViewTransform
import kotlin.math.roundToInt

/** Page rectangle to view pixels. */
private fun ViewTransform.toView(r: DocRect): Pair<Offset, Size> =
    Offset(toScreenX(r.x), toScreenY(r.y)) to Size(r.width * scale, r.height * scale)

/**
 * Reports where each touch goes down. A drag gesture starts only after the touch slop, at the
 * point where the slop was crossed, so a selection or excerpt would start a few points late.
 */
private fun Modifier.onTouchDown(onDown: (Offset) -> Unit): Modifier = pointerInput(Unit) {
    awaitEachGesture { onDown(awaitFirstDown(requireUnconsumed = false).position) }
}

/** Copies plain text to the clipboard. */
internal fun copyText(context: Context, text: String) {
    val cm = context.getSystemService(ClipboardManager::class.java) ?: return
    cm.setPrimaryClip(ClipData.newPlainText("Inkstead", text))
}

/**
 * Select mode (DOC-03): drag over text to select it, long press for a word, tap a highlight to
 * edit it. The menu offers the five colors, a note, copy and clip to note.
 */
@Composable
internal fun SelectionOverlay(
    session: PdfSession,
    transform: ViewTransform,
    onMessage: (String) -> Unit,
    onEditHighlight: (Highlight) -> Unit,
    onClip: (DocRect) -> Unit,
) {
    val context = LocalContext.current
    val ink = LocalInkColors.current
    val text = session.pageText
    val page = session.currentPage
    var anchor by remember(page) { mutableStateOf<Int?>(null) }
    var focus by remember(page) { mutableStateOf<Int?>(null) }
    var dragging by remember { mutableStateOf(false) }
    var downAt by remember { mutableStateOf(Offset.Unspecified) }
    val range = if (text != null && anchor != null && focus != null) text.range(anchor!!, focus!!) else IntRange.EMPTY
    val rects = text?.rectsOf(range).orEmpty()
    val noText = stringResource(R.string.doc_no_text)
    val menuLift = with(LocalDensity.current) { 64.dp.toPx() }

    fun clear() {
        anchor = null
        focus = null
    }

    // Page positions are in view pixels, which RTL does not mirror.
    Box(
        contentAlignment = AbsoluteAlignment.TopLeft,
        modifier = Modifier
            .fillMaxSize()
            .testTag("selectionOverlay")
            .onTouchDown { downAt = it }
            .pointerInput(page, text, transform) {
                detectTapGestures(
                    onTap = { o ->
                        val x = transform.toPageX(o.x)
                        val y = transform.toPageY(o.y)
                        val h = session.highlights.hitTest(page, x, y)
                        clear()
                        if (h != null) onEditHighlight(h)
                    },
                    onLongPress = { o ->
                        if (text == null || text.isEmpty) {
                            onMessage(noText)
                            return@detectTapGestures
                        }
                        val g = text.glyphAt(transform.toPageX(o.x), transform.toPageY(o.y)) ?: return@detectTapGestures
                        val w = text.wordAt(g)
                        anchor = w.first
                        focus = w.last
                    },
                )
            }
            .pointerInput(page, text, transform) {
                detectDragGestures(
                    onDragStart = { slop ->
                        if (text == null || text.isEmpty) {
                            onMessage(noText)
                            return@detectDragGestures
                        }
                        val o = if (downAt.isSpecified) downAt else slop
                        val g = text.glyphAt(transform.toPageX(o.x), transform.toPageY(o.y))
                        anchor = g
                        focus = g
                        dragging = g != null
                    },
                    onDrag = { change, _ ->
                        if (!dragging || text == null) return@detectDragGestures
                        change.consume()
                        text.glyphAt(transform.toPageX(change.position.x), transform.toPageY(change.position.y), maxDistance = 200f)
                            ?.let { focus = it }
                    },
                    onDragEnd = { dragging = false },
                    onDragCancel = { dragging = false },
                )
            },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            for (r in rects) {
                val (o, s) = transform.toView(r)
                drawRect(ink.accent.copy(alpha = 0.28f), o, s)
            }
        }
        if (rects.isNotEmpty() && !dragging && text != null) {
            val top = rects.minOf { it.y }
            val left = rects.minOf { it.x }
            val quote = text.textOf(range)
            SelectionMenu(
                at = IntOffset(transform.toScreenX(left).roundToInt(), (transform.toScreenY(top) - menuLift).roundToInt().coerceAtLeast(0)),
                onColor = { c ->
                    session.addHighlight(page, rects, quote, c.hex)
                    clear()
                },
                onNote = {
                    session.addHighlight(page, rects, quote, HighlightColor.Default.hex) { onEditHighlight(it) }
                    clear()
                },
                onCopy = {
                    copyText(context, quote)
                    onMessage(context.getString(R.string.doc_copied))
                    clear()
                },
                onClip = {
                    DocRect.unionOf(rects)?.let(onClip)
                    clear()
                },
            )
        }
    }
}

@Composable
private fun SelectionMenu(at: IntOffset, onColor: (HighlightColor) -> Unit, onNote: () -> Unit, onCopy: () -> Unit, onClip: () -> Unit) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(16.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 6.dp,
        modifier = Modifier.absoluteOffset { at }.testTag("selectionMenu"),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier.padding(horizontal = Spacing.s3, vertical = 6.dp),
        ) {
            HighlightSwatches(selected = null, onPick = onColor)
            TextButton(onClick = onNote) { Text(stringResource(R.string.doc_add_note), color = ink.onSurface) }
            TextButton(onClick = onCopy) { Text(stringResource(R.string.doc_copy), color = ink.onSurface) }
            TextButton(onClick = onClip, modifier = Modifier.testTag("clipToNote")) { Text(stringResource(R.string.doc_clip_to_note), color = ink.onSurface) }
        }
    }
}

/**
 * The Excerpt Pen (DOC-10): drag a rectangle on the page; the dashed box stays until the menu
 * sends it somewhere or it is cancelled.
 */
@Composable
internal fun ExcerptOverlay(
    transform: ViewTransform,
    page: Int,
    onSendToNote: (DocRect) -> Unit,
    onCollection: (DocRect) -> Unit,
    onCopy: (DocRect) -> Unit,
) {
    val ink = LocalInkColors.current
    var start by remember(page) { mutableStateOf<Offset?>(null) }
    var end by remember(page) { mutableStateOf<Offset?>(null) }
    var dragging by remember { mutableStateOf(false) }
    var downAt by remember { mutableStateOf(Offset.Unspecified) }
    var boxSize by remember { mutableStateOf(IntOffset.Zero) }
    var menuSize by remember { mutableStateOf(IntOffset.Zero) }
    val area = if (start != null && end != null) {
        DocRect.spanning(transform.toPageX(start!!.x), transform.toPageY(start!!.y), transform.toPageX(end!!.x), transform.toPageY(end!!.y))
    } else {
        null
    }
    fun reset() {
        start = null
        end = null
    }
    Box(
        contentAlignment = AbsoluteAlignment.TopLeft,
        modifier = Modifier
            .fillMaxSize()
            .testTag("excerptOverlay")
            .onSizeChanged { boxSize = IntOffset(it.width, it.height) }
            .onTouchDown { downAt = it }
            .pointerInput(page, transform) {
                detectDragGestures(
                    onDragStart = { slop ->
                        start = if (downAt.isSpecified) downAt else slop
                        end = slop
                        dragging = true
                    },
                    onDrag = { change, _ ->
                        change.consume()
                        end = change.position
                    },
                    onDragEnd = { dragging = false },
                    onDragCancel = { dragging = false; reset() },
                )
            }
            .pointerInput(page) { detectTapGestures(onTap = { reset() }) },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val a = area ?: return@Canvas
            val (o, s) = transform.toView(a)
            drawRect(ink.accent.copy(alpha = 0.08f), o, s)
            drawRect(
                ink.accent,
                o,
                s,
                style = Stroke(width = 2.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(10.dp.toPx(), 6.dp.toPx()))),
            )
        }
        val a = area
        if (a != null && !dragging && a.width > MIN_EXCERPT && a.height > MIN_EXCERPT) {
            Surface(
                color = ink.surfaceRaised,
                shape = RoundedCornerShape(16.dp),
                border = BorderStroke(1.dp, ink.outline),
                shadowElevation = 6.dp,
                modifier = Modifier
                    .absoluteOffset {
                        // Below the area, kept inside the page view: above the area when there
                        // is no room below, and moved left near the right edge.
                        val below = transform.toScreenY(a.bottom).roundToInt() + 8
                        val y = if (below + menuSize.y > boxSize.y) transform.toScreenY(a.y).roundToInt() - 8 - menuSize.y else below
                        val x = transform.toScreenX(a.x).roundToInt().coerceAtMost(boxSize.x - menuSize.x)
                        IntOffset(x.coerceAtLeast(0), y.coerceAtLeast(0))
                    }
                    .onSizeChanged { menuSize = IntOffset(it.width, it.height) }
                    .testTag("excerptMenu"),
            ) {
                Row(Modifier.padding(horizontal = Spacing.s2, vertical = 4.dp)) {
                    TextButton(onClick = { onSendToNote(a); reset() }) { Text(stringResource(R.string.doc_send_to_note), color = ink.onSurface) }
                    TextButton(onClick = { onCollection(a); reset() }) { Text(stringResource(R.string.doc_add_to_collection), color = ink.onSurface) }
                    TextButton(onClick = { onCopy(a); reset() }) { Text(stringResource(R.string.doc_copy), color = ink.onSurface) }
                    TextButton(onClick = { reset() }) { Text(stringResource(R.string.cancel), color = ink.accent) }
                }
            }
        }
    }
}

private const val MIN_EXCERPT = 4f

/**
 * Fill in mode (DOC-15): text fields, checkboxes and radio buttons over the page. Values go to
 * the core as they change; the PDF itself is never written.
 */
@Composable
internal fun FormOverlay(session: PdfSession, transform: ViewTransform, focusIndex: Int) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    val fields = session.fields
    val order = remember(fields) { formOrder(fields) }
    val requesters = remember(fields) { fields.associate { it.id to FocusRequester() } }
    LaunchedEffect(focusIndex, order) {
        order.getOrNull(focusIndex)?.let { f -> if (f.kind == FieldKind.Text) runCatching { requesters[f.id]?.requestFocus() } }
    }
    BoxWithConstraints(Modifier.fillMaxSize().testTag("formOverlay"), contentAlignment = AbsoluteAlignment.TopLeft) {
        fields.forEach { f ->
            val (o, s) = transform.toView(f.rect)
            val w = with(density) { s.width.toDp() }
            val h = with(density) { s.height.toDp() }
            val focused = order.getOrNull(focusIndex)?.id == f.id
            val base = Modifier
                .absoluteOffset { IntOffset(o.x.roundToInt(), o.y.roundToInt()) }
                .size(w, h)
                .border(BorderStroke(if (focused) 2.dp else 1.dp, if (focused) ink.accent else ink.accent.copy(alpha = 0.6f)))
                .testTag("field-${f.name}")
            when (f.kind) {
                FieldKind.Text -> {
                    val fontPx = (s.height * 0.62f).coerceIn(8f, 64f * density.density)
                    BasicTextField(
                        value = f.value,
                        onValueChange = { if (!f.readOnly) session.setField(f, it) },
                        readOnly = f.readOnly,
                        singleLine = s.height < s.width / 3,
                        textStyle = TextStyle(color = Color.Black, fontSize = with(density) { fontPx.toSp() }),
                        cursorBrush = SolidColor(ink.accent),
                        modifier = base
                            .background(Color(0x1A3FA7E0))
                            .padding(horizontal = 2.dp)
                            .focusRequester(requesters.getValue(f.id)),
                    )
                }
                FieldKind.Checkbox, FieldKind.Radio -> {
                    val on = PdfSession.isOn(f)
                    val label = f.name
                    val state = stringResource(if (on) R.string.doc_field_on else R.string.doc_field_off)
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = base
                            .background(Color(0x1A3FA7E0), if (f.kind == FieldKind.Radio) CircleShape else RoundedCornerShape(2.dp))
                            .clickable(enabled = !f.readOnly) {
                                when (f.kind) {
                                    FieldKind.Checkbox -> session.setField(f, if (on) "false" else "true")
                                    else -> if (!on) session.setField(f, PdfSession.onValue(f))
                                }
                            }
                            .semantics {
                                contentDescription = label
                                stateDescription = state
                                role = if (f.kind == FieldKind.Radio) Role.RadioButton else Role.Checkbox
                            },
                    ) {
                        if (on) {
                            Canvas(Modifier.fillMaxSize().padding(2.dp)) {
                                if (f.kind == FieldKind.Radio) {
                                    drawCircle(Color.Black, radius = size.minDimension / 4)
                                } else {
                                    val p = androidx.compose.ui.graphics.Path().apply {
                                        moveTo(size.width * 0.2f, size.height * 0.55f)
                                        lineTo(size.width * 0.42f, size.height * 0.78f)
                                        lineTo(size.width * 0.82f, size.height * 0.25f)
                                    }
                                    drawPath(p, Color.Black, style = Stroke(width = size.minDimension * 0.12f))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

/** Fields in tab order: top to bottom, then left to right (DOC-15 step 4, without /Tabs). */
internal fun formOrder(fields: List<FormField>): List<FormField> =
    fields.filterNot { it.readOnly }.sortedWith(compareBy<FormField>({ (it.rect.y / 4).roundToInt() }, { it.rect.x }))

/** The bar that says a page has a form, with highlight, previous, next and done (DOC-15). */
@Composable
internal fun FormBar(
    filling: Boolean,
    showFields: Boolean,
    onFill: () -> Unit,
    onToggleShow: () -> Unit,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onDone: () -> Unit,
) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(20.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 4.dp,
        modifier = Modifier.testTag("formBar"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = Spacing.s3, vertical = 2.dp)) {
            Text(stringResource(R.string.doc_form_found), style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
            TextButton(onClick = onToggleShow) {
                Text(stringResource(if (showFields) R.string.doc_form_hide_fields else R.string.doc_form_show_fields), color = ink.onSurface)
            }
            if (filling) {
                TextButton(onClick = onPrevious) { Text(stringResource(R.string.doc_form_previous), color = ink.onSurface) }
                TextButton(onClick = onNext) { Text(stringResource(R.string.doc_form_next), color = ink.onSurface) }
                TextButton(onClick = onDone) { Text(stringResource(R.string.done), color = ink.accent) }
            } else {
                TextButton(onClick = onFill, modifier = Modifier.testTag("fillForm")) { Text(stringResource(R.string.doc_form_fill), color = ink.accent) }
            }
        }
    }
}

/**
 * A finger (or mouse) tap on a highlight or its note mark opens the highlight sheet in every
 * tool, as on iOS (DOC-03); Select mode has its own. The canvas still gets every touch: this
 * only watches, and for a tap that hit a highlight it takes the finger's lift, so the canvas sees
 * a cancel and keeps no dot of finger ink. Drags, a second finger, a long press and the pen pass
 * through untouched.
 */
@Composable
internal fun Modifier.highlightTaps(
    enabled: Boolean,
    session: PdfSession,
    transform: ViewTransform,
    onEditHighlight: (Highlight) -> Unit,
): Modifier {
    if (!enabled) return this
    val current by androidx.compose.runtime.rememberUpdatedState(transform)
    val onEdit by androidx.compose.runtime.rememberUpdatedState(onEditHighlight)
    return pointerInput(session) {
        awaitEachGesture {
            val down = awaitFirstDown(requireUnconsumed = false, pass = androidx.compose.ui.input.pointer.PointerEventPass.Initial)
            if (down.type == androidx.compose.ui.input.pointer.PointerType.Stylus ||
                down.type == androidx.compose.ui.input.pointer.PointerType.Eraser
            ) {
                return@awaitEachGesture
            }
            val page = session.currentPage
            val t = current
            val hit = session.highlights.hitTestTap(
                page,
                t.toPageX(down.position.x),
                t.toPageY(down.position.y),
                pageWidth = session.notebook.pageSize(page).width,
            ) ?: return@awaitEachGesture
            val slop = viewConfiguration.touchSlop
            val deadline = down.uptimeMillis + viewConfiguration.longPressTimeoutMillis
            while (true) {
                val event = awaitPointerEvent(androidx.compose.ui.input.pointer.PointerEventPass.Initial)
                if (event.changes.size > 1) return@awaitEachGesture
                val c = event.changes.firstOrNull { it.id == down.id } ?: return@awaitEachGesture
                if ((c.position - down.position).getDistance() > slop || c.uptimeMillis > deadline) return@awaitEachGesture
                if (!c.pressed) {
                    c.consume()
                    onEdit(hit)
                    return@awaitEachGesture
                }
            }
        }
    }
}
