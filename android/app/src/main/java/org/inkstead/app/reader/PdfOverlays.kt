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
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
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
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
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
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.document.MarkKinds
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
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.PdfFormFieldTokens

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
    onSearchFor: (String) -> Unit = {},
    /** Mark A1: make a flashcard whose back is the selected text. */
    onFlashcard: (String) -> Unit = {},
    /** False in an encrypted folder or a locked notebook: Look up would send the text to a web search. */
    canLookUp: Boolean = true,
    /** The selection is gone (tapped away, or an action ran): the reader goes back to the page (P1). */
    onEnd: () -> Unit = {},
    /** P5: Look up opens the reader's Look up card for the words; null fires the system look up as before. */
    onLookUpWords: ((String) -> Unit)? = null,
) {
    val context = LocalContext.current
    val uiResources = androidx.compose.ui.platform.LocalResources.current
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
    val gap = with(LocalDensity.current) { 12.dp.toPx() }
    var boxSize by remember { mutableStateOf(IntOffset.Zero) }
    var menuSize by remember { mutableStateOf(IntOffset.Zero) }

    fun clear() {
        anchor = null
        focus = null
        onEnd()
    }

    // A finger long press on words in the page view starts the selection on that word (P1).
    LaunchedEffect(session.selectAt, text) {
        val (x, y) = session.selectAt ?: return@LaunchedEffect
        if (text == null) return@LaunchedEffect
        session.selectAt = null
        text.glyphAt(x, y)?.let { g ->
            val w = text.wordAt(g)
            anchor = w.first
            focus = w.last
        }
    }

    // Page positions are in view pixels, which RTL does not mirror.
    Box(
        contentAlignment = AbsoluteAlignment.TopLeft,
        modifier = Modifier
            .fillMaxSize()
            .testTag("selectionOverlay")
            .onSizeChanged { boxSize = IntOffset(it.width, it.height) }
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
                drawRect(ink.accent, o, s, alpha = 0.28f)
            }
        }
        if (rects.isNotEmpty() && !dragging && text != null) {
            val top = rects.minOf { it.y }
            val left = rects.minOf { it.x }
            val quote = text.textOf(range)
            val bottom = rects.maxOf { it.bottom }
            // Above the selection, or under it when there is no room; kept inside the page view.
            val above = (transform.toScreenY(top) - gap - menuSize.y).roundToInt()
            val y = if (above >= 0) above else (transform.toScreenY(bottom) + gap).roundToInt()
            val x = transform.toScreenX(left).roundToInt().coerceAtMost(boxSize.x - menuSize.x).coerceAtLeast(0)
            SelectionMenu(
                at = IntOffset(x, y.coerceAtLeast(0)),
                onSize = { menuSize = it },
                // A colour highlights, then opens the highlight editor on it (`f4_pdf_highlight`).
                onColor = { c ->
                    session.addHighlight(page, rects, quote, c.hex) { onEditHighlight(it) }
                    clear()
                },
                onNote = {
                    session.addHighlight(page, rects, quote, HighlightColor.Default.hex) { onEditHighlight(it) }
                    clear()
                },
                onMark = { kind ->
                    session.addMark(kind, page, rects, quote)
                    clear()
                },
                // The quote goes with a link back to its page (`f4_pdf_copied`).
                onCopy = {
                    val source = uiResources.getString(R.string.reader_source_page, session.doc.title(), page + 1)
                    copyText(context, "$quote\n\n${org.inkstead.app.document.DocFiles.pageLink(session.doc.path, page, source)}")
                    onMessage(uiResources.getString(R.string.reader_copied_link, source))
                    clear()
                },
                onLookUp = if (!canLookUp) null else {
                    {
                        if (onLookUpWords != null) {
                            onLookUpWords(quote)
                        } else if (!lookUp(context, quote)) {
                            onMessage(uiResources.getString(R.string.toast_action_failed))
                        }
                        clear()
                    }
                },
                onClip = {
                    DocRect.unionOf(rects)?.let(onClip)
                    clear()
                },
                onFlashcard = {
                    onFlashcard(quote)
                    clear()
                },
                onSearch = {
                    onSearchFor(quote)
                    clear()
                },
                onShare = {
                    shareText(context, quote)
                    clear()
                },
            )
        }
    }
}

/**
 * The selection menu (Mark A1): the five highlight colors on top, then Copy, Add note, Look up,
 * Clip to note, Flashcard and More, each an icon over its name.
 */
@Composable
private fun SelectionMenu(
    at: IntOffset,
    onSize: (IntOffset) -> Unit,
    onColor: (HighlightColor) -> Unit,
    onNote: () -> Unit,
    /** Underline, from More (`f4_pdf_select_more`): [MarkKinds.UNDERLINE]. */
    onMark: (String) -> Unit,
    onCopy: () -> Unit,
    /** Null leaves Look up out (iOS removes the system Look up the same way). */
    onLookUp: (() -> Unit)?,
    onClip: () -> Unit,
    onFlashcard: () -> Unit,
    onSearch: () -> Unit,
    onShare: () -> Unit,
) {
    val ink = LocalInkColors.current
    var more by remember { mutableStateOf(false) }
    // Lumen (LumenArea.Pdf, board read/pdf.js `selmenu`): the tray's surface in the card's 20 dp corners, its edge
    // only in e-ink where no shadow lifts it.
    val lumen = org.inkstead.app.ui.LocalAppSettings.current?.lumen?.pdf == true
    val eink = org.inkstead.app.design.LocalEink.current
    Surface(
        color = if (lumen) org.inkstead.inkdesign.TrayDockTokens.fill(ink) else ink.surfaceRaised,
        shape = RoundedCornerShape(if (lumen) org.inkstead.inkdesign.LumenSurfaces.cardRadius else 16.dp),
        border = if (!lumen) BorderStroke(1.dp, ink.outline) else if (eink) BorderStroke(1.5.dp, org.inkstead.inkdesign.TrayDockTokens.edge(ink)) else null,
        shadowElevation = if (lumen && eink) 0.dp else 8.dp,
        modifier = Modifier
            .absoluteOffset { at }
            .onSizeChanged { onSize(IntOffset(it.width, it.height)) }
            .testTag("selectionMenu"),
    ) {
        Column(Modifier.width(androidx.compose.foundation.layout.IntrinsicSize.Max).padding(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 6.dp, end = 6.dp, top = 4.dp, bottom = 10.dp)) {
                // The five colours alone (`f4_pdf_select`); Underline is in More, Strike in the highlight editor.
                HighlightSwatches(selected = null, onPick = onColor)
            }
            androidx.compose.material3.HorizontalDivider(color = ink.outline)
            // One row where it fits; longer words or larger text go on to a second, so More is always there.
            FlowRow(Modifier.padding(top = 6.dp)) {
                MenuAction(R.drawable.ic_copy, R.string.doc_copy, "selCopy", onCopy)
                MenuAction(R.drawable.ic_note, R.string.doc_add_note, "selNote", onNote)
                if (onLookUp != null) MenuAction(R.drawable.ic_globe, R.string.reader_look_up, "selLookUp", onLookUp)
                MenuAction(R.drawable.ic_scissors, R.string.doc_clip_to_note, "clipToNote", onClip)
                MenuAction(R.drawable.ic_kb_cards, R.string.study_flashcard, "selFlashcard", onFlashcard)
                Box {
                    MenuAction(R.drawable.ic_more, R.string.more, "selMore") { more = true }
                    org.inkstead.app.design.InkDropdownMenu(expanded = more, onDismissRequest = { more = false }) {
                        androidx.compose.material3.DropdownMenuItem(
                            text = { Text(stringResource(R.string.reader_underline)) },
                            leadingIcon = { androidx.compose.material3.Icon(painterResource(R.drawable.ic_underline), null) },
                            onClick = { more = false; onMark(MarkKinds.UNDERLINE) },
                            modifier = Modifier.testTag("selUnderline"),
                        )
                        androidx.compose.material3.DropdownMenuItem(
                            text = { Text(stringResource(R.string.reader_search_for)) },
                            leadingIcon = { androidx.compose.material3.Icon(painterResource(R.drawable.ic_search), null) },
                            onClick = { more = false; onSearch() },
                        )
                        androidx.compose.material3.DropdownMenuItem(
                            text = { Text(stringResource(R.string.reader_share)) },
                            leadingIcon = { androidx.compose.material3.Icon(painterResource(R.drawable.ic_share), null) },
                            onClick = { more = false; onShare() },
                        )
                    }
                }
            }
        }
    }
}

/** An action in a reader menu bar: the icon over its name, at least 56 wide so six fit beside each other on a phone. */
@Composable
internal fun MenuAction(icon: Int, label: Int, tag: String, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(3.dp),
        modifier = Modifier
            .widthIn(min = 56.dp)
            .clip(RoundedCornerShape(10.dp))
            .clickable(onClick = onClick)
            .semantics(mergeDescendants = true) { role = Role.Button }
            .padding(horizontal = 6.dp, vertical = 6.dp)
            .testTag(tag),
    ) {
        androidx.compose.material3.Icon(painterResource(icon), contentDescription = null, tint = ink.onSurface, modifier = Modifier.size(22.dp))
        Text(stringResource(label), style = MaterialTheme.typography.labelMedium, color = ink.onSurface, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}

/** Looks [text] up with an app that offers it (a dictionary or the web); false when none can. */
/** Whether an app on this device defines words (it answers "process text", as a dictionary app does). P5. */
internal fun canDefine(context: Context): Boolean = runCatching {
    val intent = android.content.Intent(android.content.Intent.ACTION_PROCESS_TEXT).setType("text/plain")
    context.packageManager.queryIntentActivities(intent, 0).isNotEmpty()
}.getOrDefault(false)

/** "Define": hands the words to the app that defines them (P5). */
internal fun define(context: Context, text: String): Boolean = runCatching {
    val intent = android.content.Intent(android.content.Intent.ACTION_PROCESS_TEXT)
        .setType("text/plain")
        .putExtra(android.content.Intent.EXTRA_PROCESS_TEXT, text)
        .putExtra(android.content.Intent.EXTRA_PROCESS_TEXT_READONLY, true)
    context.startActivity(android.content.Intent.createChooser(intent, null).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
}.isSuccess

/** The web search, after the reader asked (P5): the words only, to the browser's search engine. */
internal fun webSearch(context: Context, text: String): Boolean = runCatching {
    val intent = android.content.Intent(android.content.Intent.ACTION_WEB_SEARCH).putExtra(android.app.SearchManager.QUERY, text)
    context.startActivity(intent.addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
}.isSuccess

internal fun lookUp(context: Context, text: String): Boolean {
    val process = android.content.Intent(android.content.Intent.ACTION_PROCESS_TEXT)
        .setType("text/plain")
        .putExtra(android.content.Intent.EXTRA_PROCESS_TEXT, text)
        .putExtra(android.content.Intent.EXTRA_PROCESS_TEXT_READONLY, true)
    val search = android.content.Intent(android.content.Intent.ACTION_WEB_SEARCH).putExtra(android.app.SearchManager.QUERY, text)
    for (intent in listOf(search, process)) {
        val ok = runCatching {
            context.startActivity(android.content.Intent.createChooser(intent, null).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
        }.isSuccess
        if (ok) return true
    }
    return false
}

/** Hands plain text to the share sheet. */
internal fun shareText(context: Context, text: String) {
    val send = android.content.Intent(android.content.Intent.ACTION_SEND).setType("text/plain").putExtra(android.content.Intent.EXTRA_TEXT, text)
    runCatching { context.startActivity(android.content.Intent.createChooser(send, null).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

/**
 * The Excerpt Pen (DOC-10, Margin A3): draw a loop around a formula, figure or sentence, or drag a
 * rectangle over it. The dashed outline stays until the menu sends it somewhere or it is
 * cancelled; the core cuts the box around it.
 */
@Composable
internal fun ExcerptOverlay(
    transform: ViewTransform,
    page: Int,
    onSendToNote: (DocRect) -> Unit,
    onCollection: (DocRect) -> Unit,
    onCopy: (DocRect) -> Unit,
    /** "Mechanics, p. 112": where the excerpt keeps a link back to. */
    source: String = "",
    shape: ExcerptShape = ExcerptShape.Loop,
    onShape: (ExcerptShape) -> Unit = {},
) {
    val ink = LocalInkColors.current
    var start by remember(page) { mutableStateOf<Offset?>(null) }
    var end by remember(page) { mutableStateOf<Offset?>(null) }
    var loop by remember(page) { mutableStateOf<List<PagePoint>>(emptyList()) }
    var dragging by remember { mutableStateOf(false) }
    var downAt by remember { mutableStateOf(Offset.Unspecified) }
    var boxSize by remember { mutableStateOf(IntOffset.Zero) }
    var menuSize by remember { mutableStateOf(IntOffset.Zero) }
    val rectArea = if (start != null && end != null) {
        DocRect.spanning(transform.toPageX(start!!.x), transform.toPageY(start!!.y), transform.toPageX(end!!.x), transform.toPageY(end!!.y))
    } else {
        null
    }
    // A loop that was drawn keeps its box when the menu switches to Rectangle, and the other way.
    val loopArea = ExcerptLoop.area(loop, minSize = 0f)
    val area = loopArea ?: rectArea
    fun reset() {
        start = null
        end = null
        loop = emptyList()
    }
    fun pagePoint(o: Offset) = PagePoint(transform.toPageX(o.x), transform.toPageY(o.y))
    Box(
        contentAlignment = AbsoluteAlignment.TopLeft,
        modifier = Modifier
            .fillMaxSize()
            .testTag("excerptOverlay")
            .onSizeChanged { boxSize = IntOffset(it.width, it.height) }
            .onTouchDown { downAt = it }
            .pointerInput(page, transform, shape) {
                detectDragGestures(
                    onDragStart = { slop ->
                        reset()
                        val from = if (downAt.isSpecified) downAt else slop
                        if (shape == ExcerptShape.Loop) {
                            loop = ExcerptLoop.add(listOf(pagePoint(from)), pagePoint(slop))
                        } else {
                            start = from
                            end = slop
                        }
                        dragging = true
                    },
                    onDrag = { change, _ ->
                        change.consume()
                        if (shape == ExcerptShape.Loop) loop = ExcerptLoop.add(loop, pagePoint(change.position)) else end = change.position
                    },
                    onDragEnd = {
                        dragging = false
                        // A loop too small to clip is dropped, as a tap would be.
                        if (shape == ExcerptShape.Loop && ExcerptLoop.area(loop) == null) loop = emptyList()
                    },
                    onDragCancel = { dragging = false; reset() },
                )
            }
            .pointerInput(page) { detectTapGestures(onTap = { reset() }) },
    ) {
        Canvas(Modifier.fillMaxSize()) {
            val dash = PathEffect.dashPathEffect(floatArrayOf(10.dp.toPx(), 6.dp.toPx()))
            val outline = Stroke(width = 2.dp.toPx(), pathEffect = dash)
            if (loop.size > 1 && (shape == ExcerptShape.Loop || dragging)) {
                val path = androidx.compose.ui.graphics.Path().apply {
                    moveTo(transform.toScreenX(loop[0].x), transform.toScreenY(loop[0].y))
                    for (i in 1 until loop.size) lineTo(transform.toScreenX(loop[i].x), transform.toScreenY(loop[i].y))
                    if (!dragging) close()
                }
                if (!dragging) drawPath(path, ink.accent, alpha = 0.08f)
                drawPath(path, ink.accent, style = outline)
                return@Canvas
            }
            val a = area ?: return@Canvas
            val (o, s) = transform.toView(a)
            drawRect(ink.accent, o, s, alpha = 0.08f)
            drawRect(ink.accent, o, s, style = outline)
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
                // Margin A3: Copy, Send to… and Add to collection, the link the excerpt keeps, and
                // whether the pen draws a loop or a rectangle.
                Column(Modifier.width(androidx.compose.foundation.layout.IntrinsicSize.Max).padding(8.dp)) {
                    Row {
                        MenuAction(R.drawable.ic_copy, R.string.doc_copy, "excerptCopy") { onCopy(a); reset() }
                        MenuAction(R.drawable.ic_note, R.string.reader_send_to, "excerptSend") { onSendToNote(a); reset() }
                        MenuAction(R.drawable.ic_grid, R.string.doc_add_to_collection, "excerptCollect") { onCollection(a); reset() }
                        MenuAction(R.drawable.ic_close, R.string.cancel, "excerptCancel") { reset() }
                    }
                    androidx.compose.material3.HorizontalDivider(color = ink.outline, modifier = Modifier.padding(top = 6.dp))
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = 8.dp, end = 2.dp, top = 6.dp, bottom = 2.dp)) {
                        if (source.isNotEmpty()) {
                            androidx.compose.material3.Icon(painterResource(R.drawable.ic_link), contentDescription = null, tint = ink.accent, modifier = Modifier.size(14.dp))
                            Text(
                                stringResource(R.string.reader_excerpt_link, source),
                                style = MaterialTheme.typography.bodySmall,
                                color = ink.onSurfaceMuted,
                                modifier = Modifier.padding(start = 6.dp, end = 8.dp).weight(1f),
                            )
                        } else {
                            androidx.compose.foundation.layout.Spacer(Modifier.weight(1f))
                        }
                        org.inkstead.inkdesign.InkSegmented(
                            options = listOf(stringResource(R.string.reader_excerpt_loop), stringResource(R.string.reader_excerpt_rectangle)),
                            selected = if (shape == ExcerptShape.Loop) 0 else 1,
                            onSelect = { onShape(if (it == 0) ExcerptShape.Loop else ExcerptShape.Rectangle) },
                            modifier = Modifier.width(240.dp).testTag("excerptShape"),
                        )
                    }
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
    Box(Modifier.fillMaxSize().testTag("formOverlay"), contentAlignment = AbsoluteAlignment.TopLeft) {
        fields.forEach { f ->
            val (o, s) = transform.toView(f.rect)
            val w = with(density) { s.width.toDp() }
            val h = with(density) { s.height.toDp() }
            val focused = order.getOrNull(focusIndex)?.id == f.id
            val base = Modifier
                .absoluteOffset { IntOffset(o.x.roundToInt(), o.y.roundToInt()) }
                .size(w, h)
                .border(BorderStroke(if (focused) 2.dp else 1.dp, if (focused) PdfFormFieldTokens.focus(ink) else PdfFormFieldTokens.edge(ink)))
                .testTag("field-${f.name}")
            when (f.kind) {
                FieldKind.Text -> {
                    val fontPx = (s.height * 0.62f).coerceIn(8f, 64f * density.density)
                    BasicTextField(
                        value = f.value,
                        onValueChange = { if (!f.readOnly) session.setField(f, it) },
                        readOnly = f.readOnly,
                        singleLine = s.height < s.width / 3,
                        textStyle = TextStyle(color = InkTokens.Ink.inkBlack, fontSize = with(density) { fontPx.toSp() }),
                        cursorBrush = SolidColor(PdfFormFieldTokens.caret(ink)),
                        modifier = base
                            .drawBehind { drawRect(PdfFormFieldTokens.edge(ink), alpha = 0.1f) }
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
                            .clip(if (f.kind == FieldKind.Radio) CircleShape else RoundedCornerShape(2.dp))
                            .drawBehind { drawRect(PdfFormFieldTokens.edge(ink), alpha = 0.1f) }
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
                                    drawCircle(PdfFormFieldTokens.mark(ink), radius = size.minDimension / 4)
                                } else {
                                    val p = androidx.compose.ui.graphics.Path().apply {
                                        moveTo(size.width * 0.2f, size.height * 0.55f)
                                        lineTo(size.width * 0.42f, size.height * 0.78f)
                                        lineTo(size.width * 0.82f, size.height * 0.25f)
                                    }
                                    drawPath(p, PdfFormFieldTokens.mark(ink), style = Stroke(width = size.minDimension * 0.12f))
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
    /** Fields on this page with a value, and all of them ("2 of 6 filled", `f4_pdf_form`). */
    filled: Int = 0,
    total: Int = 0,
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
            Text(
                if (total > 0) stringResource(R.string.reader_form_count, filled, total) else stringResource(R.string.doc_form_found),
                style = MaterialTheme.typography.labelLarge,
                color = ink.onSurface,
                modifier = Modifier.testTag("formCount"),
            )
            // "Highlight fields" as a switch (`f4_pdf_form`); Fill in with Previous / Next stays (P8).
            val highlightFields = stringResource(R.string.reader_form_highlight_fields)
            Row(
                verticalAlignment = Alignment.CenterVertically,
                modifier = Modifier
                    .padding(horizontal = Spacing.s2)
                    .heightIn(min = 48.dp)
                    .toggleable(value = showFields, role = androidx.compose.ui.semantics.Role.Switch, onValueChange = { onToggleShow() })
                    .testTag("formHighlightFields"),
            ) {
                Text(highlightFields, style = MaterialTheme.typography.labelLarge, color = ink.onSurface, modifier = Modifier.padding(end = Spacing.s2))
                org.inkstead.inkdesign.InkSwitch(checked = showFields, onCheckedChange = null)
            }
            if (filling) {
                InkButton(stringResource(R.string.doc_form_previous), onPrevious, style = InkButtonStyle.Quiet)
                InkButton(stringResource(R.string.doc_form_next), onNext, style = InkButtonStyle.Quiet)
                InkButton(stringResource(R.string.done), onDone, modifier = Modifier.testTag("formDone"))
            } else {
                InkButton(stringResource(R.string.doc_form_fill), onFill, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("fillForm"))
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
