// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EraseFilter
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.LineStyle
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.StubCanvasGeometry

/** What the lasso bar's actions need from the screen besides the canvas. */
class SelectionActions(
    val onDelete: () -> Unit,
    val onDone: () -> Unit,
    val onCopy: () -> Unit,
    val onCut: () -> Unit,
    val onCopyMermaid: () -> Unit,
    val onLink: () -> Unit,
    val onMakeSticker: () -> Unit,
    val onEditText: (() -> Unit)?,
    /** Opens the crop sheet for an image (PAG-17). */
    val onCrop: ((String) -> Unit)? = null,
    /** "Math" on selected strokes (AUD-18); null without the M5 core. */
    val onMath: (() -> Unit)? = null,
    /** Edit formula or Edit graph, with its label, when one such object is selected. */
    val editMath: Pair<Int, () -> Unit>? = null,
    /** "Make flashcard" from the lasso (LRN-06); null without the study core. */
    val onFlashcard: (() -> Unit)? = null,
    /** "Occlusion card" from the lasso (LRN-07). */
    val onOcclusion: (() -> Unit)? = null,
)

/**
 * The lasso bar (PEN-13, PEN-24, PAG-19): count, copy, delete and a More menu with arrange,
 * group, lock, layers, pages, alignment, tidying and links.
 */
@Composable
fun CanvasSelectionBar(
    canvas: CanvasController,
    state: CanvasState,
    count: Int,
    lockedSkipped: Int,
    pages: List<PageSummary>,
    currentPage: Int,
    actions: SelectionActions,
) {
    val ink = LocalInkColors.current
    var menu by remember { mutableStateOf<String?>(null) }
    CvCard(modifier = Modifier.testTag("selectionBar")) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s1),
            modifier = Modifier
                .padding(horizontal = 10.dp, vertical = 6.dp)
                .horizontalScroll(rememberScrollState()),
        ) {
            Column(Modifier.padding(horizontal = Spacing.s2)) {
                Text(stringResource(R.string.selection_count, count), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                if (lockedSkipped > 0) {
                    Text(stringResource(R.string.cv_locked_skipped, lockedSkipped), style = MaterialTheme.typography.labelSmall, color = ink.onSurfaceMuted)
                }
            }
            BarIcon(R.drawable.ic_copy, R.string.cv_copy, actions.onCopy)
            BarIcon(R.drawable.ic_scissors, R.string.cv_cut, actions.onCut)
            BarIcon(R.drawable.ic_duplicate, R.string.cv_duplicate) { canvas.duplicate() }
            actions.onEditText?.let { BarIcon(R.drawable.ic_text, R.string.cv_edit_text, it) }
            actions.editMath?.let { (label, edit) -> BarIcon(R.drawable.ic_text, label, edit) }
            Box {
                BarIcon(R.drawable.ic_cv_arrange, R.string.cv_arrange) { menu = "arrange" }
                InkDropdownMenu(expanded = menu == "arrange", onDismissRequest = { menu = null }) {
                    Item(R.string.cv_bring_front) { menu = null; canvas.reorder("front") }
                    Item(R.string.cv_bring_forward) { menu = null; canvas.reorder("forward") }
                    Item(R.string.cv_send_backward) { menu = null; canvas.reorder("backward") }
                    Item(R.string.cv_send_back) { menu = null; canvas.reorder("back") }
                    HorizontalDivider()
                    Item(R.string.cv_align_left) { menu = null; canvas.align("left") }
                    Item(R.string.cv_align_center) { menu = null; canvas.align("center") }
                    Item(R.string.cv_align_right) { menu = null; canvas.align("right") }
                    Item(R.string.cv_align_top) { menu = null; canvas.align("top") }
                    Item(R.string.cv_align_middle) { menu = null; canvas.align("middle") }
                    Item(R.string.cv_align_bottom) { menu = null; canvas.align("bottom") }
                    Item(R.string.cv_distribute_h) { menu = null; canvas.distribute("horizontal") }
                    Item(R.string.cv_distribute_v) { menu = null; canvas.distribute("vertical") }
                }
            }
            Box {
                BarIcon(R.drawable.ic_more, R.string.more) { menu = "more" }
                InkDropdownMenu(expanded = menu == "more", onDismissRequest = { menu = null }) {
                    canvas.selectedImage()?.let { image ->
                        actions.onCrop?.let { crop -> Item(R.string.cv_crop) { menu = null; crop(image.id) } }
                        Item(R.string.cv_rotate_90) { menu = null; canvas.rotateSelection(90f) }
                        Item(R.string.cv_flip_h) { menu = null; canvas.flipImage(image.id, horizontal = true) }
                        Item(R.string.cv_flip_v) { menu = null; canvas.flipImage(image.id, horizontal = false) }
                        HorizontalDivider()
                    }
                    Item(R.string.cv_group) { menu = null; canvas.group() }
                    Item(R.string.cv_ungroup) { menu = null; canvas.ungroup() }
                    Item(R.string.cv_lock) { menu = null; canvas.setLocked(true) }
                    Item(R.string.cv_straighten) { menu = null; canvas.straighten() }
                    Item(R.string.cv_convert_shapes) { menu = null; canvas.convertToShapes() }
                    actions.onMath?.let { math -> Item(R.string.math_math) { menu = null; math() } }
                    actions.onFlashcard?.let { make -> Item(R.string.study_make_flashcard) { menu = null; make() } }
                    actions.onOcclusion?.let { make -> Item(R.string.study_occlusion_card) { menu = null; make() } }
                    Item(R.string.cv_reflow) { menu = null; canvas.reflow(canvas.editor.state.currentPage.width * 0.8f) }
                    Item(R.string.cv_restyle) { menu = null; canvas.startRestyle() }
                    if (canvas.canRestoreOriginal) Item(R.string.cv_restore_original) { menu = null; canvas.restoreOriginal() }
                    Item(R.string.cv_measure) { menu = null; canvas.measureSelection() }
                    Item(R.string.cv_add_link) { menu = null; actions.onLink() }
                    Item(R.string.cv_copy_mermaid) { menu = null; actions.onCopyMermaid() }
                    Item(R.string.cv_make_sticker) { menu = null; actions.onMakeSticker() }
                    if (state.layers.count { !it.isDeleted } > 1) Item(R.string.cv_move_to_layer) { menu = "layer" }
                    if (pages.size > 1) Item(R.string.cv_move_to_page) { menu = "page" }
                }
                InkDropdownMenu(expanded = menu == "layer", onDismissRequest = { menu = null }) {
                    state.layers.filter { !it.isDeleted }.sortedByDescending { it.order }.forEach { l ->
                        DropdownMenuItem(text = { Text(l.name) }, onClick = { menu = null; canvas.moveToLayer(l.id) })
                    }
                }
                InkDropdownMenu(expanded = menu == "page", onDismissRequest = { menu = null }) {
                    pages.forEachIndexed { i, p ->
                        if (i != currentPage) DropdownMenuItem(text = { Text(stringResource(R.string.cv_page_n, i + 1)) }, onClick = { menu = null; canvas.moveToPage(p.id) })
                    }
                }
            }
            BarIcon(R.drawable.ic_trash, R.string.delete, actions.onDelete)
            TextButton(onClick = actions.onDone) { Text(stringResource(R.string.done), color = ink.accent) }
        }
    }
}

@Composable
private fun Item(label: Int, onClick: () -> Unit) {
    DropdownMenuItem(text = { Text(stringResource(label)) }, onClick = onClick)
}

@Composable
fun BarIcon(icon: Int, label: Int, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    IconButton(onClick = onClick) {
        Icon(painterResource(icon), contentDescription = stringResource(label), tint = ink.onSurface)
    }
}

/** Strings for the shape kinds of the panel (PEN-19). */
fun shapeLabel(kind: String): Int = when (kind) {
    "auto" -> R.string.cv_shape_auto
    "connector" -> R.string.cv_shape_connector
    "line" -> R.string.cv_shape_line
    "arrow" -> R.string.cv_shape_arrow
    "doubleArrow" -> R.string.cv_shape_double_arrow
    "curvedArrow" -> R.string.cv_shape_curved_arrow
    "rectangle" -> R.string.cv_shape_rectangle
    "roundedRectangle" -> R.string.cv_shape_rounded_rectangle
    "square" -> R.string.cv_shape_square
    "circle" -> R.string.cv_shape_circle
    "ellipse" -> R.string.cv_shape_ellipse
    "triangle" -> R.string.cv_shape_triangle
    "rightTriangle" -> R.string.cv_shape_right_triangle
    "diamond" -> R.string.cv_shape_diamond
    "parallelogram" -> R.string.cv_shape_parallelogram
    "trapezoid" -> R.string.cv_shape_trapezoid
    "pentagon" -> R.string.cv_shape_pentagon
    "hexagon" -> R.string.cv_shape_hexagon
    "octagon" -> R.string.cv_shape_octagon
    "star" -> R.string.cv_shape_star
    "heart" -> R.string.cv_shape_heart
    "cloud" -> R.string.cv_shape_cloud
    "speechBubble" -> R.string.cv_shape_speech_bubble
    "cylinder" -> R.string.cv_shape_cylinder
    "cube" -> R.string.cv_shape_cube
    else -> R.string.cv_shape_axes
}

/**
 * The shape panel (PEN-19): automatic, connector and the 24 shapes, each drawn from the same
 * geometry the core uses, then fill, line style and arrow heads.
 */
@Composable
fun ShapePanel(canvas: CanvasController, state: CanvasState, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val kinds = listOf("auto", "connector") + StubCanvasGeometry.panelKinds
    CvCard(modifier = Modifier.widthIn(max = 560.dp).testTag("shapePanel"), radius = 22.dp) {
        Column(Modifier.padding(Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.cv_shapes), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
                IconButton(onClick = onClose) { Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close)) }
            }
            LazyVerticalGrid(columns = GridCells.Adaptive(52.dp), modifier = Modifier.heightIn(max = 240.dp)) {
                items(kinds) { kind ->
                    val on = state.shapeKind == kind
                    val label = stringResource(shapeLabel(kind))
                    Box(
                        contentAlignment = Alignment.Center,
                        modifier = Modifier
                            .padding(3.dp)
                            .size(46.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .then(if (on) Modifier.semantics { selected = true } else Modifier)
                            .background(if (on) ink.accentContainer else ink.surface)
                            .clickable { canvas.setShapeKind(kind) }
                            .semantics { role = Role.Button; contentDescription = label },
                    ) {
                        ShapeGlyph(kind, if (on) ink.onAccentContainer else ink.onSurface)
                    }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s1), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.horizontalScroll(rememberScrollState())) {
                Text(stringResource(R.string.cv_fill), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                CvSwatch(null, state.shapeFill == null, stringResource(R.string.cv_no_fill)) { canvas.setShapeFill(null) }
                for (c in FILL_COLORS) {
                    CvSwatch(InkColor.toArgb(c), state.shapeFill == c, c) { canvas.setShapeFill(c) }
                }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                CvChip(stringResource(R.string.cv_line_solid), state.lineStyle == LineStyle.Solid, { canvas.setLineStyle(LineStyle.Solid) })
                CvChip(stringResource(R.string.cv_line_dashed), state.lineStyle == LineStyle.Dashed, { canvas.setLineStyle(LineStyle.Dashed) })
                CvChip(stringResource(R.string.cv_line_dotted), state.lineStyle == LineStyle.Dotted, { canvas.setLineStyle(LineStyle.Dotted) })
                CvChip(stringResource(R.string.cv_heads_none), state.heads == "none", { canvas.setHeads("none") })
                CvChip(stringResource(R.string.cv_heads_end), state.heads == "end", { canvas.setHeads("end") })
                CvChip(stringResource(R.string.cv_heads_both), state.heads == "both", { canvas.setHeads("both") })
            }
        }
    }
}

private val FILL_COLORS = listOf("#FFE14D66", "#7FD1AE66", "#8EC5FF66", "#F7A1C466", "#D9DEE0FF", "#1A1A1A1F")

@Composable
private fun ShapeGlyph(kind: String, color: Color) {
    Canvas(Modifier.size(30.dp)) {
        val w = size.width
        val h = size.height
        val stroke = Stroke(width = 1.6.dp.toPx())
        when (kind) {
            "auto" -> {
                val p = Path().apply { moveTo(w * 0.1f, h * 0.7f); cubicTo(w * 0.3f, h * 0.1f, w * 0.6f, h * 0.9f, w * 0.9f, h * 0.3f) }
                drawPath(p, color, style = stroke)
            }
            "connector" -> {
                drawRect(color, Offset(0f, h * 0.35f), androidx.compose.ui.geometry.Size(w * 0.3f, h * 0.3f), style = stroke)
                drawRect(color, Offset(w * 0.7f, h * 0.35f), androidx.compose.ui.geometry.Size(w * 0.3f, h * 0.3f), style = stroke)
                drawLine(color, Offset(w * 0.3f, h * 0.5f), Offset(w * 0.7f, h * 0.5f), strokeWidth = stroke.width)
            }
            else -> {
                val fit = StubCanvasGeometry.panelShape(kind, InkRect(2f, 2f, w - 4f, h - 4f))
                val o = fit.outline
                if (o.size >= 4) {
                    val p = Path().apply {
                        moveTo(o[0], o[1])
                        var i = 2
                        while (i + 1 < o.size) { lineTo(o[i], o[i + 1]); i += 2 }
                    }
                    drawPath(p, color, style = stroke)
                }
            }
        }
    }
}

/** The eraser's filter (PEN-11): what it may take, and "erase all of this kind". */
@Composable
fun EraserFilterBar(canvas: CanvasController, state: CanvasState, onEraseAll: (EraseFilter, Int) -> Unit) {
    val f = state.prefs.eraseFilter
    CvCard(modifier = Modifier.testTag("eraserFilter")) {
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            verticalAlignment = Alignment.CenterVertically,
            modifier = Modifier.padding(horizontal = Spacing.s3, vertical = Spacing.s2).horizontalScroll(rememberScrollState()),
        ) {
            Text(stringResource(R.string.cv_erase_only), style = MaterialTheme.typography.labelLarge, color = LocalInkColors.current.onSurfaceMuted)
            CvChip(stringResource(R.string.cv_erase_everything), !f.isActive, { canvas.setEraseFilter(EraseFilter.None) })
            CvChip(stringResource(R.string.cv_erase_ink), f.ink, { canvas.setEraseFilter(f.copy(ink = !f.ink)) })
            CvChip(stringResource(R.string.cv_erase_highlights), f.highlights, { canvas.setEraseFilter(f.copy(highlights = !f.highlights)) })
            CvChip(stringResource(R.string.cv_erase_shapes), f.shapes, { canvas.setEraseFilter(f.copy(shapes = !f.shapes)) })
            CvChip(stringResource(R.string.cv_erase_tape), f.tape, { canvas.setEraseFilter(f.copy(tape = !f.tape)) })
            if (f.isActive) {
                TextButton(onClick = { onEraseAll(f, canvas.countMatching(f)) }) { Text(stringResource(R.string.cv_erase_all_kind)) }
            }
        }
    }
}

/** Restyle with its preview slider (PEN-27 step 3). */
@Composable
fun RestyleBar(canvas: CanvasController, amount: Float) {
    val ink = LocalInkColors.current
    CvCard(modifier = Modifier.widthIn(max = 480.dp).testTag("restyleBar")) {
        Column(Modifier.padding(Spacing.s3)) {
            Text(stringResource(R.string.cv_restyle_title), style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
            Slider(value = amount, onValueChange = { canvas.previewRestyle(it) }, valueRange = 0f..1f, modifier = Modifier.fillMaxWidth())
            Row(horizontalArrangement = Arrangement.End, modifier = Modifier.fillMaxWidth()) {
                TextButton(onClick = { canvas.cancelRestyle() }) { Text(stringResource(R.string.cancel)) }
                TextButton(onClick = { canvas.applyRestyle() }) { Text(stringResource(R.string.cv_apply)) }
            }
        }
    }
}

/** Tape settings while the tape tool is active (PEN-22). */
@Composable
fun TapeBar(canvas: CanvasController, state: CanvasState) {
    val p = state.prefs
    CvCard(modifier = Modifier.testTag("tapeBar")) {
        Column(Modifier.padding(horizontal = Spacing.s3, vertical = Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s1)) {
            Row(horizontalArrangement = Arrangement.spacedBy(2.dp), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                for (c in PenDefaults.tapePalette) CvSwatch(InkColor.toArgb(c), c == p.tapeColor, c) { canvas.setPrefs(p.copy(tapeColor = c)) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                for (pattern in PenDefaults.tapePatterns) {
                    CvChip(stringResource(tapePatternLabel(pattern)), pattern == p.tapePattern, { canvas.setPrefs(p.copy(tapePattern = pattern)) })
                }
                TextButton(onClick = { if (state.openTape.isEmpty()) canvas.openAllTape() else canvas.closeAllTape() }) {
                    Text(stringResource(if (state.openTape.isEmpty()) R.string.cv_tape_open_all else R.string.cv_tape_close_all))
                }
            }
        }
    }
}

fun tapePatternLabel(pattern: String): Int = when (pattern) {
    "stripes", "diagonal" -> R.string.cv_tape_stripes
    "dots" -> R.string.cv_tape_dots
    "grid" -> R.string.cv_tape_grid
    "checks" -> R.string.cv_tape_checks
    "washi" -> R.string.cv_tape_washi
    else -> R.string.cv_tape_solid
}

/** Read mode (PAG-20): a single way back, out of the way of the page. */
@Composable
fun ReadModePill(onExit: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    CvCard(modifier = modifier.testTag("readModePill"), radius = 999.dp) {
        TextButton(onClick = onExit) {
            Icon(painterResource(R.drawable.ic_cv_read), contentDescription = null, tint = ink.onSurface)
            Text(stringResource(R.string.cv_exit_read_mode), color = ink.onSurface, modifier = Modifier.padding(start = Spacing.s2))
        }
    }
}

/** The text for a canvas notice, or null when it needs none. */
fun noticeText(context: Context, notice: CanvasNotice, count: Int): String = when (notice) {
    CanvasNotice.Copied -> context.getString(R.string.cv_notice_copied)
    CanvasNotice.Pasted -> context.getString(R.string.cv_notice_pasted)
    CanvasNotice.Erased -> context.resources.getQuantityString(R.plurals.cv_notice_erased, count, count)
    CanvasNotice.NothingToErase -> context.getString(R.string.cv_notice_nothing_to_erase)
    CanvasNotice.LayerLocked -> context.getString(R.string.cv_notice_layer_locked)
    CanvasNotice.PageLocked -> context.getString(R.string.cv_notice_page_locked)
    CanvasNotice.MovedToPage -> context.getString(R.string.cv_notice_moved_to_page)
    CanvasNotice.Grouped -> context.getString(R.string.cv_notice_grouped)
    CanvasNotice.Locked -> context.getString(R.string.cv_notice_locked)
    CanvasNotice.Unlocked -> context.getString(R.string.cv_notice_unlocked)
    CanvasNotice.Restyled -> context.getString(R.string.cv_notice_restyled)
    CanvasNotice.Restored -> context.getString(R.string.cv_notice_restored)
    CanvasNotice.SpaceInserted -> context.getString(R.string.cv_notice_space_inserted)
    CanvasNotice.Exported -> context.getString(R.string.cv_notice_exported)
    CanvasNotice.Scribbled -> context.getString(R.string.cv_notice_scribbled)
    CanvasNotice.ShapesConverted -> context.resources.getQuantityString(R.plurals.cv_notice_shapes_converted, count, count)
    CanvasNotice.NoShape -> context.getString(R.string.cv_notice_no_shape)
}
