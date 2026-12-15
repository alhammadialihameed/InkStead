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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.platform.LocalDensity
import kotlin.math.roundToInt
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.LayoutDirection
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
import org.inkstead.app.ink.PenPreset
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

/** Compact and regular art share the same 48 dp interaction grid. */
internal data class TrayRowMetrics(
    val toolWidth: Dp,
    val swatchWidth: Dp,
    val swatchDiameter: Dp,
    val sepWidth: Dp,
    val actionWidth: Dp,
    val foldWidth: Dp,
    val endPadding: Dp,
)

internal fun trayRowMetrics(compact: Boolean, availableWidth: Dp): TrayRowMetrics = when {
    !compact -> TrayRowMetrics(
        toolWidth = 48.dp, swatchWidth = 48.dp, swatchDiameter = 24.dp,
        sepWidth = 13.dp, actionWidth = 48.dp, foldWidth = 48.dp, endPadding = 4.dp,
    )
    // Compact art stays small inside full-size touch targets.
    availableWidth < 368.dp -> TrayRowMetrics(
        toolWidth = 48.dp, swatchWidth = 48.dp, swatchDiameter = 22.dp,
        sepWidth = 5.dp, actionWidth = 48.dp, foldWidth = 48.dp, endPadding = 4.dp,
    )
    else -> TrayRowMetrics(
        toolWidth = 48.dp, swatchWidth = 48.dp, swatchDiameter = 22.dp,
        sepWidth = 7.dp, actionWidth = 48.dp, foldWidth = 48.dp, endPadding = 6.dp,
    )
}

/** How the tools and colours share the room between the grip and the finger switch on a phone row. */
internal data class TrayMiddleFit(
    val toolWidth: Dp,
    val swatchWidth: Dp,
    val swatchDiameter: Dp,
    /** Null when everything fits; otherwise the viewport width, cut at a slot edge so no swatch shows half. */
    val viewport: Dp?,
)

/** In overflow the divider sits on a slot boundary so either end can show whole targets. */
internal fun fitTrayMiddle(room: Dp, metrics: TrayRowMetrics, toolCount: Int, swatchCount: Int): TrayMiddleFit {
    val slots = toolCount + swatchCount
    val slot = metrics.toolWidth
    val viewport = if (slot * slots + metrics.sepWidth <= room) null
        else slot * (room / slot).toInt().coerceIn(0, slots)
    return TrayMiddleFit(slot, metrics.swatchWidth, metrics.swatchDiameter, viewport)
}

internal fun phoneTrayTotalWidth(availableWidth: Dp, toolCount: Int = 4, swatchCount: Int = 3, hasFinger: Boolean = true): Dp {
    val m = trayRowMetrics(compact = true, availableWidth = availableWidth)
    val grip = 48.dp
    val finger = if (hasFinger) m.sepWidth + m.actionWidth else 0.dp
    val fixed = grip + finger + m.foldWidth + m.endPadding
    val fit = fitTrayMiddle(availableWidth - fixed, m, toolCount, swatchCount)
    val middle = fit.viewport ?: (fit.toolWidth * toolCount + m.sepWidth + fit.swatchWidth * swatchCount)
    return fixed + middle
}
// Saved pens are ordered by the user. Keep marker and tape palettes separate from writing ink.
internal fun trayFavorites(pen: PenTool, presets: List<PenPreset>): List<String> {
    fun group(tool: PenTool) = tool.takeIf { it == PenTool.Highlighter || it == PenTool.Tape }
    val saved = presets.filter { group(it.style.tool) == group(pen) }.map { it.style.color }
    return (saved + PenDefaults.trayColors(pen)).distinctBy { it.uppercase() }.take(4)
}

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
    @Composable
    fun separator(width: Dp) {
        val color = if (eink) ink.onSurface else LumenTrayColors.divider(ink)
        Box(Modifier.size(if (vertical) 28.dp else width, if (vertical) width else 28.dp), contentAlignment = Alignment.Center) {
            Spacer(Modifier.requiredSize(if (vertical) 28.dp else 1.dp, if (vertical) 1.dp else 28.dp).background(color))
        }
    }
    @Composable
    fun pens(toolWidth: Dp) {
        trayTools(tools, state.tool).forEach { tool ->
            val color = tool.pen?.let { Color(InkColor.toArgb(state.styles.getValue(it).color)) } ?: ink.accent
            ToolSlot(tool, color, !excerptSelected && state.tool == tool, dock, compact, if (tool == EditorTool.Eraser) eraser else null, toolWidth = toolWidth) { onTool(tool) }
        }
        if (onExcerpt != null) ToolSlot(EditorTool.Highlighter, ink.accent, excerptSelected, dock, compact, excerpt = true, toolWidth = toolWidth, onClick = onExcerpt)
    }
    @Composable
    fun colors(metrics: TrayRowMetrics, fit: TrayMiddleFit? = null) {
        separator(if (fit?.viewport == null) metrics.sepWidth else 0.dp)
        val pen = state.lastPen
        val current = state.styles.getValue(pen).color
        val quick = androidx.compose.runtime.remember(pen, state.presets, compact) {
            trayFavorites(pen, state.presets).take(if (compact) 2 else 4)
        }
        quick.forEach { color ->
            Swatch(
                color, !excerptSelected && state.tool.pen != null && current.equals(color, true),
                diameter = fit?.swatchDiameter ?: metrics.swatchDiameter, slotWidth = fit?.swatchWidth ?: metrics.swatchWidth,
                slotHeight = if (vertical) 48.dp else 68.dp,
            ) { onColor(color) }
        }
        Swatch(
            null, quick.none { it.equals(current, true) } && state.tool.pen != null && !excerptSelected,
            "openPenBox", diameter = fit?.swatchDiameter ?: metrics.swatchDiameter, slotWidth = fit?.swatchWidth ?: metrics.swatchWidth,
            slotHeight = if (vertical) 48.dp else 68.dp,
            onClick = onOpenPenBox,
        )
    }
    @Composable
    fun finger(metrics: TrayRowMetrics) {
        fingerDrawing?.let { (on, toggle) ->
            separator(metrics.sepWidth)
            BarButton(R.drawable.ic_lumen_touch, R.string.settings_draw_finger, pressed = on, tag = "editor.fingerDrawing", width = metrics.actionWidth, onClick = toggle)
        }
    }
    @Composable
    fun fold(width: Dp) {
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
            BarButton(icon, R.string.lumen_nb_fold, tag = "lumen.tray.fold", width = width) { tray.folded = true }
        }
    }
    Surface(
        color = LumenTrayColors.surface(ink), shape = shape, shadowElevation = if (eink) 0.dp else shadow,
        modifier = Modifier.then(if (eink) Modifier.border(1.5.dp, ink.onSurface, shape) else Modifier)
            .semantics { contentDescription = label }.testTag("toolTray"),
    ) {
        if (vertical) {
            val metrics = trayRowMetrics(compact = false, availableWidth = 400.dp)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                grip()
                Column(Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()), horizontalAlignment = Alignment.CenterHorizontally) {
                    pens(metrics.toolWidth)
                    colors(metrics)
                    finger(metrics)
                }
                moreTools?.invoke()
                fold(metrics.foldWidth)
            }
        } else {
            BoxWithConstraints {
                val metrics = trayRowMetrics(compact, maxWidth)
                // In very narrow split windows even one cell cannot fit between the fixed actions.
                // Keep all controls reachable by scrolling the whole row there.
                val fixed = 48.dp + metrics.foldWidth + metrics.endPadding +
                    (if (fingerDrawing != null) metrics.sepWidth + metrics.actionWidth else 0.dp) +
                    (if (moreTools != null && !compact) metrics.actionWidth else 0.dp)
                if (maxWidth < fixed + metrics.toolWidth) {
                    Row(Modifier.horizontalScroll(rememberScrollState()), verticalAlignment = Alignment.CenterVertically) {
                        grip()
                        pens(metrics.toolWidth)
                        colors(metrics)
                        finger(metrics)
                        moreTools?.invoke()
                        fold(metrics.foldWidth)
                    }
                } else Row(verticalAlignment = Alignment.CenterVertically) {
                    grip()
                    // The tools and colours take what Finger, More and Fold leave (those keep 48 dp to touch).
                    BoxWithConstraints(Modifier.weight(1f, fill = false)) {
                        val toolCount = trayTools(tools, state.tool).size + if (onExcerpt != null) 1 else 0
                        val swatchCount = trayFavorites(state.lastPen, state.presets).take(if (compact) 2 else 4).size + 1
                        val fit = fitTrayMiddle(maxWidth, metrics, toolCount, swatchCount)
                        val scroll = rememberScrollState()
                        val rtl = LocalLayoutDirection.current == LayoutDirection.Rtl
                        val viewport = fit.viewport
                        val density = LocalDensity.current
                        val slotPx = with(density) { fit.toolWidth.roundToPx() }
                        // Round each cell independently, just as Row measures them at fractional densities.
                        val width = if (viewport == null) Modifier else Modifier.width(with(density) {
                            (slotPx * (viewport / fit.toolWidth).roundToInt()).toDp()
                        })
                        val moving = scroll.isScrollInProgress
                        LaunchedEffect(moving, slotPx, viewport) {
                            if (!moving && viewport != null) {
                                val nearest = (scroll.value.toFloat() / slotPx).roundToInt() * slotPx
                                if (nearest != scroll.value) scroll.scrollTo(nearest)
                            }
                        }
                        Row(
                            width.trayEndFade(scroll.canScrollForward, rtl, ink.onSurface).horizontalScroll(scroll),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            pens(fit.toolWidth)
                            colors(metrics, fit)
                        }
                    }
                    finger(metrics)
                    moreTools?.invoke()
                    fold(metrics.foldWidth)
                    Spacer(Modifier.size(width = metrics.endPadding, height = 1.dp))
                }
            }
        }
    }
}

@Composable
internal fun Swatch(
    color: String?,
    active: Boolean,
    tag: String = "lumen.color.$color",
    diameter: Dp = 24.dp,
    slotWidth: Dp = 48.dp,
    slotHeight: Dp = 48.dp,
    onClick: () -> Unit,
) {
    val label = stringResource(if (color == null) R.string.more_colors else ColorNames.of(color))
    val ink = LocalInkColors.current
    Box(
        Modifier.size(width = slotWidth, height = slotHeight).clickable(role = if (color == null) Role.Button else Role.RadioButton, onClick = onClick)
            .semantics { contentDescription = label; selected = active }
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        if (active) Spacer(Modifier.size((diameter + 6.dp).coerceAtMost(slotWidth)).border(2.dp, ink.onSurface, CircleShape))
        val fill = if (color == null) Modifier.rotate(-90f).background(LumenTrayColors.wheel, CircleShape)
        else Modifier.background(Color(InkColor.toArgb(color)), CircleShape)
        Spacer(Modifier.size(diameter).then(fill).border(1.dp, LumenTrayColors.swatchEdge, CircleShape))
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
    toolWidth: Dp = 48.dp,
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
            Modifier.size(if (dock.vertical) 68.dp else toolWidth, if (dock.vertical) 48.dp else 68.dp)
                .clipToBounds().clickable(role = Role.RadioButton, onClick = onClick)
                .semantics {
                    contentDescription = label
                    selected = active
                    if (mode != null) stateDescription = mode
                }.testTag(if (excerpt) "tool-Excerpt" else "tool-${tool.name}"),
            contentAlignment = Alignment.Center,
        ) {
            Box(Modifier.requiredSize(toolWidth, 68.dp).rotate(angle).testTag("lumen.pen"), contentAlignment = Alignment.TopCenter) {
                val size = Modifier.size(if (compact) 23.dp else 26.dp, if (compact) 56.dp else 62.dp)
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

/** Fades the trailing edge of a scrolling tray row while more slots lie past it, so the cut reads as "scroll". */
private fun Modifier.trayEndFade(more: Boolean, rtl: Boolean, opaque: Color): Modifier = if (!more) this else this
    .graphicsLayer(compositingStrategy = CompositingStrategy.Offscreen)
    .drawWithContent {
        drawContent()
        val fade = 20.dp.toPx().coerceAtMost(size.width)
        val start = if (rtl) 0f else size.width - fade
        // A mask: only the alpha counts, so any opaque colour does.
        val colors = if (rtl) listOf(Color.Transparent, opaque) else listOf(opaque, Color.Transparent)
        drawRect(Brush.horizontalGradient(colors, startX = start, endX = start + fade),
            topLeft = androidx.compose.ui.geometry.Offset(start, 0f),
            size = androidx.compose.ui.geometry.Size(fade, size.height), blendMode = BlendMode.DstIn)
    }
