// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.horizontalScroll
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.StrokeJoin
import org.inkstead.app.display.ToolbarPlacement
import org.inkstead.app.display.ToolbarSetup
import org.inkstead.app.ui.LocalAppSettings
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.EraserMode
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ui.PhoneLayout
import org.inkstead.inkdesign.ToolTrayTokens

/**
 * The pen tray (design/app-frame.md, flow 2): floating at the bottom centre. Ballpoint, fountain
 * pen, pencil, highlighter, eraser and lasso, drawn as small objects that rise when picked, then
 * three colors and the button for the pen box. Since M9 the tools are this device's choice, and
 * [side] turns the tray into a rail along the left or right edge, the pens pointing at the page.
 */
@Composable
fun ToolTray(
    state: EditorState,
    compact: Boolean,
    onTool: (EditorTool) -> Unit,
    onColor: (String) -> Unit,
    onOpenPenBox: () -> Unit,
    modifier: Modifier = Modifier,
    /** The tools on the tray; the PDF reader keeps the M1 six. */
    tools: List<EditorTool> = EditorTool.basic,
    /** Left or Right for a side rail; null for a row. */
    side: ToolbarPlacement? = null,
    /** More tray objects after the tools, such as the PDF reader's excerpt pen (flow 4). */
    extra: (@Composable () -> Unit)? = null,
    /** True while an [extra] object is the tool in hand, so no pen is raised. */
    extraSelected: Boolean = false,
    /** Told where each tool of a row sits (its centre x in root pixels), for a tip pointing at it (flow 11). */
    onToolPlaced: ((EditorTool, Float) -> Unit)? = null,
    /**
     * Draw with finger on a phone: on, and the switch. The phone's title bar has no room for it,
     * so it ends the floating tray, as the design draws it (flow 2, `e2-phone-write`; decision 13).
     */
    fingerDrawing: Pair<Boolean, () -> Unit>? = null,
    /** More tools at the end of the tools (flow 2 `e2-moretools`): the ⋯ button and its panel. */
    moreTools: (@Composable () -> Unit)? = null,
    /** Told which tools of the row did not fit and are in More tools instead (a narrow window; [TrayNarrowMode]). */
    onOverflow: (List<EditorTool>) -> Unit = {},
    /** The Lumen tray's grip (LumenArea.Notebook), first in the row or the rail; null keeps today's tray. */
    grip: (@Composable () -> Unit)? = null,
    /** The Lumen tray's shadow while it is dragged; null keeps today's 6 dp. None in e-ink either way. */
    shadow: Dp? = null,
) {
    val ink = LocalInkColors.current
    val eink = LocalAppSettings.current?.display?.eink == true
    val trayLabel = stringResource(R.string.tools)
    val pen = state.lastPen
    val current = state.styles.getValue(pen).color
    // The eraser says its mode, which a tap on the active eraser switches (PEN-10).
    val eraserMode = stringResource(if (state.eraserMode == EraserMode.Precise) R.string.eraser_precise else R.string.eraser_whole)
    // The Lumen tray (it has a grip) holds its shorter pens whole inside the card.
    val lumen = grip != null
    val thickness = if (lumen) LumenTrayPens.tray else 86.dp
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(30.dp),
        border = BorderStroke(if (eink) 2.dp else 1.dp, ink.outline),
        // No shadow on e-ink: gray gradients are what the panel shows worst.
        shadowElevation = if (eink) 0.dp else shadow ?: 6.dp,
        modifier = modifier
            .then(if (side == null) Modifier.height(thickness) else Modifier.width(thickness))
            .semantics { contentDescription = trayLabel }
            .testTag("toolTray"),
    ) {
        if (side != null) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                // With one more object the rail still fits beside the PDF on a tablet in landscape.
                verticalArrangement = Arrangement.spacedBy(if (extra != null) 2.dp else 6.dp),
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(vertical = if (grip != null) 4.dp else 16.dp),
            ) {
                grip?.invoke()
                trayTools(tools, state.tool).forEach { tool ->
                    val color = tool.pen?.let { Color(InkColor.toArgb(state.styles.getValue(it).color)) } ?: ink.accent
                    // The tool lies on its side; the whole 86 × 48 dp slot takes the tap (M3 touch target).
                    ToolButton(
                        tool, selected = !extraSelected && state.tool == tool, color = color, onClick = { onTool(tool) }, mode = eraserMode,
                        side = side, lumen = lumen,
                    )
                }
                extra?.invoke()
                Box(Modifier.size(width = 44.dp, height = 1.dp).background(ink.outline))
                if (!compact) PenDefaults.trayColors(pen).forEach { c ->
                    ColorSwatch(
                        color = c,
                        selected = state.tool.pen != null && c.equals(current, ignoreCase = true),
                        onClick = { onColor(c) },
                    )
                }
                MoreColorsButton(onClick = onOpenPenBox)
                // Flow 2 (`e2_write`): More tools comes last, after the colors.
                moreTools?.invoke()
            }
            return@Surface
        }
        val rowTools = trayTools(tools, state.tool)
        val toolButton: @Composable (EditorTool) -> Unit = { tool ->
            val color = tool.pen?.let { Color(InkColor.toArgb(state.styles.getValue(it).color)) } ?: ink.accent
            ToolButton(
                tool, selected = !extraSelected && state.tool == tool, color = color, onClick = { onTool(tool) }, mode = eraserMode,
                lumen = lumen,
                modifier = if (onToolPlaced == null) Modifier else Modifier.onGloballyPositioned { onToolPlaced(tool, it.boundsInRoot().center.x) },
            )
        }
        // Everything after the tools: the extra objects, More tools on a phone, the colors and Draw with finger.
        val tail: @Composable () -> Unit = {
            extra?.invoke()
            // A phone's floating tray has no room for More tools after the colors; it keeps its place after the tools.
            if (compact) moreTools?.invoke()
            Row(
                verticalAlignment = Alignment.CenterVertically,
                // 48 dp swatches carry their own gap (M3 sizes, 4.1).
                horizontalArrangement = Arrangement.spacedBy(0.dp),
                modifier = Modifier
                    .height(thickness)
                    .padding(start = 4.dp),
            ) {
                // On phones the colors live in the pen box only, so the tray fits.
                if (!compact) PenDefaults.trayColors(pen).forEach { c ->
                    ColorSwatch(
                        color = c,
                        selected = state.tool.pen != null && c.equals(current, ignoreCase = true),
                        onClick = { onColor(c) },
                    )
                }
                MoreColorsButton(onClick = onOpenPenBox)
                // Flow 2 (`e2_write`): More tools comes last, after the colors.
                if (!compact) moreTools?.invoke()
                if (compact) fingerDrawing?.let { (on, toggle) ->
                    Box(Modifier.size(width = 1.dp, height = 28.dp).background(ink.outline))
                    BarButton(R.drawable.ic_hand, R.string.settings_draw_finger, pressed = on, tag = "editor.fingerDrawing", onClick = toggle)
                }
            }
        }
        val ends = Modifier.padding(start = if (grip != null) 0.dp else if (compact) 12.dp else 20.dp, end = if (compact) 12.dp else 20.dp)
        // The Lumen grip comes first, outside the row's own fitting and scrolling.
        Row(verticalAlignment = Alignment.CenterVertically) {
        grip?.invoke()
        if (TrayNarrowMode.current == TrayNarrowMode.More && moreTools != null) {
            // Phase 5 (M3 sizes): every control keeps 48 dp; the last tools that don't fit move into More tools.
            TrayFitRow(rowTools, onOverflow, ends, toolButton, tail)
        } else {
            LaunchedEffect(Unit) { onOverflow(emptyList()) }
            Row(
                verticalAlignment = Alignment.Bottom,
                horizontalArrangement = Arrangement.spacedBy(0.dp),
                // `scroll`: the row scrolls sideways when it doesn't fit.
                modifier = ends.horizontalScroll(rememberScrollState()),
            ) {
                rowTools.forEach { toolButton(it) }
                tail()
            }
        }
        }
    }
}

/**
 * How the tray's row fits a window too narrow for it (Ali's open question, 28 Nov, as on Apple). `More`: the last tools
 * move into More tools until the row fits (HIG and Material toolbars). `Scroll`: the row scrolls sideways. Debug and
 * performance builds pick one with the launch extra `tray.narrowMode` (more or scroll); every other build uses More.
 */
enum class TrayNarrowMode {
    More,
    Scroll,
    ;

    companion object {
        @Volatile
        var current: TrayNarrowMode = More
    }
}

/**
 * The tray's row with every control at its full size: [tail] (colors, More tools, Draw with finger) is measured first,
 * then as many of [tools] as fit before it, each in its 48 dp slot. The rest go to [onOverflow], for More tools.
 */
@Composable
private fun TrayFitRow(
    tools: List<EditorTool>,
    onOverflow: (List<EditorTool>) -> Unit,
    modifier: Modifier,
    button: @Composable (EditorTool) -> Unit,
    tail: @Composable () -> Unit,
) {
    val report by rememberUpdatedState(onOverflow)
    androidx.compose.ui.layout.SubcomposeLayout(modifier) { constraints ->
        val free = androidx.compose.ui.unit.Constraints(maxHeight = constraints.maxHeight)
        val tailParts = subcompose("tail") { tail() }.map { it.measure(free) }
        val tailWidth = tailParts.sumOf { it.width }
        val slot = InkTokens.Size.hitTarget.roundToPx()
        var shown = tools.size
        while (shown > 0 && shown * slot + tailWidth > constraints.maxWidth) shown--
        report(tools.drop(shown))
        val toolParts = subcompose("tools-$shown") { tools.take(shown).forEach { button(it) } }.map { it.measure(free) }
        val height = maxOf(toolParts.maxOfOrNull { it.height } ?: 0, tailParts.maxOfOrNull { it.height } ?: 0)
            .coerceIn(constraints.minHeight, constraints.maxHeight)
        val width = (toolParts.sumOf { it.width } + tailWidth).coerceIn(constraints.minWidth, constraints.maxWidth)
        layout(width, height) {
            var x = 0
            for (p in toolParts) {
                p.placeRelative(x, height - p.height)
                x += p.width
            }
            // Bottom-aligned, as the row was; the colors' own row is the tray's full height.
            for (p in tailParts) {
                p.placeRelative(x, height - p.height)
                x += p.width
            }
        }
    }
}

/** The tool's id in the core's toolbar layout (M9). */
val EditorTool.toolbarId: String
    get() = when (this) {
        EditorTool.SoftPaint -> "softpaint"
        else -> name.lowercase()
    }

/**
 * The tray's tools from this device's toolbar layout (M9): without the canvas only the M1 tools
 * work; phones keep at most seven so the tray fits.
 */
fun trayToolsFor(setup: ToolbarSetup?, hasCanvas: Boolean, compact: Boolean): List<EditorTool> {
    if (setup == null) return if (hasCanvas) canvasTrayTools(compact) else EditorTool.basic
    val tools = setup.tools
        .mapNotNull { id -> EditorTool.entries.firstOrNull { it.toolbarId == id } }
        .filter { hasCanvas || it in EditorTool.basic }
        .let { if (compact) it.take(PhoneLayout.MAX_TOOLS) else it }
    return tools.ifEmpty { EditorTool.basic }
}

/**
 * The excerpt pen in the reader's tray (flow 4, Read A1): a teal marker with a dashed square at
 * its tip, raised while it is in hand.
 */
@Composable
fun ExcerptPenButton(selected: Boolean, side: ToolbarPlacement? = null, lumen: Boolean = false, onClick: () -> Unit) {
    val rise by animateDpAsState(
        targetValue = if (selected) 2.dp else if (lumen) LumenTrayPens.lowered else 16.dp,
        animationSpec = Motion.select.spec(),
        label = "excerptRise",
    )
    val label = stringResource(R.string.doc_tool_excerpt)
    val teal = LocalInkColors.current.accent
    val look = trayLook(LocalInkColors.current)
    val touch = Modifier
        .clickable(onClick = onClick)
        .semantics {
            contentDescription = label
            role = Role.Button
            this.selected = selected
        }
        .testTag("tool-Excerpt")
    if (lumen) {
        LumenPenSlot(side, rise, touch, Modifier) { drawExcerptGlyph(look, teal) }
        return
    }
    Box(
        modifier = Modifier
            .width(34.dp)
            .height(78.dp)
            .clip(RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp))
            .then(touch),
    ) {
        Canvas(
            Modifier
                .offset(y = rise)
                .size(width = 34.dp, height = 100.dp),
        ) {
            scale(size.width / 34f, size.height / 100f, pivot = Offset.Zero) { drawExcerptGlyph(look, teal) }
        }
    }
}

private fun DrawScope.drawExcerptGlyph(look: TrayLook, color: Color) {
    nib(look, Path().apply { moveTo(8f, 30f); lineTo(9.5f, 14f); lineTo(24.5f, 14f); lineTo(26f, 30f); close() }, color)
    barrel(look, 28f)
    drawRect(
        color,
        Offset(11f, 2f),
        Size(12f, 9f),
        style = androidx.compose.ui.graphics.drawscope.Stroke(
            width = 1.4f,
            pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(2.4f, 1.8f)),
        ),
    )
    band(color, 28f)
}

@Composable
private fun ToolButton(
    tool: EditorTool,
    selected: Boolean,
    color: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    mode: String? = null,
    side: ToolbarPlacement? = null,
    lumen: Boolean = false,
) {
    val rise by animateDpAsState(
        targetValue = if (selected) 2.dp else if (lumen) LumenTrayPens.lowered else 16.dp,
        animationSpec = Motion.select.spec(),
        label = "toolRise",
    )
    val label = stringResource(tool.label)
    val look = trayLook(LocalInkColors.current)
    val touch = Modifier
        .clickable(onClick = onClick)
        .semantics {
            contentDescription = label
            // One pen in hand at a time: the tools are radios (flow 2, `e2_write`).
            role = Role.RadioButton
            this.selected = selected
            if (tool == EditorTool.Eraser && mode != null) stateDescription = mode
        }
        .testTag("tool-${tool.name}")
    org.inkstead.app.a11y.LargeToolbarLabel(label) {
        if (lumen) {
            LumenPenSlot(side, rise, touch, modifier) { drawToolGlyph(tool, color, look) }
        } else if (side != null) {
            // In the upright tray beside the page the pen lies on its side, its tip toward the page; the slot
            // around it takes the tap.
            Box(contentAlignment = Alignment.Center, modifier = modifier.size(width = 86.dp, height = 48.dp).then(touch)) {
                Box(
                    Modifier
                        .requiredSize(width = 34.dp, height = 78.dp)
                        .rotate(if (side == ToolbarPlacement.Left) 90f else -90f)
                        .clip(RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp)),
                ) {
                    Canvas(Modifier.offset(y = rise).size(width = 34.dp, height = 100.dp)) {
                        scale(size.width / 34f, size.height / 100f, pivot = Offset.Zero) { drawToolGlyph(tool, color, look) }
                    }
                }
            }
        } else {
            // Phase 5 (M3 sizes, 4.2): a 48 dp wide slot takes the tap; the pen stays 34 dp wide inside it.
            Box(contentAlignment = Alignment.BottomCenter, modifier = modifier.width(InkTokens.Size.hitTarget).height(78.dp).then(touch)) {
                Box(Modifier.width(34.dp).height(78.dp).clip(RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp))) {
                    Canvas(
                        Modifier
                            .offset(y = rise)
                            .size(width = 34.dp, height = 100.dp),
                    ) {
                        scale(size.width / 34f, size.height / 100f, pivot = Offset.Zero) { drawToolGlyph(tool, color, look) }
                    }
                }
            }
        }
    }
}

/**
 * The pens' size in the Lumen tray (board pen.js `tray`, as on the iPad): shorter pens that end inside the card, so
 * none reaches its edge in any dock. The classic tray keeps its 86 dp pens running off its bottom edge.
 */
internal object LumenTrayPens {
    /** The row's height, and the side rail's width. */
    val tray: Dp = 68.dp

    /** A pen's slot along the pen; the room left over in [tray] is above a lowered pen's tip. */
    val slot: Dp = 60.dp

    /** The pen as drawn, and its length in the slot. */
    val width: Dp = 26.dp
    val length: Dp = 52.dp

    /** Between the pen's end and the card's edge. */
    val inset: Dp = 8.dp

    /** How far a pen not in hand sits lowered. */
    val lowered: Dp = 12.dp
}

/**
 * One pen in the Lumen tray: [LumenTrayPens.width] wide, [LumenTrayPens.length] long and rounded at its end, inside a
 * slot that takes the tap. In a side rail ([side]) the pen lies on its side, its tip toward the page.
 */
@Composable
private fun LumenPenSlot(side: ToolbarPlacement?, rise: Dp, touch: Modifier, modifier: Modifier, glyph: DrawScope.() -> Unit) {
    val pen = RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp, bottomStart = 8.dp, bottomEnd = 8.dp)
    val drawn: @Composable () -> Unit = {
        Canvas(Modifier.offset(y = rise).size(width = LumenTrayPens.width, height = LumenTrayPens.width * (100f / 34f))) {
            scale(size.width / 34f, size.height / 100f, pivot = Offset.Zero) { glyph() }
        }
    }
    if (side != null) {
        Box(contentAlignment = Alignment.Center, modifier = modifier.size(width = LumenTrayPens.tray, height = InkTokens.Size.hitTarget).then(touch)) {
            Box(
                Modifier
                    .requiredSize(width = LumenTrayPens.width, height = LumenTrayPens.length)
                    .rotate(if (side == ToolbarPlacement.Left) 90f else -90f)
                    .clip(pen)
                    .testTag("lumen.pen"),
            ) { drawn() }
        }
    } else {
        Box(
            contentAlignment = Alignment.BottomCenter,
            modifier = modifier.width(InkTokens.Size.hitTarget).height(LumenTrayPens.slot).then(touch).padding(bottom = LumenTrayPens.inset),
        ) {
            Box(Modifier.size(width = LumenTrayPens.width, height = LumenTrayPens.length).clip(pen).testTag("lumen.pen")) { drawn() }
        }
    }
}

/**
 * The tray shows the pens of the M1 tray; a calligraphy pen, SoftPaint or brush picked in the pen
 * box takes the fountain pen's place while it is the current pen (PEN-28).
 */
internal fun trayTools(tools: List<EditorTool>, current: EditorTool): List<EditorTool> =
    if (current in extraPens && current !in tools) tools.map { if (it == EditorTool.Fountain) current else it } else tools

private val extraPens = setOf(EditorTool.Calligraphy, EditorTool.SoftPaint, EditorTool.Brush, EditorTool.Watercolor)

internal val EditorTool.label: Int
    get() = when (this) {
        EditorTool.Ballpoint -> R.string.tool_ballpoint
        EditorTool.Fountain -> R.string.tool_fountain
        EditorTool.Pencil -> R.string.tool_pencil
        EditorTool.Highlighter -> R.string.tool_highlighter
        EditorTool.Eraser -> R.string.tool_eraser
        EditorTool.Lasso -> R.string.tool_lasso
        EditorTool.Calligraphy -> R.string.cv_tool_calligraphy
        EditorTool.SoftPaint -> R.string.cv_tool_softpaint
        EditorTool.Brush -> R.string.cv_tool_brush
        EditorTool.Tape -> R.string.cv_tool_tape
        EditorTool.Watercolor -> R.string.cv_tool_watercolor
        EditorTool.Shapes -> R.string.cv_tool_shapes
        EditorTool.Text -> R.string.cv_tool_text
        EditorTool.Laser -> R.string.cv_tool_laser
        EditorTool.Measure -> R.string.cv_tool_measure
        EditorTool.Space -> R.string.cv_tool_space
    }

internal val PenTool.label: Int
    get() = when (this) {
        PenTool.Ballpoint -> R.string.tool_ballpoint
        PenTool.Fountain -> R.string.pen_type_fountain
        PenTool.Pencil -> R.string.tool_pencil
        PenTool.Highlighter -> R.string.tool_highlighter
        PenTool.Calligraphy -> R.string.cv_tool_calligraphy
        PenTool.SoftPaint -> R.string.cv_tool_softpaint
        PenTool.Brush -> R.string.cv_tool_brush
        PenTool.Tape -> R.string.cv_tool_tape
        PenTool.Watercolor -> R.string.cv_tool_watercolor
    }

@Composable
fun ColorSwatch(color: String, selected: Boolean, onClick: () -> Unit, size: Dp = InkTokens.Size.swatch) {
    val ink = LocalInkColors.current
    val label = stringResource(org.inkstead.app.a11y.ColorNames.of(color))
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            // Phase 5 (M3 sizes, 4.1): a 48 dp touch box; the dot keeps its size.
            .size(maxOf(size + 8.dp, InkTokens.Size.hitTarget))
            .clip(CircleShape)
            .clickable(onClick = onClick)
            .semantics {
                contentDescription = label
                role = Role.RadioButton
                this.selected = selected
            },
    ) {
        Box(
            Modifier
                .size(size)
                .then(if (selected) Modifier.border(2.dp, ink.accent, CircleShape).padding(4.dp) else Modifier)
                .clip(CircleShape)
                .background(Color(InkColor.toArgb(color)))
                .border(1.dp, ink.outline, CircleShape),
        )
    }
}

@Composable
internal fun MoreColorsButton(onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.more_colors)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(maxOf(InkTokens.Size.swatch + 8.dp, InkTokens.Size.hitTarget))
            .clip(CircleShape)
            .clickable(onClick = onClick)
            .semantics {
                contentDescription = label
                role = Role.Button
            }
            .testTag("openPenBox"),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(InkTokens.Size.swatch)
                .clip(CircleShape)
                .background(
                    Brush.sweepGradient(
                        InkTokens.Ink.run { listOf(inkRed, inkOrange, hlYellow, inkGreen, inkBlue, inkPurple, inkRed) },
                    ),
                ),
        ) {
            Box(Modifier.size(12.dp).clip(CircleShape).background(ink.surfaceRaised))
        }
    }
}

/** The tray's own colors for the pens (tool-tray.json): the barrel, its edge and the eraser's rubber. */
internal class TrayLook(val barrel: Color, val edge: Color, val rubber: Color)

internal fun trayLook(ink: InkTokens.Colors) = TrayLook(ToolTrayTokens.barrel(ink), ToolTrayTokens.penEdge(ink), ToolTrayTokens.highlight(ink))

private const val EDGE = 1.4f

/** A barrel in the page color with its edge, from [top] to the bottom of the slot. */
private fun DrawScope.barrel(look: TrayLook, top: Float, x: Float = 7f, w: Float = 20f, corner: Float = 4f) {
    drawRoundRect(look.barrel, Offset(x, top), Size(w, 104f - top), CornerRadius(corner))
    drawRoundRect(look.edge, Offset(x, top), Size(w, 104f - top), CornerRadius(corner), style = Stroke(EDGE))
}

/** The ink band at the top of a barrel. */
private fun DrawScope.band(color: Color, top: Float, x: Float = 7f, w: Float = 20f) = drawRect(color, Offset(x, top), Size(w, 7f))

/** A shape in the barrel color with the pen's edge (a cone, a cap). */
private fun DrawScope.part(look: TrayLook, path: Path) {
    drawPath(path, look.barrel)
    drawPath(path, look.edge, style = Stroke(EDGE, join = StrokeJoin.Round))
}

/** A tip or nib in the ink, with the pen's edge. */
private fun DrawScope.nib(look: TrayLook, path: Path, color: Color) {
    drawPath(path, color)
    drawPath(path, look.edge, style = Stroke(EDGE, join = StrokeJoin.Round))
}

/**
 * The tray objects as tool-tray.json draws them: flat barrels in the page color with the outline-strong edge, the
 * tip and band in the pen's ink (the owner chose the design's pens on 2026-11-24). A 34 by 100 grid, as before.
 */
internal fun DrawScope.drawToolGlyph(tool: EditorTool, color: Color, look: TrayLook) {
    when (tool) {
        EditorTool.Ballpoint -> {
            part(look, Path().apply { moveTo(10f, 30f); lineTo(17f, 9f); lineTo(24f, 30f); close() })
            drawPath(Path().apply { moveTo(15.4f, 14f); lineTo(17f, 8f); lineTo(18.6f, 14f); close() }, color)
            barrel(look, 28f); band(color, 28f)
        }
        EditorTool.Pencil -> {
            part(look, Path().apply { moveTo(10f, 30f); lineTo(17f, 8f); lineTo(24f, 30f); close() })
            drawPath(Path().apply { moveTo(14.6f, 16f); lineTo(17f, 7.5f); lineTo(19.4f, 16f); close() }, color)
            barrel(look, 28f, corner = 1f); band(color, 28f)
        }
        EditorTool.Fountain -> {
            nib(look, Path().apply { moveTo(9f, 30f); cubicTo(9f, 19f, 17f, 4f, 17f, 4f); cubicTo(17f, 4f, 25f, 19f, 25f, 30f); close() }, color)
            drawLine(look.barrel, Offset(17f, 10f), Offset(17f, 24f), strokeWidth = EDGE)
            barrel(look, 28f); band(color, 28f)
        }
        EditorTool.Calligraphy -> {
            nib(look, Path().apply { moveTo(9f, 30f); lineTo(10f, 9f); lineTo(24f, 5f); lineTo(25f, 30f); close() }, color)
            barrel(look, 28f); band(color, 28f)
        }
        EditorTool.Highlighter -> {
            nib(look, Path().apply { moveTo(8f, 30f); lineTo(8f, 14f); lineTo(26f, 7f); lineTo(26f, 30f); close() }, color)
            barrel(look, 28f); band(color, 28f)
        }
        EditorTool.Eraser -> {
            drawRoundRect(look.rubber, Offset(7f, 9f), Size(20f, 24f), CornerRadius(6f))
            drawRoundRect(look.edge, Offset(7f, 9f), Size(20f, 24f), CornerRadius(6f), style = Stroke(EDGE))
            barrel(look, 28f)
        }
        EditorTool.Lasso -> {
            drawOval(color, Offset(5f, 7f), Size(24f, 16f), style = Stroke(width = 2.6f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(4f, 3f))))
            barrel(look, 28f); band(color, 28f)
        }
        EditorTool.SoftPaint, EditorTool.Brush, EditorTool.Watercolor -> {
            part(look, Path().apply { moveTo(9f, 34f); lineTo(9f, 24f); lineTo(25f, 24f); lineTo(25f, 34f); close() })
            val tip = Path().apply {
                moveTo(9.5f, 24f)
                when (tool) {
                    // Brush: a pointed tip; Soft paint: a round one; Watercolor: a wide wet one.
                    EditorTool.Brush -> { cubicTo(9f, 15f, 14f, 6f, 17f, 2f); cubicTo(20f, 6f, 25f, 15f, 24.5f, 24f) }
                    EditorTool.SoftPaint -> { cubicTo(9f, 10f, 25f, 10f, 24.5f, 24f) }
                    else -> { cubicTo(6f, 14f, 13f, 5f, 17f, 5f); cubicTo(21f, 5f, 28f, 14f, 24.5f, 24f) }
                }
                close()
            }
            nib(look, tip, color)
            barrel(look, 34f, x = 9f, w = 16f); band(color, 46f, x = 9f, w = 16f)
        }
        EditorTool.Tape -> {
            drawCircle(look.barrel, radius = 14f, center = Offset(17f, 40f))
            drawCircle(color, radius = 11.5f, center = Offset(17f, 40f), style = Stroke(width = 5f))
            drawCircle(look.edge, radius = 14f, center = Offset(17f, 40f), style = Stroke(EDGE))
            drawCircle(look.edge, radius = 5f, center = Offset(17f, 40f), style = Stroke(EDGE))
            drawRect(color, Offset(17f, 50f), Size(14f, 6f))
        }
        EditorTool.Shapes -> {
            barrel(look, 50f, x = 6f, w = 22f); band(color, 50f, x = 6f, w = 22f)
            drawCircle(color, radius = 7f, center = Offset(12f, 26f), style = Stroke(width = 1.6f))
            drawPath(Path().apply { moveTo(21f, 10f); lineTo(29f, 24f); lineTo(13f, 24f); close() }, color, style = Stroke(width = 1.6f))
            drawRect(color, Offset(17f, 32f), Size(11f, 11f), style = Stroke(width = 1.6f))
        }
        EditorTool.Text -> {
            barrel(look, 44f, x = 8f, w = 18f); band(color, 44f, x = 8f, w = 18f)
            drawRect(color, Offset(7f, 8f), Size(20f, 3.2f))
            drawRect(color, Offset(15.4f, 8f), Size(3.2f, 26f))
        }
        EditorTool.Laser -> {
            drawCircle(color, radius = 7f, center = Offset(17f, 14f), style = Stroke(EDGE))
            drawCircle(color, radius = 3.4f, center = Offset(17f, 14f))
            barrel(look, 26f, x = 11f, w = 12f, corner = 6f); band(color, 36f, x = 11f, w = 12f)
        }
        EditorTool.Measure -> {
            barrel(look, 6f, x = 9f, w = 16f)
            for (k in 0 until 9) {
                val y = 10f + k * 6f
                drawLine(look.edge, Offset(9f, y), Offset(if (k % 2 == 0) 17f else 13f, y), strokeWidth = 0.9f)
            }
            band(color, 64f, x = 9f, w = 16f)
        }
        EditorTool.Space -> {
            barrel(look, 44f, x = 10f, w = 14f); band(color, 44f, x = 10f, w = 14f)
            drawLine(color, Offset(4f, 6f), Offset(30f, 6f), strokeWidth = 1.6f)
            drawLine(color, Offset(4f, 34f), Offset(30f, 34f), strokeWidth = 1.6f)
            drawLine(color, Offset(17f, 10f), Offset(17f, 30f), strokeWidth = 1.6f)
            drawPath(Path().apply { moveTo(13f, 14f); lineTo(17f, 9.5f); lineTo(21f, 14f) }, color, style = Stroke(width = 1.6f))
            drawPath(Path().apply { moveTo(13f, 26f); lineTo(17f, 30.5f); lineTo(21f, 26f) }, color, style = Stroke(width = 1.6f))
        }
    }
}

/** A short separator for rows in the pen box and title bar. */
@Composable
fun BarDivider() {
    Spacer(
        Modifier
            .width(1.dp)
            .height(24.dp)
            .background(LocalInkColors.current.outline),
    )
}
