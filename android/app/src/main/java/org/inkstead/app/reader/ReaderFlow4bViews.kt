// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.graphics.BitmapFactory
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.systemGestureExclusion
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.ReadingFont
import org.inkstead.app.ink.ViewTransform
import kotlin.math.roundToInt
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkTextField

/**
 * The handle on the page's edge (Margin A2): pulling it makes room for notes, the width following
 * the finger with "Margin 40 %" and "Release to add" over it; pulling it back removes the margin.
 * With room beside the page the handle sits on the outer edge and is pulled outwards; when the
 * page fills the width it sits where the page meets its margin and the margin is pulled in over
 * the page, as wide as the page will have it once it is fitted again. A tap opens the margin
 * panel, which does the same without a gesture. Page positions are view pixels, which
 * right-to-left does not mirror: the margin is on the page's right.
 */
@Composable
internal fun MarginPullHandle(
    transform: ViewTransform,
    /** The PDF page's own size, in points. */
    pageWidth: Float,
    pageHeight: Float,
    /** The margin the page has now, as a fraction of [pageWidth]. */
    current: Float,
    onRelease: (MarginPull.Outcome) -> Unit,
    onOpenPanel: () -> Unit,
    /** Room under the hint, so it sits above the pen tray. */
    hintBottom: androidx.compose.ui.unit.Dp = 18.dp,
) {
    val ink = LocalInkColors.current
    val density = LocalDensity.current
    var box by remember { mutableStateOf(IntOffset.Zero) }
    var dragging by remember { mutableStateOf(false) }
    var fraction by remember { mutableFloatStateOf(current) }
    var travel by remember { mutableFloatStateOf(0f) }
    var inward by remember { mutableStateOf(false) }
    val latest by rememberUpdatedState(current)
    val t by rememberUpdatedState(transform)
    val left = transform.toScreenX(0f)
    val pdfRight = transform.toScreenX(pageWidth)
    val outer = transform.toScreenX(pageWidth * (1f + current))
    val room = with(density) { MarginPull.ROOM_DP.dp.toPx() }
    val pullsIn = if (dragging) inward else box.x > 0 && box.x - outer < room
    // Where the boundary or the edge is while pulling.
    val shown = if (dragging) fraction else current
    // Pulled in, the handle sits just inside the page's edge, clear of the screen edge where the
    // system's back gesture starts.
    val inset = with(density) { 14.dp.toPx() }
    val handleX = when {
        !pullsIn -> transform.toScreenX(pageWidth * (1f + shown))
        dragging -> pdfRight - inset + travel
        else -> pdfRight - inset
    }
    val top = transform.toScreenY(0f)
    val bottom = transform.toScreenY(pageHeight)
    val handleW = with(density) { 18.dp.toPx() }
    val handleH = with(density) { 72.dp.toPx() }
    // In the middle of the part of the page edge that is on screen.
    val visibleTop = top.coerceAtLeast(0f)
    val visibleBottom = if (box.y > 0) bottom.coerceAtMost(box.y.toFloat()) else bottom
    val centerY = (visibleTop + visibleBottom) / 2f
    val label = stringResource(R.string.reader_margin_pull)
    Box(
        Modifier
            .fillMaxSize()
            .onSizeChanged { box = IntOffset(it.width, it.height) },
        contentAlignment = AbsoluteAlignment.TopLeft,
    ) {
        if (dragging) {
            Canvas(Modifier.fillMaxSize()) {
                // From where the margin starts to where it ends, on screen.
                val (from, to) = if (inward) (pdfRight + travel) to outer else pdfRight to handleX
                if (!inward && outer > pdfRight) {
                    // The margin the page has drawn now is covered first.
                    drawRect(ink.surfaceSunken, Offset(pdfRight, top), Size(outer - pdfRight + 2f, bottom - top))
                }
                if (to > from + 1f) {
                    drawRect(ink.page, Offset(from, top), Size(to - from, bottom - top))
                    val step = 24f * t.scale * (if (inward) (to - left) / (outer - left).coerceAtLeast(1f) else 1f)
                    var y = top + step * 2
                    while (step > 2f && y < bottom) {
                        drawLine(ink.templateLine, Offset(from, y), Offset(to, y), strokeWidth = 1f)
                        y += step
                    }
                    val dash = PathEffect.dashPathEffect(floatArrayOf(8.dp.toPx(), 6.dp.toPx()))
                    val path = androidx.compose.ui.graphics.Path().apply {
                        moveTo(from, top)
                        lineTo(to, top)
                        lineTo(to, bottom)
                        lineTo(from, bottom)
                        if (inward) close()
                    }
                    drawPath(path, ink.accent, style = Stroke(width = 2.dp.toPx(), pathEffect = dash))
                }
            }
        }
        // The handle: a grip on the page's edge, while that edge is in view.
        if (dragging || box.x == 0 || handleX in 0f..box.x.toFloat()) Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .absoluteOffset {
                    val x = (handleX - handleW / 2f).coerceIn(0f, (box.x - handleW).coerceAtLeast(0f))
                    IntOffset(x.roundToInt(), (centerY - handleH / 2f).roundToInt())
                }
                .size(18.dp, 72.dp)
                // On the screen's edge the handle wins over the system back gesture.
                .systemGestureExclusion()
                .clip(RoundedCornerShape(9.dp))
                .clickable(onClick = onOpenPanel)
                .semantics {
                    contentDescription = label
                    role = Role.Button
                }
                .pointerInput(pageWidth) {
                    detectHorizontalDragGestures(
                        onDragStart = {
                            fraction = latest
                            travel = 0f
                            inward = box.x - t.toScreenX(pageWidth * (1f + latest)) < room
                            dragging = true
                        },
                        onHorizontalDrag = { change, dx ->
                            change.consume()
                            travel += dx
                            fraction = if (inward) {
                                val l = t.toScreenX(0f)
                                MarginPull.inward(l, t.toScreenX(pageWidth * (1f + latest)), t.toScreenX(pageWidth) + travel)
                            } else {
                                MarginPull.fraction(latest, travel, pageWidth * t.scale)
                            }
                        },
                        onDragEnd = {
                            dragging = false
                            onRelease(MarginPull.outcome(fraction, latest > 0f))
                        },
                        onDragCancel = { dragging = false },
                    )
                }
                .testTag("marginHandle"),
        ) {
            Surface(
                color = if (dragging) androidx.compose.ui.graphics.lerp(ink.surfaceRaised, ink.accent, 0.16f) else ink.surfaceRaised,
                shape = RoundedCornerShape(9.dp),
                border = BorderStroke(2.dp, ink.accent),
                modifier = Modifier.fillMaxSize(),
            ) {
                Icon(painterResource(R.drawable.ic_kb_drag_handle), contentDescription = null, tint = ink.accent, modifier = Modifier.padding(vertical = 26.dp))
            }
        }
        if (dragging) {
            // "Margin 40 %" and what letting go does, beside the handle.
            Surface(
                color = ink.onSurface,
                contentColor = ink.surface,
                shape = RoundedCornerShape(10.dp),
                modifier = Modifier
                    .absoluteOffset {
                        val w = with(density) { 132.dp.toPx() }
                        val x = (handleX - w - handleW).coerceIn(0f, (box.x - w).coerceAtLeast(0f))
                        IntOffset(x.roundToInt(), (centerY - handleH / 2f - with(density) { 64.dp.toPx() }).roundToInt().coerceAtLeast(0))
                    }
                    .width(132.dp)
                    .testTag("marginPullLabel"),
            ) {
                Column(Modifier.padding(horizontal = 12.dp, vertical = 8.dp)) {
                    Text(stringResource(R.string.reader_margin_percent, MarginPull.percent(fraction)), style = MaterialTheme.typography.labelLarge, fontWeight = FontWeight.SemiBold)
                    Text(
                        stringResource(if (MarginPull.adds(fraction)) R.string.reader_margin_release else R.string.reader_margin_further),
                        style = MaterialTheme.typography.labelMedium,
                    )
                }
            }
            MarginPullHint(Modifier.align(Alignment.BottomCenter).padding(bottom = hintBottom, start = Spacing.s4, end = Spacing.s4))
        }
    }
}

/** "Pull any page edge to make room for notes. Pull it back to remove the margin." */
@Composable
private fun MarginPullHint(modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    Surface(
        color = ink.surfaceRaised,
        contentColor = ink.onSurface,
        shape = RoundedCornerShape(14.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 4.dp,
        modifier = modifier.testTag("marginPullHint"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) {
            Icon(painterResource(R.drawable.ic_hand), contentDescription = null, tint = ink.accent, modifier = Modifier.size(18.dp))
            Text(stringResource(R.string.reader_margin_pull_hint), style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(start = 10.dp))
        }
    }
}

/**
 * The excerpt collection (Margin A4): the excerpts "Add to collection" keeps in the collection
 * note next to the PDF, each with its picture or quote and the page it links back to. A tap on
 * one turns there. Grid or List, as the board.
 */
@Composable
internal fun ExcerptCollectionPane(
    repository: org.inkstead.app.editor.InkRepository,
    notePath: String,
    /** Changes when an excerpt was added, so the note is read again. */
    revision: Int,
    pdfPath: String,
    onGo: (ExcerptEntry) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier,
    /** Make a note (owner-kept rows, flow 4): the collection opens as a Markdown note. */
    onOpenNote: (() -> Unit)? = null,
    /** Pick the excerpt pen (owner-kept rows, flow 4): from the empty collection, the pen in the hand. */
    onPickPen: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    var entries by remember(notePath) { mutableStateOf<List<ExcerptEntry>?>(null) }
    var title by remember(notePath) { mutableStateOf(org.inkstead.app.library.LibraryPaths.stem(notePath)) }
    var grid by rememberSaveable { mutableStateOf(true) }
    LaunchedEffect(notePath, revision) {
        entries = withContext(Dispatchers.IO) {
            runCatching {
                val note = repository.library.openNote(notePath)
                title = note.title().ifBlank { title }
                ExcerptCollection.parse(note.text(), notePath)
            }.getOrDefault(emptyList())
        }
    }
    val list = entries.orEmpty()
    Column(
        modifier
            .background(ink.surface)
            .padding(horizontal = Spacing.s6, vertical = Spacing.s4)
            .testTag("excerptCollection"),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(painterResource(R.drawable.ic_grid), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(18.dp))
            Text(stringResource(R.string.reader_collection), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, modifier = Modifier.padding(start = 8.dp).weight(1f))
            ReaderButton(R.drawable.ic_close, R.string.close, tag = "collectionClose", onClick = onClose)
        }
        Text(
            title,
            style = MaterialTheme.typography.headlineMedium.copy(fontFamily = ReadingFont),
            fontWeight = FontWeight.SemiBold,
            color = ink.onSurface,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(top = 4.dp).semantics { heading() },
        )
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = Spacing.s3, bottom = Spacing.s4)) {
            CountChip(pluralStringResource(R.plurals.reader_excerpts, list.size, list.size))
            Spacer(Modifier.width(8.dp))
            CountChip(pluralStringResource(R.plurals.reader_sources, ExcerptCollection.sources(list), ExcerptCollection.sources(list)))
            Spacer(Modifier.weight(1f))
            if (onOpenNote != null && list.isNotEmpty()) {
                org.inkstead.inkdesign.InkButton(
                    stringResource(R.string.doc_collection_make_note),
                    onOpenNote,
                    style = org.inkstead.inkdesign.InkButtonStyle.Secondary,
                    icon = painterResource(R.drawable.ic_note),
                    modifier = Modifier.padding(end = Spacing.s2).testTag("collectionNote"),
                )
            }
            org.inkstead.inkdesign.InkSegmented(
                options = listOf(stringResource(R.string.reader_grid), stringResource(R.string.reader_list)),
                selected = if (grid) 0 else 1,
                onSelect = { grid = it == 0 },
                modifier = Modifier.width(150.dp).testTag("collectionView"),
            )
        }
        when {
            entries == null -> Unit
            list.isEmpty() -> Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3), modifier = Modifier.testTag("collectionEmpty")) {
                Text(
                    stringResource(R.string.reader_collection_empty),
                    style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont),
                    color = ink.onSurface,
                )
                if (onPickPen != null) {
                    org.inkstead.inkdesign.InkButton(
                        stringResource(R.string.doc_collection_pick_pen),
                        onPickPen,
                        icon = painterResource(R.drawable.ic_scissors),
                        modifier = Modifier.testTag("collectionPickPen"),
                    )
                }
            }
            else -> LazyVerticalGrid(
                columns = if (grid) GridCells.Adaptive(180.dp) else GridCells.Fixed(1),
                horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
                verticalArrangement = Arrangement.spacedBy(Spacing.s3),
                modifier = Modifier.fillMaxSize(),
            ) {
                items(list) { e ->
                    ExcerptCard(repository, e, grid, enabled = ExcerptCollection.isFrom(e, pdfPath)) { onGo(e) }
                }
            }
        }
    }
}

@Composable
private fun CountChip(text: String) {
    val ink = LocalInkColors.current
    Text(
        text,
        style = MaterialTheme.typography.labelLarge,
        color = ink.onSurface,
        modifier = Modifier.clip(RoundedCornerShape(8.dp)).background(ink.surfaceSunken).padding(horizontal = 10.dp, vertical = 5.dp),
    )
}

@Composable
private fun ExcerptCard(repository: org.inkstead.app.editor.InkRepository, e: ExcerptEntry, grid: Boolean, enabled: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    var picture by remember(e.image) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(e.image) {
        val path = e.image ?: return@LaunchedEffect
        picture = withContext(Dispatchers.IO) {
            runCatching {
                val file = repository.fileOf(path) ?: return@runCatching null
                val opts = BitmapFactory.Options().apply { inSampleSize = 2 }
                BitmapFactory.decodeFile(file.path, opts)?.asImageBitmap()
            }.getOrNull()
        }
    }
    val goLabel = stringResource(R.string.reader_source_go, e.label)
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(16.dp),
        border = BorderStroke(1.dp, ink.outline),
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .clickable(enabled = enabled, onClick = onClick)
            .semantics(mergeDescendants = true) { if (enabled) contentDescription = goLabel }
            .testTag("excerptCard"),
    ) {
        val art: @Composable (Modifier) -> Unit = { m ->
            Box(m.background(ink.page), contentAlignment = Alignment.Center) {
                val p = picture
                when {
                    p != null -> Image(p, contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize().padding(8.dp))
                    e.quote.isNotEmpty() -> Text(
                        "“${e.quote}”",
                        style = MaterialTheme.typography.bodyLarge.copy(fontFamily = ReadingFont),
                        fontStyle = FontStyle.Italic,
                        color = org.inkstead.app.design.InkTokens.Ink.inkBlack,
                        maxLines = 4,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.padding(12.dp),
                    )
                }
            }
        }
        val caption: @Composable (Modifier) -> Unit = { m ->
            Column(m.padding(horizontal = 14.dp, vertical = 12.dp)) {
                if (e.quote.isNotEmpty() && picture != null) {
                    Text(e.quote, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold, color = ink.onSurface, maxLines = 2, overflow = TextOverflow.Ellipsis)
                }
                Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
                    Icon(painterResource(R.drawable.ic_link), contentDescription = null, tint = ink.accent, modifier = Modifier.size(14.dp))
                    Text(e.label, style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.padding(start = 6.dp))
                }
            }
        }
        if (grid) {
            Column {
                art(Modifier.fillMaxWidth().aspectRatio(1.6f))
                androidx.compose.material3.HorizontalDivider(color = ink.outline)
                caption(Modifier.fillMaxWidth())
            }
        } else {
            Row(verticalAlignment = Alignment.CenterVertically) {
                art(Modifier.width(120.dp).heightIn(min = 76.dp).aspectRatio(1.6f))
                caption(Modifier.weight(1f))
            }
        }
    }
}

/**
 * "Make a flashcard" from a selection (Mark A1), as on the iPad: the selection is the back and
 * the front is asked for; the card keeps a link to the page.
 */
@Composable
internal fun FlashcardDialog(back: String, source: String, onDismiss: () -> Unit, onAdd: (front: String, back: String) -> Unit) {
    var front by remember { mutableStateOf("") }
    var answer by remember(back) { mutableStateOf(back) }
    val ink = LocalInkColors.current
    InkAlertDialog(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("flashcardDialog"),
        title = { Text(stringResource(R.string.reader_make_flashcard)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
                InkTextField(front, { front = it }, stringResource(R.string.reader_card_front), modifier = Modifier.fillMaxWidth().testTag("flashcardFront"), placeholder = stringResource(R.string.reader_card_question), lines = 2, maxLines = 4)
                InkTextField(answer, { answer = it }, stringResource(R.string.reader_card_back), modifier = Modifier.fillMaxWidth().testTag("flashcardBack"), placeholder = stringResource(R.string.study_answer), lines = 2, maxLines = 8)
                Text(stringResource(R.string.reader_card_linked, source), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            }
        },
        confirmButton = {
            InkButton(stringResource(R.string.reader_add_card), { onAdd(front, answer) }, style = InkButtonStyle.Quiet, enabled = front.isNotBlank() && answer.isNotBlank(), modifier = Modifier.testTag("flashcardAdd"))
        },
        dismissButton = { InkButton(stringResource(R.string.cancel), onDismiss, style = InkButtonStyle.Quiet) },
    )
}

/** Appends the card to the document's deck and returns the deck's path. Blocking. */
internal fun addSelectionFlashcard(
    library: org.inkstead.app.ink.InkLibraryHandle,
    documentPath: String,
    front: String,
    back: String,
    page: Int,
): String {
    val deck = SelectionFlashcards.deckName(documentPath)
    if (runCatching { library.item(SelectionFlashcards.FOLDER) }.isFailure) library.createFolder("", SelectionFlashcards.FOLDER)
    val file = SelectionFlashcards.deckPath(documentPath)
    val exists = runCatching { library.item(file) }.isSuccess
    val path = if (exists) file else library.createNote(SelectionFlashcards.FOLDER, deck).path
    val note = library.openNote(path)
    val text = if (exists) note.text() else ""
    val add = SelectionFlashcards.addition(text, deck, front, back, SelectionFlashcards.sourceLink(documentPath, page))
    // A new deck starts with its tag, in place of whatever a new note begins with.
    if (text.isEmpty()) note.setText(add) else note.replace(text.length, 0, add)
    note.save()
    return path
}
