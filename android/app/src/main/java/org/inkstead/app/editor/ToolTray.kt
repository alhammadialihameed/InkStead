// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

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
) {
    val ink = LocalInkColors.current
    val eink = LocalAppSettings.current?.display?.eink == true
    val trayLabel = stringResource(R.string.tools)
    val pen = state.lastPen
    val current = state.styles.getValue(pen).color
    // The eraser says its mode, which a tap on the active eraser switches (PEN-10).
    val eraserMode = stringResource(if (state.eraserMode == EraserMode.Precise) R.string.eraser_precise else R.string.eraser_whole)
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(30.dp),
        border = BorderStroke(if (eink) 2.dp else 1.dp, ink.outline),
        // No shadow on e-ink: gray gradients are what the panel shows worst.
        shadowElevation = if (eink) 0.dp else 6.dp,
        modifier = modifier
            .then(if (side == null) Modifier.height(86.dp) else Modifier.width(86.dp))
            .semantics { contentDescription = trayLabel }
            .testTag("toolTray"),
    ) {
        if (side != null) {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier
                    .verticalScroll(rememberScrollState())
                    .padding(vertical = 16.dp),
            ) {
                trayTools(tools, state.tool).forEach { tool ->
                    val color = tool.pen?.let { Color(InkColor.toArgb(state.styles.getValue(it).color)) } ?: ink.accent
                    // The tool lies on its side; the whole 86 × 48 dp slot takes the tap (M3 touch target).
                    ToolButton(
                        tool, selected = state.tool == tool, color = color, onClick = { onTool(tool) }, mode = eraserMode,
                        side = side,
                    )
                }
                moreTools?.invoke()
                Box(Modifier.size(width = 44.dp, height = 1.dp).background(ink.outline))
                if (!compact) PenDefaults.trayColors(pen).forEach { c ->
                    ColorSwatch(
                        color = c,
                        selected = state.tool.pen != null && c.equals(current, ignoreCase = true),
                        onClick = { onColor(c) },
                    )
                }
                MoreColorsButton(onClick = onOpenPenBox)
            }
            return@Surface
        }
        Row(
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(if (compact) 8.dp else 14.dp),
            modifier = Modifier.padding(horizontal = if (compact) 12.dp else 20.dp),
        ) {
            trayTools(tools, state.tool).forEach { tool ->
                val color = tool.pen?.let { Color(InkColor.toArgb(state.styles.getValue(it).color)) } ?: ink.accent
                ToolButton(
                    tool, selected = !extraSelected && state.tool == tool, color = color, onClick = { onTool(tool) }, mode = eraserMode,
                    modifier = if (onToolPlaced == null) Modifier else Modifier.onGloballyPositioned { onToolPlaced(tool, it.boundsInRoot().center.x) },
                )
            }
            extra?.invoke()
            moreTools?.invoke()
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier
                    .height(86.dp)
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
                if (compact) fingerDrawing?.let { (on, toggle) ->
                    Box(Modifier.size(width = 1.dp, height = 28.dp).background(ink.outline))
                    BarButton(R.drawable.ic_hand, R.string.settings_draw_finger, pressed = on, tag = "editor.fingerDrawing", onClick = toggle)
                }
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
fun ExcerptPenButton(selected: Boolean, onClick: () -> Unit) {
    val rise by animateDpAsState(
        targetValue = if (selected) 2.dp else 16.dp,
        animationSpec = Motion.select.spec(),
        label = "excerptRise",
    )
    val label = stringResource(R.string.doc_tool_excerpt)
    val teal = LocalInkColors.current.accent
    Box(
        modifier = Modifier
            .width(34.dp)
            .height(78.dp)
            .clip(RoundedCornerShape(topStart = 4.dp, topEnd = 4.dp))
            .clickable(onClick = onClick)
            .semantics {
                contentDescription = label
                role = Role.Button
                this.selected = selected
            }
            .testTag("tool-Excerpt"),
    ) {
        Canvas(
            Modifier
                .offset(y = rise)
                .size(width = 34.dp, height = 100.dp),
        ) {
            scale(size.width / 34f, size.height / 100f, pivot = Offset.Zero) {
                drawRect(hGradient(barrel, 10f, 14f), Offset(10f, 30f), Size(14f, 72f))
                drawPath(Path().apply { moveTo(11f, 30f); lineTo(12.5f, 14f); lineTo(21.5f, 14f); lineTo(23f, 30f); close() }, teal)
                drawRect(
                    teal,
                    Offset(11f, 2f),
                    Size(12f, 9f),
                    style = androidx.compose.ui.graphics.drawscope.Stroke(
                        width = 1.4f,
                        pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(2.4f, 1.8f)),
                    ),
                )
                drawRect(teal, Offset(10f, 44f), Size(14f, 3f))
            }
        }
    }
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
) {
    val rise by animateDpAsState(
        targetValue = if (selected) 2.dp else 16.dp,
        animationSpec = Motion.select.spec(),
        label = "toolRise",
    )
    val label = stringResource(tool.label)
    val touch = Modifier
        .clickable(onClick = onClick)
        .semantics {
            contentDescription = label
            role = Role.Button
            this.selected = selected
            if (tool == EditorTool.Eraser && mode != null) stateDescription = mode
        }
        .testTag("tool-${tool.name}")
    org.inkstead.app.a11y.LargeToolbarLabel(label) {
        if (side != null) {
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
                        scale(size.width / 34f, size.height / 100f, pivot = Offset.Zero) { drawToolGlyph(tool, color) }
                    }
                }
            }
        } else {
            Box(
                modifier = modifier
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
                    scale(size.width / 34f, size.height / 100f, pivot = Offset.Zero) { drawToolGlyph(tool, color) }
                }
            }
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
            .size(size + 8.dp)
            .clip(CircleShape)
            .clickable(onClick = onClick)
            .semantics {
                contentDescription = label
                role = Role.Button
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
private fun MoreColorsButton(onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.more_colors)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(InkTokens.Size.swatch + 8.dp)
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
                        listOf(Color(0xFFD62828), Color(0xFFF07F1A), Color(0xFFFFE14D), Color(0xFF2A9D4B), Color(0xFF1F5FBF), Color(0xFF7B3FB8), Color(0xFFD62828)),
                    ),
                ),
        ) {
            Box(Modifier.size(12.dp).clip(CircleShape).background(ink.surfaceRaised))
        }
    }
}

private val barrel = listOf(Color(0xFFDFE5E5), Color(0xFFFFFFFF), Color(0xFFD7DEDE))
private val metal = listOf(Color(0xFFC3CACB), Color(0xFFF3F5F5), Color(0xFFB9C1C2))
private val dark = listOf(Color(0xFF0D1719), Color(0xFF3B4A4C), Color(0xFF0B1416))
private val gold = listOf(Color(0xFFB8A674), Color(0xFFF1E6C6), Color(0xFFA8965F))
private val wood = listOf(Color(0xFFE2C79A), Color(0xFFF6E7C8), Color(0xFFD9BC8B))
private val eraserRubber = listOf(Color(0xFFE9A29A), Color(0xFFF7C4BD), Color(0xFFE39990))
private val ring = Color(0xFFB9C1C2)

private fun hGradient(colors: List<Color>, x: Float, w: Float) = Brush.horizontalGradient(colors, startX = x, endX = x + w)

/** The tray objects, in the 34 by 100 grid of the flow 2 prototype. */
internal fun DrawScope.drawToolGlyph(tool: EditorTool, color: Color) {
    when (tool) {
        EditorTool.Ballpoint -> {
            drawRect(hGradient(barrel, 10f, 14f), Offset(10f, 27f), Size(14f, 74f))
            drawPath(Path().apply { moveTo(10.5f, 27.5f); lineTo(16f, 6.5f); lineTo(18f, 6.5f); lineTo(23.5f, 27.5f); close() }, hGradient(metal, 10f, 14f))
            drawPath(Path().apply { moveTo(15.8f, 8f); lineTo(17f, 2.6f); lineTo(18.2f, 8f); close() }, color)
            drawRect(ring, Offset(10f, 26f), Size(14f, 2f))
            drawRect(color, Offset(10f, 42f), Size(14f, 3f))
            drawRect(Color.White.copy(alpha = 0.9f), Offset(12.4f, 30f), Size(1.3f, 70f))
        }
        EditorTool.Fountain -> {
            drawRect(hGradient(dark, 10f, 14f), Offset(10f, 30f), Size(14f, 71f))
            drawRect(Color(0xFF1B2729), Offset(10.8f, 24f), Size(12.4f, 7f))
            drawPath(
                Path().apply {
                    moveTo(11.5f, 25f)
                    cubicTo(11.5f, 16f, 14.5f, 8f, 17f, 2f)
                    cubicTo(19.5f, 8f, 22.5f, 16f, 22.5f, 25f)
                    close()
                },
                hGradient(gold, 11f, 12f),
            )
            drawLine(color, Offset(17f, 6f), Offset(17f, 18f), strokeWidth = 1f)
            drawCircle(color, radius = 1.4f, center = Offset(17f, 18.5f))
            drawRect(color, Offset(10f, 44f), Size(14f, 3f))
        }
        EditorTool.Pencil -> {
            drawRect(hGradient(barrel, 10f, 14f), Offset(10f, 27f), Size(14f, 74f))
            drawPath(Path().apply { moveTo(10.5f, 27.5f); lineTo(16f, 7f); lineTo(18f, 7f); lineTo(23.5f, 27.5f); close() }, hGradient(wood, 10f, 14f))
            drawPath(Path().apply { moveTo(15.4f, 9f); lineTo(17f, 2.6f); lineTo(18.6f, 9f); close() }, color)
            drawRect(color, Offset(10f, 42f), Size(14f, 3f))
            drawRect(Color.White.copy(alpha = 0.9f), Offset(12.4f, 30f), Size(1.3f, 70f))
        }
        EditorTool.Highlighter -> {
            drawRect(hGradient(barrel, 8f, 18f), Offset(8f, 30f), Size(18f, 71f))
            drawRect(hGradient(metal, 9f, 16f), Offset(9f, 18f), Size(16f, 13f))
            drawPath(Path().apply { moveTo(11f, 18.5f); lineTo(11f, 9f); lineTo(23f, 4f); lineTo(23f, 18.5f); close() }, color)
            drawRect(color, Offset(8f, 44f), Size(18f, 3f))
            drawRect(Color.White.copy(alpha = 0.9f), Offset(10.6f, 33f), Size(1.3f, 66f))
        }
        EditorTool.Eraser -> {
            drawRoundRect(hGradient(eraserRubber, 10f, 14f), Offset(10f, 5f), Size(14f, 27f), CornerRadius(4.5f))
            drawRoundRect(hGradient(barrel, 9f, 16f), Offset(9f, 25f), Size(16f, 76f), CornerRadius(3f))
            drawRect(Color(0xFFC3CACB), Offset(9f, 38f), Size(16f, 2f))
            drawRect(Color.White.copy(alpha = 0.9f), Offset(11.6f, 29f), Size(1.3f, 70f))
        }
        EditorTool.Lasso -> {
            drawRect(hGradient(barrel, 10f, 14f), Offset(10f, 27f), Size(14f, 74f))
            drawPath(Path().apply { moveTo(10.5f, 27.5f); lineTo(16f, 8.5f); lineTo(18f, 8.5f); lineTo(23.5f, 27.5f); close() }, hGradient(metal, 10f, 14f))
            drawRect(ring, Offset(10f, 26f), Size(14f, 2f))
            drawCircle(
                color,
                radius = 6.5f,
                center = Offset(17f, 11f),
                style = Stroke(width = 1.5f, pathEffect = PathEffect.dashPathEffect(floatArrayOf(2.4f, 2.2f))),
            )
            drawRect(color, Offset(10f, 42f), Size(14f, 3f))
        }
        EditorTool.Calligraphy -> {
            drawRect(hGradient(dark, 10f, 14f), Offset(10f, 30f), Size(14f, 71f))
            drawRect(Color(0xFF1B2729), Offset(10.8f, 24f), Size(12.4f, 7f))
            // A broad, flat nib.
            drawPath(Path().apply { moveTo(11f, 25f); lineTo(12f, 6f); lineTo(22f, 3f); lineTo(23f, 25f); close() }, hGradient(gold, 11f, 12f))
            drawLine(color, Offset(12f, 5.5f), Offset(22f, 2.5f), strokeWidth = 1.6f)
            drawRect(color, Offset(10f, 44f), Size(14f, 3f))
        }
        EditorTool.SoftPaint, EditorTool.Brush, EditorTool.Watercolor -> {
            drawRect(hGradient(wood, 11f, 12f), Offset(11f, 34f), Size(12f, 67f))
            drawRect(hGradient(metal, 10f, 14f), Offset(10f, 22f), Size(14f, 13f))
            val tip = Path().apply {
                moveTo(10.5f, 22.5f)
                cubicTo(10f, 14f, 14f, 6f, 17f, if (tool == EditorTool.Brush) 2f else 5f)
                cubicTo(20f, 6f, 24f, 14f, 23.5f, 22.5f)
                close()
            }
            drawPath(tip, if (tool == EditorTool.Brush) color else color.copy(alpha = if (tool == EditorTool.SoftPaint) 0.7f else 0.45f))
            drawRect(color, Offset(11f, 46f), Size(12f, 3f))
        }
        EditorTool.Tape -> {
            drawCircle(hGradient(barrel, 3f, 28f), radius = 14f, center = Offset(17f, 40f))
            drawCircle(color, radius = 14f, center = Offset(17f, 40f), style = Stroke(width = 5f))
            drawCircle(Color(0xFFC3CACB), radius = 5f, center = Offset(17f, 40f))
            drawRect(color, Offset(17f, 50f), Size(14f, 6f))
        }
        EditorTool.Shapes -> {
            drawRect(hGradient(barrel, 6f, 22f), Offset(6f, 50f), Size(22f, 51f))
            drawRect(color, Offset(6f, 60f), Size(22f, 3f))
            drawCircle(color, radius = 7f, center = Offset(12f, 26f), style = Stroke(width = 1.6f))
            drawPath(Path().apply { moveTo(21f, 10f); lineTo(29f, 24f); lineTo(13f, 24f); close() }, color, style = Stroke(width = 1.6f))
            drawRect(color, Offset(17f, 32f), Size(11f, 11f), style = Stroke(width = 1.6f))
        }
        EditorTool.Text -> {
            drawRect(hGradient(barrel, 8f, 18f), Offset(8f, 44f), Size(18f, 57f))
            drawRect(color, Offset(7f, 8f), Size(20f, 3.2f))
            drawRect(color, Offset(15.4f, 8f), Size(3.2f, 26f))
            drawRect(color, Offset(8f, 56f), Size(18f, 3f))
        }
        EditorTool.Laser -> {
            drawRoundRect(hGradient(dark, 11f, 12f), Offset(11f, 26f), Size(12f, 75f), CornerRadius(5f))
            drawCircle(color.copy(alpha = 0.25f), radius = 7f, center = Offset(17f, 14f))
            drawCircle(color, radius = 3.4f, center = Offset(17f, 14f))
            drawRect(color, Offset(15.5f, 40f), Size(3f, 6f))
        }
        EditorTool.Measure -> {
            drawRect(hGradient(barrel, 9f, 16f), Offset(9f, 6f), Size(16f, 95f))
            for (k in 0 until 9) {
                val y = 10f + k * 6f
                drawLine(Color(0xFF41494B), Offset(9f, y), Offset(if (k % 2 == 0) 17f else 13f, y), strokeWidth = 0.9f)
            }
            drawRect(color, Offset(9f, 64f), Size(16f, 3f))
        }
        EditorTool.Space -> {
            drawRect(hGradient(barrel, 10f, 14f), Offset(10f, 44f), Size(14f, 57f))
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
