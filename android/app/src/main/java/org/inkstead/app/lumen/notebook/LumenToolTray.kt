// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.snap
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import org.inkstead.inkdesign.LumenTrayColors
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.a11y.ColorNames
import org.inkstead.app.a11y.LargeToolbarLabel
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.design.inkAnimates
import org.inkstead.app.editor.BarButton
import org.inkstead.app.editor.label
import org.inkstead.app.editor.trayTools
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.EraserMode
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.inkdesign.lumenMotionMode
import org.inkstead.inkdesign.LumenMotionMode
import org.inkstead.inkdesign.inMode

internal val notebookTools = listOf(
    EditorTool.Fountain, EditorTool.Ballpoint, EditorTool.Pencil, EditorTool.Highlighter,
    EditorTool.Eraser, EditorTool.Lasso, EditorTool.Shapes,
)

internal fun lumenTools(compact: Boolean, shapes: Boolean, current: EditorTool): List<EditorTool> {
    if (!compact) return if (shapes) notebookTools else notebookTools.dropLast(1)
    // Keep an alternate writing pen reachable for a second tap (settings).
    val pen = current.takeIf { it.pen != null && it != EditorTool.Highlighter } ?: EditorTool.Fountain
    return listOf(pen, EditorTool.Highlighter, EditorTool.Eraser, EditorTool.Lasso)
}

internal val penCardColors = listOf(
    "#1B2547FF", "#111114FF", "#6B6F7AFF", "#2457C5FF", "#0E7C74FF", "#2F7A3BFF", "#9E2A44FF", "#C8372DFF",
)
private val palette = listOf(penCardColors[0], penCardColors[7], penCardColors[3], penCardColors[5])

// The grip also folds the tray. Reserve the wheel and hand before offering duplicate shortcuts.
internal fun compactShortcuts(width: Float, tools: Int, hand: Boolean): Int =
    ((width / 48).toInt() - tools - 2 - (if (hand) 1 else 0)).coerceIn(0, 3)

@Composable
internal fun LumenToolTray(
    tray: LumenTrayState,
    state: EditorState,
    compact: Boolean,
    tools: List<EditorTool>,
    grip: @Composable () -> Unit,
    shadow: Dp,
    onTool: (EditorTool) -> Unit,
    onColor: (String) -> Unit,
    onOpenPenBox: () -> Unit,
    fingerDrawing: Pair<Boolean, () -> Unit>? = null,
    moreTools: (@Composable () -> Unit)? = null,
    excerptSelected: Boolean = false,
    onExcerpt: (() -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current || LocalAppSettings.current?.display?.eink == true
    val dock = tray.dock
    val vertical = dock.vertical
    val label = stringResource(R.string.tools)
    val eraser = stringResource(if (state.eraserMode == EraserMode.Precise) R.string.eraser_precise else R.string.eraser_whole)
    val shape = RoundedCornerShape(34.dp)
    val separator: @Composable () -> Unit = {
        val color = LumenTrayColors.divider(ink)
        Box(Modifier.size(if (vertical) 28.dp else 13.dp, if (vertical) 13.dp else 28.dp), contentAlignment = Alignment.Center) {
            Spacer(Modifier.size(if (vertical) 28.dp else 1.dp, if (vertical) 1.dp else 28.dp).background(if (eink) ink.onSurface else color))
        }
    }
    val contents: @Composable (Int) -> Unit = { shortcuts ->
        trayTools(tools, state.tool).forEach { tool ->
            val color = tool.pen?.let { Color(InkColor.toArgb(state.styles.getValue(it).color)) } ?: ink.accent
            ToolSlot(tool, color, !excerptSelected && state.tool == tool, dock, compact, if (tool == EditorTool.Eraser) eraser else null) { onTool(tool) }
        }
        if (onExcerpt != null) ToolSlot(EditorTool.Highlighter, ink.accent, excerptSelected, dock, compact, excerpt = true, onClick = onExcerpt)
        if (!compact || vertical) separator()
        val pen = state.lastPen
        val current = state.styles.getValue(pen).color
        val colors = when (pen) {
            PenTool.Highlighter -> PenDefaults.highlighterPalette
            PenTool.Tape -> PenDefaults.tapePalette
            else -> palette
        }
        val quick = colors.take(if (compact) (shortcuts - 1).coerceAtLeast(0) else 4)
        quick.forEach { color ->
            Swatch(color, !excerptSelected && state.tool.pen != null && current.equals(color, true)) { onColor(color) }
        }
        Swatch(null, quick.none { it.equals(current, true) } && state.tool.pen != null && !excerptSelected, "openPenBox", onOpenPenBox)
        if (!compact || vertical) separator()
        fingerDrawing?.let { (on, toggle) ->
            BarButton(R.drawable.ic_lumen_touch, R.string.settings_draw_finger, pressed = on, tag = "editor.fingerDrawing", onClick = toggle)
        }
    }
    val fold: @Composable () -> Unit = {
        val icon = when (dock) {
            LumenTrayDock.Left -> R.drawable.ic_chevron_left
            LumenTrayDock.Right -> R.drawable.ic_chevron_right
            LumenTrayDock.Top -> R.drawable.ic_chevron_up
            else -> R.drawable.ic_chevron_down
        }
        // Left and right here are physical edges, including when the icon resource auto-mirrors.
        androidx.compose.runtime.CompositionLocalProvider(
            androidx.compose.ui.platform.LocalLayoutDirection provides androidx.compose.ui.unit.LayoutDirection.Ltr,
        ) {
            BarButton(icon, R.string.lumen_nb_fold, tag = "lumen.tray.fold") { tray.folded = true }
        }
    }
    // The prototype uses 30–44 dp buttons. Leave grip and fold fixed while 48 dp targets scroll between them.
    Surface(
        color = LumenTrayColors.surface(ink), shape = shape, shadowElevation = if (eink) 0.dp else shadow,
        modifier = Modifier.then(if (eink) Modifier.border(1.5.dp, ink.onSurface, shape) else Modifier)
            .semantics { contentDescription = label }.testTag("toolTray"),
    ) {
        if (vertical) {
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                grip()
                Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) { contents(3) }
                moreTools?.invoke()
                fold()
            }
        } else {
            BoxWithConstraints {
                val slots = if (compact) compactShortcuts(maxWidth.value, tools.size + (if (onExcerpt == null) 0 else 1), fingerDrawing != null) else 3
                Row(verticalAlignment = Alignment.CenterVertically) {
                    grip()
                    Row(Modifier.weight(1f, fill = false).horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically) { contents(slots) }
                    moreTools?.invoke()
                    if (slots > 0) fold()
                }
            }
        }
    }
}

@Composable
internal fun Swatch(color: String?, active: Boolean, tag: String = "lumen.color.$color", onClick: () -> Unit) {
    val label = stringResource(if (color == null) R.string.more_colors else ColorNames.of(color))
    val ink = LocalInkColors.current
    Box(
        Modifier.size(48.dp).clickable(role = if (color == null) Role.Button else Role.RadioButton, onClick = onClick)
            .semantics { contentDescription = label; selected = active }
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        if (active) Spacer(Modifier.size(32.dp).border(2.dp, ink.onSurface, CircleShape))
        val fill = if (color == null) Modifier.rotate(-90f).background(LumenTrayColors.wheel, CircleShape)
        else Modifier.background(Color(InkColor.toArgb(color)), CircleShape)
        Spacer(Modifier.size(24.dp).then(fill).border(1.dp, LumenTrayColors.swatchEdge, CircleShape))
    }
}

@Composable
private fun ToolSlot(
    tool: EditorTool,
    color: Color,
    active: Boolean,
    dock: LumenTrayDock,
    compact: Boolean,
    mode: String? = null,
    excerpt: Boolean = false,
    onClick: () -> Unit,
) {
    val label = stringResource(if (excerpt) R.string.doc_tool_excerpt else tool.label)
    val angle = when (dock) {
        LumenTrayDock.Left -> 90f
        LumenTrayDock.Right -> -90f
        LumenTrayDock.Top -> 180f
        else -> 0f
    }
    val motion = lumenMotionMode()
    val animate = trayAnimates(motion, inkAnimates())
    val inset by animateDpAsState(
        if (active) 3.dp else 14.dp,
        if (animate) Motion.quick.named.spec() else snap(), label = "penRise",
    )
    LargeToolbarLabel(label) {
        Box(
            Modifier.size(if (dock.vertical) 68.dp else 48.dp, if (dock.vertical) 48.dp else 68.dp)
                .clipToBounds().clickable(role = Role.RadioButton, onClick = onClick)
                .semantics {
                    contentDescription = label
                    selected = active
                    if (mode != null) stateDescription = mode
                }.testTag(if (excerpt) "tool-Excerpt" else "tool-${tool.name}"),
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.requiredSize(48.dp, 68.dp).rotate(angle).testTag("lumen.pen"), contentAlignment = Alignment.TopCenter) {
                val size = Modifier.size(if (compact) 24.dp else 26.dp, if (compact) 56.dp else 62.dp)
                if (motion == LumenMotionMode.Reduced) {
                    Crossfade(active, animationSpec = requireNotNull(Motion.quick.inMode(motion)).spec(), label = "penSelection") { raised ->
                        LumenToolArt(tool, color, Modifier.offset(y = if (raised) 3.dp else 14.dp).then(size), excerpt)
                    }
                } else {
                    LumenToolArt(tool, color, Modifier.offset { IntOffset(0, inset.roundToPx()) }.then(size), excerpt)
                }
            }
        }
    }
}
