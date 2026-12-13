// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.ClipOp
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.coroutines.launch
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.platform.LocalConfiguration
import org.inkstead.app.design.InkDropdownMenu
import androidx.compose.material3.DropdownMenuItem
import org.inkstead.app.R
import org.inkstead.app.lumen.scan.ScanActions
import org.inkstead.app.lumen.scan.ScanStrip
import org.inkstead.app.lumen.scan.lumenScan
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.CropHandlesTokens
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton
import sh.calvin.reorderable.ReorderableItem
import sh.calvin.reorderable.rememberReorderableLazyListState
import kotlin.math.roundToInt

/** Scanning always sits on a dark desk, in light and dark theme alike: its colors come from the dark set. */
internal val ScanDark = InkTokens.Theme.DARK.colors

/** The dark desk the pages lie on (crop-handles.json's desk, in the dark set). */
internal val ScanDesk = CropHandlesTokens.desk(ScanDark)

// A lazy strip can request many decodes at once. Keep peak memory independent of scroll speed.
private val previewWorker = Dispatchers.Default.limitedParallelism(1)

@Composable
internal fun rememberRendered(page: ScanPage, maxSide: Int): ImageBitmap? =
    rememberPreview(page, maxSide, original = false)

@Composable
private fun rememberPreview(page: ScanPage, maxSide: Int, original: Boolean): ImageBitmap? {
    var image by remember(page, maxSide, original) { mutableStateOf<ImageBitmap?>(null) }
    LaunchedEffect(page, maxSide, original) {
        var unpublished: android.graphics.Bitmap? = null
        try {
            withContext(previewWorker) {
                unpublished = runCatching {
                    if (original) ScanImages.photo(page, maxSide) else ScanImages.render(page, maxSide)
                }.getOrNull()
            }
            // Published images still belong to the render thread until its last display list is gone.
            image = unpublished?.asImageBitmap()
            unpublished = null
        } finally {
            unpublished?.recycle()
        }
    }
    return image
}

/**
 * Review scan (Review A1): the pages on the leading side to pick and reorder, the page on the
 * desk with its crop, and the tools under it. Crop opens the corners on the whole photo.
 */
@Composable
internal fun ScanReviewScreen(
    flow: ScanFlow,
    subtitle: String,
    toast: String?,
    onClose: () -> Unit,
    onAddPages: () -> Unit,
    onSave: () -> Unit,
    onRetake: () -> Unit,
    onToast: (String) -> Unit,
    /** A message with Undo, such as "Page 1 deleted". */
    onUndoToast: (String, () -> Unit) -> Unit = { text, _ -> onToast(text) },
    toastAction: Pair<String, () -> Unit>? = null,
) {
    val ink = LocalInkColors.current
    val lumen = lumenScan()
    val count = flow.pages.size
    Column(Modifier.fillMaxSize().background(ink.surface).windowInsetsPadding(WindowInsets.safeDrawing).testTag("scanReview")) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.fillMaxWidth().heightIn(min = 64.dp).padding(horizontal = Spacing.s3, vertical = Spacing.s2),
        ) {
            InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.scan_discard_a11y), onClose, modifier = Modifier.testTag("scanClose"), tint = ink.onSurface)
            if (lumen) {
                val resources = androidx.compose.ui.platform.LocalResources.current
                val scope = rememberCoroutineScope()
                Column(Modifier.weight(1f)) {
                    Text(stringResource(R.string.lumen_scan_review), style = MaterialTheme.typography.titleMedium, fontSize = 20.sp, lineHeight = 26.sp,
                        color = ink.onSurface, modifier = Modifier.semantics { heading() })
                    Text(if (count == 0) subtitle else stringResource(R.string.lumen_scan_position, flow.selected + 1, count),
                        style = MaterialTheme.typography.bodySmall, fontSize = 13.sp, lineHeight = 17.sp, color = ink.onSurfaceMuted, modifier = Modifier.testTag("scanSubtitle"))
                }
                if (flow.draft == null && count > 0) {
                    InkIconButton(painterResource(R.drawable.ic_camera), stringResource(R.string.scan_add_pages), onAddPages,
                        modifier = Modifier.testTag("scanAddCamera"), tint = ink.onSurface)
                    if (LocalConfiguration.current.screenWidthDp >= 600) {
                        InkIconButton(painterResource(R.drawable.ic_trash), stringResource(R.string.scan_delete),
                            { deletePage(flow, resources, onUndoToast) }, modifier = Modifier.testTag("scanDelete"), tint = ink.onSurface)
                    }
                    val page = flow.selectedPage
                    if (page != null) Box {
                        var more by remember(page.id) { mutableStateOf(false) }
                        InkIconButton(painterResource(R.drawable.ic_more), stringResource(R.string.more), { more = true },
                            modifier = Modifier.testTag("scanMore"), tint = ink.onSurface)
                        InkDropdownMenu(more, { more = false }) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.scan_use_for_all)) },
                                modifier = Modifier.testTag("scanFilterAll"),
                                onClick = {
                                    more = false
                                    flow.pages = ScanPages.filterAll(flow.pages, page.filter)
                                    onToast(resources.getString(R.string.scan_filter_all_done, resources.getString(filterName(page.filter))))
                                },
                            )
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.lumen_scan_edges_action)) },
                                modifier = Modifier.testTag("scanDetectEdges"),
                                onClick = {
                                    more = false
                                    scope.launch {
                                        val result = withContext(previewWorker) { runCatching { ScanImages.boundary(page, false)?.quad() }.getOrNull() }
                                        if (flow.selectedPage != page || flow.draft != null || flow.saveOpen) return@launch
                                        flow.draft = result ?: page.quad
                                        if (result == null) onToast(resources.getString(R.string.lumen_scan_no_edges))
                                    }
                                },
                            )
                        }
                    }
                }
            } else {
                Column(Modifier.weight(1f)) {
                    Text(subtitle, style = MaterialTheme.typography.labelMedium, color = ink.onSurfaceMuted, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.testTag("scanSubtitle"))
                    Text(
                        stringResource(R.string.scan_review_title),
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold,
                        color = ink.onSurface,
                        modifier = Modifier.semantics { heading() },
                    )
                }
                InkButton(stringResource(R.string.scan_add_pages), onAddPages, style = InkButtonStyle.Secondary, enabled = flow.draft == null, icon = painterResource(R.drawable.ic_scan), modifier = Modifier.heightIn(min = 44.dp).testTag("scanAddPages"))
                InkButton(pluralStringResource(R.plurals.scan_save_pages, count, count), onSave, enabled = count > 0 && flow.draft == null, modifier = Modifier.heightIn(min = 44.dp).testTag("scanSaveOpen"))
            }
        }
        if (!lumen) HorizontalDivider(color = ink.outline)
        Row(Modifier.weight(1f)) {
            if (!lumen) PageStrip(flow)
            val frame = if (lumen) Modifier.padding(horizontal = Spacing.s4) else Modifier.background(ink.surfaceSunken).padding(Spacing.s4)
            Box(Modifier.weight(1f).fillMaxHeight().then(frame)) {
                val desk = if (lumen) ink.surfaceSunken else ScanDesk
                Box(Modifier.fillMaxSize().clip(RoundedCornerShape(if (lumen) 28.dp else 18.dp)).background(desk)) {
                    val page = flow.selectedPage
                    val draft = flow.draft
                    if (page != null && draft != null) {
                        CropEditor(page, flow.selected, count, draft, onDraft = { flow.draft = it })
                    } else if (page != null) {
                        PagePreview(page, flow.selected, count)
                    } else if (count == 0) {
                        // The last page was deleted: say so, so Undo can still bring it back (flow 10 bug).
                        org.inkstead.inkdesign.InkEmptyState(
                            title = stringResource(R.string.scan_no_pages),
                            text = stringResource(R.string.scan_no_pages_detail),
                            primaryLabel = stringResource(R.string.scan_add_pages),
                            onPrimary = onAddPages,
                            quietLabel = stringResource(R.string.cancel),
                            onQuiet = onClose,
                            modifier = Modifier.align(Alignment.Center).background(ink.surface, RoundedCornerShape(18.dp)).testTag("scanNoPages"),
                        )
                    }
                    if (toast != null) ScanToast(toast, Modifier.align(Alignment.BottomCenter).padding(bottom = Spacing.s4), toastAction)
                }
            }
        }
        val page = flow.selectedPage
        val draft = flow.draft
        if (page != null && draft != null) {
            val saved = stringResource(R.string.scan_crop_saved, flow.selected + 1)
            val unusable = stringResource(R.string.scan_crop_unusable)
            CropBar(
                onWhole = { flow.draft = ScanQuad.WHOLE },
                onCancel = { flow.draft = null },
                onDone = {
                    if (!CropMath.usable(draft)) {
                        onToast(unusable)
                    } else {
                        flow.update { it.copy(quad = draft) }
                        flow.draft = null
                        onToast(saved)
                    }
                },
            )
        } else if (page != null) {
            if (lumen) {
                org.inkstead.app.lumen.scan.ScanFooter(
                    actions = { ToolBar(flow, page, onRetake, onToast, onUndoToast) },
                    strip = {
                        ScanStrip(flow.pages, flow.selected, flow::move, { flow.selected = it }, onAddPages, onSave) {
                            rememberRendered(it, with(LocalDensity.current) { 76.dp.roundToPx() })
                        }
                    },
                )
            } else ToolBar(flow, page, onRetake, onToast, onUndoToast)
        }
    }
}

/** The pages in a column on the leading side; drag one to move it, or use Move up and Move down. */
@Composable
private fun PageStrip(flow: ScanFlow) {
    val ink = LocalInkColors.current
    val list = rememberLazyListState()
    val pages by rememberUpdatedState(flow.pages)
    val reorder = rememberReorderableLazyListState(list) { from, to ->
        val f = pages.indexOfFirst { it.id == from.key }
        val t = pages.indexOfFirst { it.id == to.key }
        if (f >= 0 && t >= 0) flow.move(f, t)
    }
    LaunchedEffect(flow.selected) { if (flow.selected in flow.pages.indices) list.animateScrollToItem(maxOf(0, flow.selected - 1)) }
    val up = stringResource(R.string.scan_move_up)
    val down = stringResource(R.string.scan_move_down)
    Column(Modifier.width(132.dp).fillMaxHeight().background(ink.surface)) {
        LazyColumn(
            state = list,
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(Spacing.s3),
            contentPadding = PaddingValues(vertical = 14.dp),
            modifier = Modifier.weight(1f).fillMaxWidth().testTag("scanStrip"),
        ) {
            itemsIndexed(flow.pages, key = { _, p -> p.id }) { index, page ->
                ReorderableItem(reorder, key = page.id) { dragging ->
                    val on = index == flow.selected
                    val label = stringResource(R.string.scan_scanned_page, index + 1)
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .longPressDraggableHandle()
                            .clip(RoundedCornerShape(12.dp))
                            .background(if (on) ink.surfaceRaised else Color.Transparent)
                            .clickable { flow.selected = index; flow.draft = null }
                            .semantics(mergeDescendants = true) {
                                contentDescription = label
                                selected = on
                                customActions = buildList {
                                    if (index > 0) add(CustomAccessibilityAction(up) { flow.move(index, index - 1); true })
                                    if (index < pages.lastIndex) add(CustomAccessibilityAction(down) { flow.move(index, index + 1); true })
                                }
                            }
                            .padding(horizontal = Spacing.s3, vertical = Spacing.s2)
                            .testTag("scanStripPage-$index"),
                    ) {
                        val thumb = rememberRendered(page, ScanImages.THUMB_MAX)
                        Box(
                            Modifier
                                .width(76.dp)
                                .aspectRatio(thumbRatio(page))
                                .shadow(if (dragging) 8.dp else 2.dp, RoundedCornerShape(4.dp))
                                .clip(RoundedCornerShape(4.dp))
                                .background(ink.page)
                                .border(if (on) 2.5.dp else 1.dp, if (on) ink.accent else ink.outline, RoundedCornerShape(4.dp)),
                        ) {
                            thumb?.let { Image(it, contentDescription = null, contentScale = ContentScale.Fit, modifier = Modifier.fillMaxSize()) }
                        }
                        Text(
                            "${index + 1}",
                            style = MaterialTheme.typography.labelMedium,
                            fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                            color = if (on) ink.accent else ink.onSurfaceMuted,
                            modifier = Modifier.padding(top = Spacing.s1),
                        )
                    }
                }
            }
        }
        Text(
            stringResource(R.string.scan_drag_to_reorder),
            style = MaterialTheme.typography.labelMedium,
            color = ink.onSurfaceMuted,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth().padding(Spacing.s3),
        )
    }
}

/** The shape of a page in the strip before its picture has loaded. */
private fun thumbRatio(page: ScanPage): Float {
    val (w, h) = CropMath.outputSize(page.quad, page.photoWidth, page.photoHeight, page.rotation)
    return (w.toFloat() / h).coerceIn(0.4f, 2.5f)
}

/** The page on the desk, as it will be saved, with "Page 2 of 4 · Whole photo" over it. */
@Composable
private fun PagePreview(page: ScanPage, index: Int, count: Int) {
    if (lumenScan()) {
        BoxWithConstraints(Modifier.fillMaxSize().padding(16.dp), contentAlignment = Alignment.Center) {
            val (w, h) = CropMath.outputSize(page.quad, page.photoWidth, page.photoHeight, page.rotation)
            val config = LocalConfiguration.current
            val density = LocalDensity.current
            val limit = when {
                config.smallestScreenWidthDp < 600 -> 414.dp
                config.screenWidthDp > config.screenHeightDp -> 442.dp
                else -> 635.dp
            }
            val scale = minOf(constraints.maxWidth.toFloat() / w, constraints.maxHeight.toFloat() / h,
                with(density) { limit.toPx() } / maxOf(w, h))
            val side = (maxOf(w, h) * scale).roundToInt().coerceIn(1, ScanImages.PREVIEW_MAX)
            val label = stringResource(R.string.scan_scanned_page, index + 1)
            rememberRendered(page, side)?.let {
                Image(it, label, contentScale = ContentScale.Fit,
                    modifier = Modifier.size(with(density) { (w * scale).toDp() }, with(density) { (h * scale).toDp() })
                        .shadow(8.dp).testTag("scanPagePreview"))
            }
        }
        return
    }
    val image = rememberRendered(page, ScanImages.PREVIEW_MAX)
    val state = stringResource(if (page.quad.isWhole) R.string.scan_crop_whole_state else R.string.scan_crop_hand_state)
    val label = stringResource(R.string.scan_scanned_page, index + 1)
    val margin = Spacing.s8
    Box(Modifier.fillMaxSize().padding(start = margin, end = margin, top = 64.dp, bottom = margin), contentAlignment = Alignment.Center) {
        image?.let {
            Image(
                it,
                contentDescription = label,
                contentScale = ContentScale.Fit,
                modifier = Modifier.fillMaxSize().testTag("scanPagePreview"),
            )
        }
    }
    Box(Modifier.fillMaxWidth().padding(top = Spacing.s4), contentAlignment = Alignment.TopCenter) {
        Pill(stringResource(R.string.scan_page_pill, index + 1, count, state), Modifier.testTag("scanPill"))
    }
}

@Composable
internal fun Pill(text: String, modifier: Modifier = Modifier) {
    Text(
        text,
        style = MaterialTheme.typography.labelLarge,
        color = ScanDark.onSurface,
        modifier = modifier
            .clip(RoundedCornerShape(999.dp))
            .background(ScanDark.surfaceRaised)
            .padding(horizontal = 14.dp, vertical = 7.dp),
    )
}

@Composable
internal fun ScanToast(text: String, modifier: Modifier = Modifier, action: Pair<String, () -> Unit>? = null) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = modifier
            .widthIn(max = 520.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(ScanDark.surfaceRaised)
            .padding(start = Spacing.s4, end = if (action != null) Spacing.s1 else Spacing.s4)
            .heightIn(min = 48.dp)
            .testTag("scanToast"),
    ) {
        Text(
            text,
            style = MaterialTheme.typography.bodyMedium,
            color = ScanDark.onSurface,
            // Read when it appears (a polite live region), as a snackbar is.
            modifier = Modifier.weight(1f, fill = false).padding(vertical = Spacing.s3).semantics { liveRegion = LiveRegionMode.Polite },
        )
        if (action != null) {
            Text(
                action.first,
                style = MaterialTheme.typography.labelLarge,
                fontWeight = FontWeight.SemiBold,
                color = ScanDark.accent,
                modifier = Modifier
                    .padding(start = Spacing.s2)
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button, onClick = action.second)
                    .heightIn(min = 48.dp)
                    .wrapContentHeight()
                    .padding(horizontal = Spacing.s3)
                    .testTag("scanToastAction"),
            )
        }
    }
}

/**
 * The crop editor: the whole photo with the four corners. Each corner drags on its own; "Whole
 * photo" in the bar under it is the way without dragging.
 */
@Composable
private fun CropEditor(page: ScanPage, index: Int, count: Int, draft: ScanQuad, onDraft: (ScanQuad) -> Unit) {
    val ink = LocalInkColors.current
    val lumen = lumenScan()
    val current by rememberUpdatedState(draft)
    val names = listOf(R.string.scan_corner_top_start, R.string.scan_corner_top_end, R.string.scan_corner_bottom_end, R.string.scan_corner_bottom_start).map { stringResource(it) }
    Box(Modifier.fillMaxWidth().padding(top = Spacing.s4), contentAlignment = Alignment.TopCenter) {
        Pill(stringResource(R.string.scan_crop_hint, index + 1, count), Modifier.testTag("scanCropHint"))
    }
    BoxWithConstraints(Modifier.fillMaxSize().padding(start = Spacing.s8, end = Spacing.s8, top = 64.dp, bottom = Spacing.s8).testTag("scanCropEditor")) {
        val density = LocalDensity.current
        val boxW = constraints.maxWidth.toFloat()
        val boxH = constraints.maxHeight.toFloat()
        val pw = page.photoWidth.toFloat()
        val ph = page.photoHeight.toFloat()
        val k = minOf(boxW / pw, boxH / ph)
        val w = pw * k
        val h = ph * k
        val side = if (lumen) maxOf(w, h).roundToInt().coerceIn(1, ScanImages.PREVIEW_MAX) else ScanImages.PREVIEW_MAX
        val photo = rememberPreview(page, side, original = true)
        val left = (boxW - w) / 2
        val top = (boxH - h) / 2
        Box(Modifier.matchParentSize(), contentAlignment = AbsoluteAlignment.TopLeft) {
            photo?.let {
                Image(
                    it,
                    contentDescription = null,
                    contentScale = ContentScale.FillBounds,
                    modifier = Modifier
                        .absoluteOffset { IntOffset(left.roundToInt(), top.roundToInt()) }
                        .size(with(density) { w.toDp() }, with(density) { h.toDp() }).testTag("scanCropPhoto"),
                )
            }
            Canvas(Modifier.matchParentSize()) {
                val pts = draft.corners.map { Offset(left + it.x * w, top + it.y * h) }
                val edge = Path().apply {
                    moveTo(pts[0].x, pts[0].y)
                    pts.drop(1).forEach { lineTo(it.x, it.y) }
                    close()
                }
                // Outside the crop the photo is dimmed.
                clipPath(edge, ClipOp.Difference) {
                    drawRect(ScanDark.scrim, Offset(left, top), androidx.compose.ui.geometry.Size(w, h))
                }
                if (lumen) drawPath(edge, ink.accentFill, style = Stroke(width = 2.dp.toPx()))
                else drawPath(edge, CropHandlesTokens.handleFill(ScanDark), style = Stroke(width = 3.dp.toPx()))
                if (!lumen) drawPath(edge, CropHandlesTokens.edge(ScanDark), style = Stroke(width = 1.5.dp.toPx()))
            }
            val handle = if (lumen) 48.dp else 44.dp
            val half = with(density) { handle.toPx() / 2 }
            // Flow 10 bug (crop-handles.json): TalkBack moves a corner with actions, no dragging needed.
            val moveWords = listOf(R.string.scan_move_up, R.string.scan_move_down, R.string.scan_move_left, R.string.scan_move_right).map { stringResource(it) }
            val steps = listOf(0f to -0.02f, 0f to 0.02f, -0.02f to 0f, 0.02f to 0f)
            draft.corners.forEachIndexed { i, c ->
                Box(
                    contentAlignment = Alignment.Center,
                    modifier = Modifier
                        .absoluteOffset { IntOffset((left + c.x * w - half).roundToInt(), (top + c.y * h - half).roundToInt()) }
                        .size(handle)
                        .semantics {
                            contentDescription = names[i]
                            role = Role.Button
                            customActions = moveWords.mapIndexed { k, word ->
                                CustomAccessibilityAction(word) {
                                    val p = current.corners[i]
                                    val (dx, dy) = steps[k]
                                    onDraft(current.move(i, (p.x + dx).coerceIn(0f, 1f), (p.y + dy).coerceIn(0f, 1f)))
                                    true
                                }
                            }
                        }
                        .pointerInput(i, w, h) {
                            detectDragGestures { change, delta ->
                                change.consume()
                                val p = current.corners[i]
                                onDraft(current.move(i, p.x + delta.x / w, p.y + delta.y / h))
                            }
                        }
                        .testTag("scanCorner-$i"),
                ) {
                    Box(Modifier.size(22.dp).shadow(3.dp, CircleShape).clip(CircleShape).background(CropHandlesTokens.handleFill(ScanDark)).border(if (lumen) 3.dp else 2.dp, if (lumen) ink.accentFill else CropHandlesTokens.handle(ScanDark), CircleShape))
                }
            }
        }
    }
}

@Composable
private fun CropBar(onWhole: () -> Unit, onCancel: () -> Unit, onDone: () -> Unit) {
    val ink = LocalInkColors.current
    val lumen = lumenScan()
    val bar = if (lumen) Modifier.horizontalScroll(rememberScrollState()).padding(Spacing.s2)
    else Modifier.padding(horizontal = Spacing.s6, vertical = Spacing.s3)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (lumen) Spacing.s1 else Spacing.s3, Alignment.CenterHorizontally),
        modifier = Modifier.fillMaxWidth().background(ink.surface).then(bar).testTag("scanCropBar"),
    ) {
        InkButton(stringResource(R.string.scan_whole_photo), onWhole, style = InkButtonStyle.Secondary, modifier = Modifier.heightIn(min = if (lumen) 48.dp else 44.dp).testTag("scanCropWhole"))
        Spacer(Modifier.weight(1f))
        InkButton(stringResource(R.string.scan_crop_cancel), onCancel, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = if (lumen) 48.dp else 44.dp).testTag("scanCropCancel"))
        InkButton(stringResource(R.string.scan_crop_done), onDone, modifier = Modifier.heightIn(min = if (lumen) 48.dp else 44.dp).testTag("scanCropDone"))
    }
}

private fun deletePage(flow: ScanFlow, resources: android.content.res.Resources, toast: (String, () -> Unit) -> Unit) {
    val message = if (flow.pages.size == 1) resources.getString(R.string.scan_last_deleted)
        else resources.getString(R.string.scan_page_deleted, flow.selected + 1)
    flow.delete()
    toast(message) { flow.undoDelete() }
}

private fun filterName(filter: ScanFilter) = when (filter) {
    ScanFilter.Original -> R.string.scan_filter_original
    ScanFilter.Colour -> R.string.lumen_scan_colour
    ScanFilter.Greyscale -> R.string.scan_filter_grey
    ScanFilter.BlackAndWhite -> R.string.scan_filter_bw
}

/** Crop, Rotate, the three filters with "Use for all pages", Retake and Delete (Review A1). */
@Composable
private fun ToolBar(flow: ScanFlow, page: ScanPage, onRetake: () -> Unit, onToast: (String) -> Unit, onUndoToast: (String, () -> Unit) -> Unit) {
    val ink = LocalInkColors.current
    val names = ScanFilter.entries.associateWith { stringResource(filterName(it)) }
    val allDone = stringResource(R.string.scan_filter_all_done, names.getValue(page.filter))
    val resources = androidx.compose.ui.platform.LocalResources.current
    val delete = { deletePage(flow, resources, onUndoToast) }
    val applyAll = {
        flow.pages = ScanPages.filterAll(flow.pages, page.filter)
        onToast(allDone)
    }
    if (lumenScan()) {
        ScanActions(
            page.filter, names, onPick = { filter -> flow.update { it.copy(filter = filter) } },
            onCrop = { flow.draft = page.quad }, onRotate = { flow.update { it.rotatedLeft() } },
            onRetake = onRetake, onDelete = delete,
        )
        return
    }
    Box(Modifier.fillMaxWidth().background(ink.surfaceSunken).padding(bottom = Spacing.s3), contentAlignment = Alignment.Center) {
        Surface(
            color = ink.surfaceRaised,
            shape = RoundedCornerShape(18.dp),
            border = BorderStroke(1.dp, ink.outline),
            shadowElevation = 2.dp,
            modifier = Modifier.testTag("scanTools"),
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
                modifier = Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = Spacing.s2, vertical = Spacing.s1),
            ) {
                ToolButton(R.drawable.ic_crop, R.string.scan_crop, "scanCrop") { flow.draft = page.quad }
                ToolButton(R.drawable.ic_rotate, R.string.scan_rotate, "scanRotate") { flow.update { it.rotatedLeft() } }
                Divider()
                Row(
                    Modifier.clip(RoundedCornerShape(12.dp)).background(ink.surfaceSunken).padding(3.dp).selectableGroup(),
                ) {
                    ScanFilter.entries.filterNot { it == ScanFilter.Colour }.forEach { f ->
                        val on = page.filter == f
                        Text(
                            names.getValue(f),
                            style = MaterialTheme.typography.labelLarge,
                            fontWeight = if (on) FontWeight.SemiBold else FontWeight.Medium,
                            color = if (on) ink.accent else ink.onSurface,
                            maxLines = 1,
                            modifier = Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (on) ink.surfaceRaised else ink.surfaceSunken)
                                .clickable { flow.update { it.copy(filter = f) } }
                                .semantics { role = Role.RadioButton; selected = on }
                                .heightIn(min = 40.dp)
                                .padding(horizontal = Spacing.s3, vertical = 10.dp)
                                .testTag("scanFilter-${f.name}"),
                        )
                    }
                }
                InkButton(stringResource(R.string.scan_use_for_all), applyAll, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = 44.dp).testTag("scanFilterAll"))
                Divider()
                ToolButton(R.drawable.ic_camera, R.string.scan_retake, "scanRetake", onClick = onRetake)
                ToolButton(R.drawable.ic_trash, R.string.scan_delete, "scanDelete", tint = ink.danger, onClick = delete)
            }
        }
    }
}

@Composable
private fun Divider() {
    Box(Modifier.padding(horizontal = Spacing.s1).width(1.dp).height(32.dp).background(LocalInkColors.current.outline))
}

/** An icon with its name under it, as in the prototype's bars. */
@Composable
internal fun ToolButton(icon: Int, label: Int, tag: String, pressed: Boolean = false, tint: Color? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val color = tint ?: if (pressed) ink.accent else ink.onSurface
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .background(if (pressed) ink.accentContainer else Color.Transparent)
            .clickable(role = Role.Button, onClick = onClick)
            .widthIn(min = 56.dp)
            .heightIn(min = 52.dp)
            .padding(horizontal = Spacing.s2, vertical = 6.dp)
            .testTag(tag),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = color, modifier = Modifier.size(20.dp))
        Text(stringResource(label), style = MaterialTheme.typography.labelMedium, color = color, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}
