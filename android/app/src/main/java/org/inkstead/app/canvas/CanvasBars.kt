// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import kotlin.math.roundToInt
import org.inkstead.inkdesign.InkSlider
import android.content.Context
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.GridItemSpan
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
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
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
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
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import org.inkstead.inkdesign.InkIconButton

/** What the lasso bar's actions need from the screen besides the canvas. */
class SelectionActions(
    val onDelete: () -> Unit,
    val onDone: () -> Unit,
    val onCopy: () -> Unit,
    val onCut: () -> Unit,
    val onCopyMermaid: () -> Unit,
    val onLink: () -> Unit,
    val onMakeSticker: (() -> Unit)?,
    val onEditText: (() -> Unit)?,
    /** Opens the crop sheet for an image (PAG-17). */
    val onCrop: ((String) -> Unit)? = null,
    /** "Math" on selected strokes (AUD-18); null without the M5 core. */
    val onMath: (() -> Unit)? = null,
    /** Edit formula or Edit graph, with its label, when one such object is selected. */
    val editMath: Pair<Int, () -> Unit>? = null,
    /** "Back to handwriting" for one selected formula whose strokes are still on the page (Formula T6). */
    val backToInk: (() -> Unit)? = null,
    /** "Make flashcard" from the lasso (LRN-06); null without the study core. */
    val onFlashcard: (() -> Unit)? = null,
    /** "Occlusion card" from the lasso (LRN-07). */
    val onOcclusion: (() -> Unit)? = null,
    /** "Share as image" (flow 2, Lasso A2): the selected ink as a picture to the share sheet. */
    val onShareImage: (() -> Unit)? = null,
    /** "Ask" about the selection (AUD-24, `f14_lasso_ask`); null while AI or "Ask about a selection" is off. */
    val onAsk: (() -> Unit)? = null,
    /** Ask's card is open: the action is drawn on. */
    val askOn: Boolean = false,
    /**
     * Look up, Translate and Search the web on the selected handwriting (UI-28, f3-m12), read on the device first;
     * null without strokes.
     */
    val onSelectionTool: ((org.inkstead.app.selection.SelectionTool) -> Unit)? = null,
    /** "Convert to text" (flow 5 `5:to-text`): Replace with text box or Insert into note; null without strokes. */
    val onConvertToText: (() -> Unit)? = null,
)

/**
 * The selection bar above the tray (flow 2, Lasso A3 and A2; PEN-13, PEN-24, PAG-19): freeform or
 * rectangle, then Cut, Copy, Duplicate, Color, Delete and More, each an icon over its name. More
 * opens the rest as a two-column menu above the bar. The count sits over the bar as a dark tag.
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
    /** The bar's corners: 20 dp; the Lumen notebook (LumenArea.Notebook) rounds it to 26. */
    radius: androidx.compose.ui.unit.Dp = 20.dp,
) {
    val ink = LocalInkColors.current
    val context = androidx.compose.ui.platform.LocalContext.current
    var menu by remember { mutableStateOf<String?>(null) }
    var more by remember { mutableStateOf(false) }
    val doneLabel = stringResource(R.string.done)
    val countText = stringResource(R.string.selection_count, count) +
        (if (lockedSkipped > 0) ", " + stringResource(R.string.cv_locked_skipped, lockedSkipped) else "")
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        // The count is a tag over the selection itself (the screen draws it); More opens above the bar.
        // On a phone More is a bottom sheet (flow 2, the phone's "Selection" sheet): above the bar a phone has no room,
        // and the grid there got no rows at all (FormulaToolTest's Back to handwriting).
        val phoneMore = org.inkstead.app.ui.currentWidthClass().isCompact
        if (more && phoneMore) {
            SelectionMoreSheet(onDismiss = { more = false }) {
                MoreActions(canvas, state, pages, currentPage, actions, onClose = { more = false })
            }
        } else if (more) {
            MoreActions(canvas, state, pages, currentPage, actions, onClose = { more = false })
        }
        CvCard(
            radius = radius,
            modifier = Modifier
                .testTag("selectionBar")
                .semantics {
                    // TalkBack still hears the count on the bar; the tag over the selection is for the eye.
                    stateDescription = countText
                    customActions = listOf(androidx.compose.ui.semantics.CustomAccessibilityAction(doneLabel) { actions.onDone(); true })
                },
        ) {
            // On a phone the mode and the six actions don't fit one row: the mode goes on its own
            // row above them, so Delete and More stay in sight.
            BoxWithConstraints {
                val twoRows = maxWidth < 560.dp
                val mode: @Composable () -> Unit = {
                    SegmentedTabs(
                            tabs = listOf(stringResource(R.string.cv_freeform), stringResource(R.string.cv_rectangle)),
                            selected = if (state.prefs.lassoRect) 1 else 0,
                            onSelect = { i ->
                                val p = state.prefs.copy(lassoRect = i == 1)
                                canvas.setPrefs(p)
                                CanvasPrefsStore(context).save(p)
                            },
                            // As wide as its longer name, so large text never cuts a word.
                            modifier = Modifier.width(androidx.compose.foundation.layout.IntrinsicSize.Max),
                        )
                }
                val actionButtons: @Composable () -> Unit = {
                    // `f12_lasso`: Math leads the bar for handwriting; a formula or a graph is edited from the bar.
                    // Ask leads the bar while AI is on (`f14_lasso_ask`; no "New" badge, S2).
                    actions.onAsk?.let { LabeledAction(R.drawable.ic_ai, R.string.ai_ask, on = actions.askOn, tag = "selectionAsk", onClick = it) }
                    actions.onMath?.let { LabeledAction(R.drawable.ic_sigma, R.string.math_math, tag = "selectionMath", onClick = it) }
                    actions.editMath?.let { (label, edit) -> LabeledAction(R.drawable.ic_sigma, label, tag = "selectionEditMath", onClick = edit) }
                    LabeledAction(R.drawable.ic_scissors, R.string.cv_cut, tag = "selectionCut", onClick = actions.onCut)
                    LabeledAction(R.drawable.ic_copy, R.string.cv_copy, tag = "selectionCopy", onClick = actions.onCopy)
                    LabeledAction(R.drawable.ic_duplicate, R.string.cv_duplicate, tag = "selectionDuplicate") { canvas.duplicate() }
                    Box {
                        LabeledAction(R.drawable.ic_palette, R.string.cv_color, tag = "selectionColor") { menu = "color" }
                        InkDropdownMenu(expanded = menu == "color", onDismissRequest = { menu = null }) {
                            org.inkstead.app.ink.PenDefaults.palette.take(8).forEach { c ->
                                DropdownMenuItem(
                                    text = { Text(stringResource(org.inkstead.app.a11y.ColorNames.of(c))) },
                                    leadingIcon = { Box(Modifier.size(18.dp).clip(androidx.compose.foundation.shape.CircleShape).background(Color(InkColor.toArgb(c)))) },
                                    onClick = { menu = null; canvas.setStyle(c, null) },
                                )
                            }
                        }
                    }
                    LabeledAction(R.drawable.ic_trash, R.string.delete, tint = ink.danger, tag = "deleteSelection", onClick = actions.onDelete)
                }
                val moreButton: @Composable () -> Unit = {
                    LabeledAction(R.drawable.ic_more, R.string.more, on = more, tag = "selectionMore") { more = !more }
                }
                if (twoRows) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                    ) {
                        mode()
                        // On a phone the actions scroll, but More stays in view at the end, so the rest of the
                        // selection's actions are always one tap away (a formula's "Edit formula" would push it off).
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(2.dp),
                                modifier = Modifier.weight(1f, fill = false).horizontalScroll(rememberScrollState()),
                            ) { actionButtons() }
                            Spacer(Modifier.width(2.dp))
                            moreButton()
                        }
                    }
                } else {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                        modifier = Modifier
                            .padding(horizontal = 10.dp, vertical = 6.dp)
                            .horizontalScroll(rememberScrollState()),
                    ) {
                        mode()
                        Box(Modifier.padding(horizontal = 6.dp).size(width = 1.dp, height = 28.dp).background(ink.outline))
                        actionButtons()
                        moreButton()
                    }
                }
            }
        }
    }
}

/** "14 strokes …" when the selection was strokes alone, "3 items …" when it held objects too. */
fun selectionCount(context: Context, count: Int, strokes: Boolean, strokesRes: Int, itemsRes: Int): String =
    context.resources.getQuantityString(if (strokes) strokesRes else itemsRes, count, count)

/** An icon over its name, 58 dp wide at least, as in the prototype. */
@Composable
private fun LabeledAction(icon: Int, label: Int, tint: Color? = null, on: Boolean = false, tag: String? = null, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val color = if (on) ink.accent else tint ?: ink.onSurface
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(3.dp),
        modifier = Modifier
            .widthIn(min = 58.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(if (on) ink.accentContainer else Color.Transparent)
            // Phase 5 (M3 sizes, 5.1): the fill alone is 1.2:1; the accent edge carries the state (6:1 and more).
            .then(if (on) Modifier.border(1.5.dp, org.inkstead.inkdesign.FormatBarTokens.onEdge(ink), RoundedCornerShape(12.dp)) else Modifier)
            .clickable(onClick = onClick)
            .semantics(mergeDescendants = true) { role = Role.Button; selected = on }
            .then(if (tag != null) Modifier.testTag(tag) else Modifier)
            .padding(horizontal = 6.dp, vertical = 8.dp),
    ) {
        Icon(painterResource(icon), contentDescription = null, tint = color, modifier = Modifier.size(21.dp))
        Text(stringResource(label), style = MaterialTheme.typography.labelSmall, color = color, maxLines = 1, overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis)
    }
}

/** The rest of the selection's actions (flow 2, Lasso A2): two columns of rows 42 dp high. */
@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
private fun SelectionMoreSheet(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    org.inkstead.app.design.InkBottomSheet(
        onDismissRequest = onDismiss,
        modifier = Modifier.testTag("selectionMoreSheet"),
    ) {
        Box(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4).padding(bottom = Spacing.s4), contentAlignment = Alignment.TopCenter) { content() }
    }
}

@Composable
private fun MoreActions(
    canvas: CanvasController,
    state: CanvasState,
    pages: List<PageSummary>,
    currentPage: Int,
    actions: SelectionActions,
    onClose: () -> Unit,
) {
    val ink = LocalInkColors.current
    var sub by remember { mutableStateOf<String?>(null) }
    val rows = buildList<Pair<Int, () -> Unit>> {
        // What only this selection offers comes first, so it never scrolls out of the menu: Back to handwriting for a
        // formula read from ink (Formula T6), Edit text for a text box.
        actions.backToInk?.let { add(R.string.math_back_to_handwriting to it) }
        actions.onEditText?.let { add(R.string.cv_edit_text to it) }
        // UI-28: the handwriting looked up, translated or searched, after the selection's own (as HarmonyOS #890).
        actions.onSelectionTool?.let { tool ->
            add(R.string.reader_look_up to { tool(org.inkstead.app.selection.SelectionTool.LookUp) })
            add(R.string.sel_translate to { tool(org.inkstead.app.selection.SelectionTool.Translate) })
            add(R.string.sel_search_web to { tool(org.inkstead.app.selection.SelectionTool.SearchWeb) })
        }
        // The prototype's two columns next: Straighten lines, Insert space above, Convert to
        // shapes, Save as sticker, Add link, Move to layer, Share as image; then the app's others.
        add(R.string.cv_straighten_lines to { canvas.straighten() })
        add(R.string.cv_insert_space_above to { canvas.insertSpaceAbove() })
        add(R.string.cv_convert_to_shapes to { canvas.convertToShapes() })
        actions.onConvertToText?.let { add(R.string.cv_convert_to_text to it) }
        actions.onMakeSticker?.let { add(R.string.cv_save_as_sticker to it) }
        add(R.string.cv_add_link to actions.onLink)
        if (state.layers.count { !it.isDeleted } > 1) add(R.string.cv_move_to_layer to { sub = "layer" })
        actions.onShareImage?.let { add(R.string.cv_share_as_image to it) }
        actions.onFlashcard?.let { add(R.string.study_make_flashcard to it) }
        actions.onOcclusion?.let { add(R.string.study_occlusion_card to it) }
        if (pages.size > 1) add(R.string.cv_move_to_page to { sub = "page" })
        add(R.string.cv_arrange to { sub = "arrange" })
        canvas.selectedImage()?.let { image ->
            actions.onCrop?.let { crop -> add(R.string.cv_crop to { crop(image.id) }) }
            add(R.string.cv_rotate_90 to { canvas.rotateSelection(90f) })
            add(R.string.cv_flip_h to { canvas.flipImage(image.id, horizontal = true) })
            add(R.string.cv_flip_v to { canvas.flipImage(image.id, horizontal = false) })
        }
        add(R.string.cv_group to { canvas.group() })
        add(R.string.cv_ungroup to { canvas.ungroup() })
        add(R.string.cv_lock to { canvas.setLocked(true) })
        add(R.string.cv_reflow to { canvas.reflow(canvas.editor.state.currentPage.width * 0.8f) })
        add(R.string.cv_restyle to { canvas.startRestyle() })
        if (canvas.canRestoreOriginal) add(R.string.cv_restore_original to { canvas.restoreOriginal() })
        add(R.string.cv_measure to { canvas.measureSelection() })
        add(R.string.cv_copy_mermaid to actions.onCopyMermaid)
    }
    // Submenus keep their place: a row that opens one does not close the menu.
    val keepsOpen = setOf(R.string.cv_move_to_layer, R.string.cv_move_to_page, R.string.cv_arrange)
    CvCard(radius = 16.dp, modifier = Modifier.widthIn(max = 440.dp).testTag("selectionMoreMenu")) {
        Box {
            LazyVerticalGrid(
                columns = GridCells.Fixed(2),
                modifier = Modifier.heightIn(max = 360.dp).padding(6.dp),
            ) {
                items(rows) { (label, action) ->
                    Text(
                        stringResource(label),
                        style = MaterialTheme.typography.bodyLarge,
                        color = ink.onSurface,
                        maxLines = 2,
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 42.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .clickable {
                                if (label !in keepsOpen) onClose()
                                action()
                            }
                            .padding(horizontal = 14.dp, vertical = 10.dp),
                    )
                }
            }
            InkDropdownMenu(expanded = sub == "arrange", onDismissRequest = { sub = null }) {
                Item(R.string.cv_bring_front) { sub = null; onClose(); canvas.reorder("front") }
                Item(R.string.cv_bring_forward) { sub = null; onClose(); canvas.reorder("forward") }
                Item(R.string.cv_send_backward) { sub = null; onClose(); canvas.reorder("backward") }
                Item(R.string.cv_send_back) { sub = null; onClose(); canvas.reorder("back") }
                HorizontalDivider()
                Item(R.string.cv_align_left) { sub = null; onClose(); canvas.align("left") }
                Item(R.string.cv_align_center) { sub = null; onClose(); canvas.align("center") }
                Item(R.string.cv_align_right) { sub = null; onClose(); canvas.align("right") }
                Item(R.string.cv_align_top) { sub = null; onClose(); canvas.align("top") }
                Item(R.string.cv_align_middle) { sub = null; onClose(); canvas.align("middle") }
                Item(R.string.cv_align_bottom) { sub = null; onClose(); canvas.align("bottom") }
                Item(R.string.cv_distribute_h) { sub = null; onClose(); canvas.distribute("horizontal") }
                Item(R.string.cv_distribute_v) { sub = null; onClose(); canvas.distribute("vertical") }
            }
            InkDropdownMenu(expanded = sub == "layer", onDismissRequest = { sub = null }) {
                state.layers.filter { !it.isDeleted }.sortedByDescending { it.order }.forEach { l ->
                    DropdownMenuItem(text = { Text(l.name) }, onClick = { sub = null; onClose(); canvas.moveToLayer(l.id) })
                }
            }
            InkDropdownMenu(expanded = sub == "page", onDismissRequest = { sub = null }) {
                pages.forEachIndexed { i, p ->
                    if (i != currentPage) DropdownMenuItem(text = { Text(stringResource(R.string.cv_page_n, i + 1)) }, onClick = { sub = null; onClose(); canvas.moveToPage(p.id) })
                }
            }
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
    InkIconButton(painterResource(icon), stringResource(label), onClick, tint = ink.onSurface)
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
    "polyline" -> R.string.cv_shape_polyline
    "polygon" -> R.string.cv_shape_polygon
    "curve" -> R.string.cv_shape_curve
    "arc" -> R.string.cv_shape_arc
    "sine" -> R.string.cv_shape_sine
    "pie" -> R.string.cv_shape_pie
    "brace" -> R.string.cv_shape_brace
    "callout" -> R.string.cv_shape_callout
    else -> R.string.cv_shape_axes
}

/** Strings for the shape panel's groups (PEN-33). */
fun shapeGroupLabel(id: String): Int = when (id) {
    "lines" -> R.string.cv_shape_group_lines
    "marks" -> R.string.cv_shape_group_marks
    else -> R.string.cv_shape_group_basic
}

/**
 * The shape panel (PEN-19, PEN-33): automatic and connector, then the shapes in the core's three
 * groups ("Basic", "Lines and curves", "Marks"), each drawn from the same geometry the core uses,
 * the new ones ringed; then fill, line style and arrow heads.
 */
@Composable
fun ShapePanel(canvas: CanvasController, state: CanvasState, onClose: () -> Unit) {
    val ink = LocalInkColors.current
    val groups = remember(canvas) { canvas.shapePanelGroups() }
    val newKinds = remember(canvas) { canvas.shapeNewKinds() }
    val newLabel = stringResource(R.string.cv_shape_new)
    CvCard(modifier = Modifier.widthIn(max = 560.dp).testTag("shapePanel"), radius = 22.dp) {
        Column(Modifier.padding(Spacing.s4), verticalArrangement = Arrangement.spacedBy(Spacing.s3)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.cv_shapes), style = MaterialTheme.typography.titleSmall, color = ink.onSurface, modifier = Modifier.weight(1f))
                InkIconButton(painterResource(R.drawable.ic_close), stringResource(R.string.close), onClose)
            }
            LazyVerticalGrid(columns = GridCells.Adaptive(52.dp), modifier = Modifier.heightIn(max = 320.dp)) {
                items(listOf("auto", "connector")) { kind -> ShapeCell(canvas, state, kind, isNew = false, newLabel) }
                for (group in groups) {
                    item(key = "group-${group.id}", span = { GridItemSpan(maxLineSpan) }) {
                        Text(
                            stringResource(shapeGroupLabel(group.id)),
                            style = MaterialTheme.typography.labelLarge,
                            color = ink.onSurfaceMuted,
                            modifier = Modifier.padding(top = Spacing.s2, bottom = Spacing.s1).semantics { heading() },
                        )
                    }
                    items(group.kinds) { kind -> ShapeCell(canvas, state, kind, isNew = kind in newKinds, newLabel) }
                }
            }
            Text(stringResource(R.string.cv_shape_new_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s1), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.horizontalScroll(rememberScrollState())) {
                Text(stringResource(R.string.cv_fill), style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
                CvSwatch(null, state.shapeFill == null, stringResource(R.string.cv_no_fill)) { canvas.setShapeFill(null) }
                for (c in FILL_COLORS) {
                    CvSwatch(InkColor.toArgb(c), state.shapeFill == c, stringResource(org.inkstead.app.a11y.ColorNames.of(c))) { canvas.setShapeFill(c) }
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

/** One shape of the panel; a shape new in M12 has a ring (PEN-33 T9). */
@Composable
private fun ShapeCell(canvas: CanvasController, state: CanvasState, kind: String, isNew: Boolean, newLabel: String) {
    val ink = LocalInkColors.current
    val on = state.shapeKind == kind
    val label = stringResource(shapeLabel(kind)).let { if (isNew) "$it, $newLabel" else it }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .padding(3.dp)
            .size(46.dp)
            .clip(RoundedCornerShape(10.dp))
            .then(if (on) Modifier.semantics { selected = true } else Modifier)
            .background(if (on) ink.accentContainer else ink.surface)
            .then(if (isNew) Modifier.border(1.5.dp, ink.accent, RoundedCornerShape(10.dp)) else Modifier)
            .clickable { canvas.setShapeKind(kind) }
            .semantics { role = Role.Button; contentDescription = label },
    ) {
        ShapeGlyph(kind, if (on) ink.onAccentContainer else ink.onSurface)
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
            // With no filter it takes everything the eraser may: Clear page (PEN-10).
            InkButton(stringResource(if (f.isActive) R.string.cv_erase_all_kind else R.string.cv_clear_page), { onEraseAll(f, canvas.countMatching(f)) }, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("eraser.eraseAll"))
        }
    }
}

/** Restyle with its preview slider (PEN-27 step 3). */
@Composable
fun RestyleBar(canvas: CanvasController, amount: Float) {
    val ink = LocalInkColors.current
    CvCard(modifier = Modifier.widthIn(max = 480.dp).testTag("restyleBar")) {
        Column(Modifier.padding(Spacing.s3)) {
            InkSlider(
                label = stringResource(R.string.cv_restyle_title),
                value = amount,
                onValue = { canvas.previewRestyle(it) },
                valueText = "${(amount * 100).roundToInt()} %",
            )
            Row(horizontalArrangement = Arrangement.End, modifier = Modifier.fillMaxWidth()) {
                InkButton(stringResource(R.string.cancel), { canvas.cancelRestyle() }, style = InkButtonStyle.Quiet)
                InkButton(stringResource(R.string.cv_apply), { canvas.applyRestyle() }, style = InkButtonStyle.Quiet)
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
                // TalkBack hears the color's name, not its code.
                for (c in PenDefaults.tapePalette) CvSwatch(InkColor.toArgb(c), c == p.tapeColor, stringResource(org.inkstead.app.a11y.ColorNames.of(c))) { canvas.setPrefs(p.copy(tapeColor = c)) }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), modifier = Modifier.horizontalScroll(rememberScrollState())) {
                for (pattern in PenDefaults.tapePatterns) {
                    CvChip(stringResource(tapePatternLabel(pattern)), pattern == p.tapePattern, { canvas.setPrefs(p.copy(tapePattern = pattern)) })
                }
                InkButton(stringResource(if (state.openTape.isEmpty()) R.string.cv_tape_open_all else R.string.cv_tape_close_all), { if (state.openTape.isEmpty()) canvas.openAllTape() else canvas.closeAllTape() }, style = InkButtonStyle.Quiet)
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
fun ReadModeBar(onEdit: () -> Unit, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    // `e2_read` (Ali 2026-11-26, A5): what read mode means, and Edit to write again. The tag stays for the tests.
    CvCard(modifier = modifier.testTag("readModePill"), radius = 999.dp) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(Spacing.s3),
            modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s1, top = 4.dp, bottom = 4.dp),
        ) {
            Icon(painterResource(R.drawable.ic_cv_read), contentDescription = null, tint = ink.onSurfaceMuted, modifier = Modifier.size(20.dp))
            Text(stringResource(R.string.read_mode_line), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface, modifier = Modifier.weight(1f, fill = false))
            InkButton(stringResource(R.string.read_mode_edit), onEdit, style = InkButtonStyle.Secondary, modifier = Modifier.testTag("readModeEdit"))
        }
    }
}

/** The text for a canvas notice, or null when it needs none. */
fun noticeText(context: Context, notice: CanvasNotice, count: Int, strokes: Boolean = false): String = when (notice) {
    // Flow 2: what was copied, cut or duplicated, counted (`e2_lasso_*`).
    CanvasNotice.Copied -> if (count > 0) selectionCount(context, count, strokes, R.plurals.cv_n_strokes_copied, R.plurals.cv_n_items_copied) else context.getString(R.string.cv_notice_copied)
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
    CanvasNotice.Cut -> if (count > 0) selectionCount(context, count, strokes, R.plurals.cv_n_strokes_cut, R.plurals.cv_n_items_cut) else context.getString(R.string.cv_notice_cut)
    CanvasNotice.Duplicated -> if (count > 0) selectionCount(context, count, strokes, R.plurals.cv_n_strokes_duplicated, R.plurals.cv_n_items_duplicated) else context.getString(R.string.cv_notice_duplicated)
    CanvasNotice.Straightened -> context.getString(R.string.cv_notice_straightened)
    CanvasNotice.MovedToLayer -> context.getString(R.string.cv_notice_moved_to_layer, count)
    CanvasNotice.SpaceAbove -> context.getString(R.string.cv_notice_space_above)
    CanvasNotice.LockedLeftOut -> context.getString(R.string.cv_locked_skipped, count)
    CanvasNotice.VideoTooBig -> context.getString(R.string.m12_video_too_big)
    CanvasNotice.VideoCannotPlay -> context.getString(R.string.m12_video_cannot_play)
    CanvasNotice.PointsThinned -> context.getString(R.string.cv_notice_points_thinned)
    // Phones have the short tip (PEN-35 T15).
    CanvasNotice.CircleSelectTip -> context.getString(
        if (context.resources.configuration.smallestScreenWidthDp < 600) R.string.cv_circle_tip_phone else R.string.cv_circle_tip,
    )
}
