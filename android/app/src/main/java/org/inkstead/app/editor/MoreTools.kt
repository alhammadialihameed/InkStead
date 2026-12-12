// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.capture.LocalCaptureLocked
import org.inkstead.app.design.InkBottomSheet
import org.inkstead.app.design.InkDropdownMenu
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorTool
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle

/**
 * More tools (flow 2 `e2-moretools`), the ⋯ at the end of the tray: the tools that aren't in the
 * tray in groups (pens, tools, insert, aids), each a tile of at least 48 dp that opens its tool, and
 * Edit the tray. A menu from the button on a tablet, a bottom sheet on a phone (Material 3).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun MoreToolsPanel(
    open: Boolean,
    compact: Boolean,
    screen: CanvasScreenState,
    pickers: CanvasPickers,
    trayTools: List<EditorTool>,
    onTool: (EditorTool) -> Unit,
    onEditTray: (() -> Unit)?,
    onDismiss: () -> Unit,
    /** Tools of the tray that a narrow window had no room for: first, under "On the toolbar" (M3 sizes). */
    overflow: List<EditorTool> = emptyList(),
) {
    if (compact) {
        if (open) {
            InkBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
                Column(Modifier.navigationBarsPadding().testTag("moreToolsSheet")) {
                    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(start = Spacing.s4, end = Spacing.s2)) {
                        Text(
                            stringResource(R.string.more_tools),
                            style = MaterialTheme.typography.titleLarge,
                            color = LocalInkColors.current.onSurface,
                            modifier = Modifier.weight(1f).semantics { heading() },
                        )
                        InkButton(stringResource(R.string.done), onDismiss, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = 48.dp).testTag("moreToolsDone"))
                    }
                    MoreToolsContent(screen, pickers, trayTools, onTool, onEditTray, onDismiss, scrolls = true, overflow = overflow)
                }
            }
        }
    } else {
        InkDropdownMenu(expanded = open, onDismissRequest = onDismiss) {
            // The menu scrolls itself.
            Box(Modifier.width(360.dp).testTag("moreToolsMenu")) {
                MoreToolsContent(screen, pickers, trayTools, onTool, onEditTray, onDismiss, scrolls = false, overflow = overflow)
            }
        }
    }
}

@Composable
private fun MoreToolsContent(
    screen: CanvasScreenState,
    pickers: CanvasPickers,
    trayTools: List<EditorTool>,
    onTool: (EditorTool) -> Unit,
    onEditTray: (() -> Unit)?,
    onDismiss: () -> Unit,
    scrolls: Boolean,
    overflow: List<EditorTool> = emptyList(),
) {
    val canvas = screen.canvas
    val editor = canvas.editor
    val current = editor.state.tool
    val flags = org.inkstead.app.ui.LocalAppSettings.current?.lumen
    val lumen = flags?.notebook == true || (flags?.whiteboard == true && editor.state.currentPage.isWhiteboard)
    val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
    fun pick(tool: EditorTool) {
        onDismiss()
        onTool(tool)
    }
    fun run(action: () -> Unit) {
        onDismiss()
        action()
    }
    Column(
        verticalArrangement = Arrangement.spacedBy(Spacing.s3),
        modifier = Modifier
            .then(if (scrolls) Modifier.verticalScroll(rememberScrollState()) else Modifier)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s3),
    ) {
        // The tray's own tools a narrow window had no room for, first (as on the iPad).
        if (overflow.isNotEmpty()) Group(R.string.cv_on_the_toolbar) {
            // Drawn as on the tray (the eraser and lasso too).
            overflow.forEach { tool -> PenTile(tool, selected = current == tool, lumen = lumen) { pick(tool) } }
        }
        val pens = listOf(EditorTool.Calligraphy, EditorTool.SoftPaint, EditorTool.Brush, EditorTool.Watercolor, EditorTool.Tape).filter { it !in trayTools }
        if (pens.isNotEmpty()) Group(R.string.cv_more_pens) {
            pens.forEach { tool -> PenTile(tool, selected = current == tool, lumen = lumen) { pick(tool) } }
        }
        val tools = listOf(EditorTool.Shapes, EditorTool.Text, EditorTool.Space, EditorTool.Laser, EditorTool.Measure).filter { it !in trayTools }
        if (tools.isNotEmpty()) Group(R.string.tools) {
            tools.forEach { tool -> Tile(toolIcon(tool), tool.label, "moreTool-${tool.name}", selected = current == tool) { pick(tool) } }
        }
        Group(R.string.cv_insert) {
            Tile(R.drawable.ic_image, R.string.cv_insert_photos, "moreInsert-photos") { run { pickers.photos() } }
            Tile(R.drawable.ic_camera, R.string.cv_insert_camera, "moreInsert-camera") { run { pickers.camera() } }
            Tile(R.drawable.ic_folder, R.string.cv_insert_files, "moreInsert-files") { run { pickers.files() } }
            if (!LocalCaptureLocked.current) {
                Tile(R.drawable.ic_image, R.string.cv_insert_sticker, "moreInsert-sticker") { run { screen.dialog = CanvasDialog.Stickers } }
            }
            Tile(R.drawable.ic_text, R.string.m12_insert_sticky, "moreInsert-sticky") { run { screen.viewCentre().let { (x, y) -> canvas.addStickyNote(x, y) } } }
            Tile(R.drawable.ic_play, R.string.m12_insert_video, "moreInsert-video") { run { pickers.video() } }
            Tile(R.drawable.ic_kb_table, R.string.cv_insert_table, "moreInsert-table") { run { screen.dialog = CanvasDialog.Table } }
            Tile(R.drawable.ic_check, R.string.cv_insert_checkbox, "moreInsert-checkbox") {
                run { screen.viewCentre().let { (x, y) -> canvas.addCheckbox(x, y) } }
            }
            Tile(R.drawable.ic_link, R.string.cv_insert_link, "moreInsert-link") { run { screen.dialog = CanvasDialog.Link } }
            if (org.inkstead.app.math.SearchMathBridge.math != null) {
                Tile(R.drawable.ic_sigma, R.string.math_insert_formula, "moreInsert-formula") {
                    run { screen.math = org.inkstead.app.math.MathRequest.Typed }
                }
                Tile(R.drawable.ic_graph, R.string.math_insert_graph, "moreInsert-graph") {
                    run { org.inkstead.app.math.MathActions.insertGraph(screen, emptyList()) }
                }
            }
        }
        Group(R.string.cv_more_aids) {
            val (cx, cy) = screen.viewCentre()
            val ruler = screen.state.ruler?.kind
            val page = editor.state.currentPage
            Tile(R.drawable.ic_cv_ruler, R.string.cv_ruler, "moreAid-ruler", selected = ruler == "ruler") { run { canvas.toggleRuler("ruler", cx, cy) } }
            Tile(R.drawable.ic_cv_ruler, R.string.cv_set_square, "moreAid-setsquare", selected = ruler == "setsquare") {
                run { canvas.toggleRuler("setsquare", cx, cy) }
            }
            Tile(R.drawable.ic_cv_ruler, R.string.cv_protractor, "moreAid-protractor", selected = ruler == "protractor") {
                run { canvas.toggleRuler("protractor", cx + org.inkstead.app.canvas.RulerMath.RULER_LENGTH / 2, cy) }
            }
            // Mirror cycles: vertical, horizontal, both, off.
            val mirror = screen.state.mirror?.kind
            Tile(R.drawable.ic_cv_arrange, R.string.cv_mirror, "moreAid-mirror", selected = mirror != null) {
                val next = when (mirror) {
                    null -> "vertical"
                    "vertical" -> "horizontal"
                    "horizontal" -> "both"
                    else -> null
                }
                run {
                    if (next == null) canvas.toggleMirror(mirror ?: "both", page.width, page.height)
                    else canvas.toggleMirror(next, page.width, page.height)
                }
            }
            Tile(R.drawable.ic_search, R.string.cv_zoom_window, "moreAid-zoom", selected = screen.state.zoomWindow != null) {
                run {
                    if (screen.state.zoomWindow != null) canvas.setZoomWindow(null)
                    else canvas.setZoomWindow(
                        org.inkstead.app.canvas.ZoomWindow.start(
                            page.width, page.height, screen.viewW.coerceAtLeast(600f),
                            220f * (screen.view?.resources?.displayMetrics?.density ?: 2f),
                            screen.transform.scale, canvas.state.prefs.zoomMagnification, rtl,
                        ),
                    )
                }
            }
        }
        if (onEditTray != null) {
            InkButton(stringResource(R.string.cv_edit_tray), { run(onEditTray) }, style = InkButtonStyle.Quiet, modifier = Modifier.heightIn(min = 48.dp).testTag("moreToolsEditTray"))
        }
    }
}

@Composable
private fun Group(title: Int, tiles: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Text(
            stringResource(title),
            style = MaterialTheme.typography.labelLarge,
            color = ink.onSurfaceMuted,
            modifier = Modifier.semantics { heading() },
        )
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            tiles()
        }
    }
}

@Composable
private fun TileFrame(label: Int, tag: String, selected: Boolean, onClick: () -> Unit, glyph: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    // The tiles grow with the font, and a tile is never narrower than its longest word, so "Calligraphy pen"
    // breaks between its words at the largest text (M3 accessibility).
    val scale = androidx.compose.ui.platform.LocalDensity.current.fontScale.coerceIn(1f, 2f)
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
        modifier = Modifier
            .widthIn(min = 76.dp * scale)
            .width(androidx.compose.foundation.layout.IntrinsicSize.Min)
            .heightIn(min = 72.dp * scale)
            .clip(RoundedCornerShape(12.dp))
            .background(if (selected) ink.accentContainer else ink.surface)
            .border(1.dp, if (selected) ink.accent else ink.outline, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .semantics {
                role = Role.Button
                this.selected = selected
            }
            .padding(4.dp)
            .testTag(tag),
    ) {
        glyph()
        Text(
            stringResource(label),
            style = MaterialTheme.typography.labelSmall,
            color = if (selected) ink.onAccentContainer else ink.onSurface,
            textAlign = TextAlign.Center,
            maxLines = 2,
            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun Tile(icon: Int, label: Int, tag: String, selected: Boolean = false, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    TileFrame(label, tag, selected, onClick) {
        Icon(painterResource(icon), contentDescription = null, tint = if (selected) ink.onAccentContainer else ink.onSurface)
    }
}

/** A pen tile with the pen's own drawing, as in the tray. */
@Composable
private fun PenTile(tool: EditorTool, selected: Boolean, lumen: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val look = trayLook(ink)
    TileFrame(tool.label, "moreTool-${tool.name}", selected, onClick) {
        if (lumen) {
            org.inkstead.app.lumen.notebook.LumenToolArt(tool, ink.accent, Modifier.size(18.dp, 42.dp))
        } else Canvas(Modifier.size(width = 12.dp, height = 32.dp)) {
            scale(size.width / 34f, size.height / 100f, pivot = Offset.Zero) { drawToolGlyph(tool, ink.accent, look) }
        }
    }
}

private fun toolIcon(tool: EditorTool): Int = when (tool) {
    EditorTool.Shapes -> R.drawable.ic_shapes
    EditorTool.Text -> R.drawable.ic_text
    EditorTool.Laser -> R.drawable.ic_laser
    EditorTool.Measure -> R.drawable.ic_cv_ruler
    EditorTool.Tape -> R.drawable.ic_tape
    else -> R.drawable.ic_cv_arrange
}

/** The ⋯ at the end of the tray (`e2-moretools`): raised while a tool from More tools is in hand. */
@Composable
internal fun MoreToolsButton(selected: Boolean, vertical: Boolean, lumen: Boolean = false, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.more_tools)
    if (lumen) {
        BarButton(R.drawable.ic_more, R.string.more_tools, pressed = selected, tag = "tool-More", onClick = onClick)
        return
    }
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .then(if (vertical) Modifier.size(width = 86.dp, height = 48.dp) else Modifier.size(width = 48.dp, height = 86.dp))
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .semantics {
                contentDescription = label
                role = Role.Button
                this.selected = selected
            }
            .testTag("tool-More"),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(36.dp)
                .clip(RoundedCornerShape(18.dp))
                .background(if (selected) ink.accentContainer else ink.surface)
                .border(1.dp, if (selected) ink.accent else ink.outline, RoundedCornerShape(18.dp)),
        ) {
            Icon(painterResource(R.drawable.ic_more), contentDescription = null, tint = if (selected) ink.onAccentContainer else ink.onSurface)
        }
    }
}
