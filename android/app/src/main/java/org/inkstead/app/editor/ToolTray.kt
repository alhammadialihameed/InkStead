// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.InkTokens.Motion
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool

/**
 * The pen tray (design/app-frame.md, flow 2): floating at the bottom centre. Ballpoint, fountain
 * pen, pencil, highlighter, eraser and lasso, drawn as small objects that rise when picked, then
 * three colors and the button for the pen box.
 */
@Composable
fun ToolTray(
    state: EditorState,
    compact: Boolean,
    onTool: (EditorTool) -> Unit,
    onColor: (String) -> Unit,
    onOpenPenBox: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val ink = LocalInkColors.current
    val trayLabel = stringResource(R.string.tools)
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(30.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 6.dp,
        modifier = modifier
            .height(86.dp)
            .semantics { contentDescription = trayLabel }
            .testTag("toolTray"),
    ) {
        Row(
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(if (compact) 8.dp else 14.dp),
            modifier = Modifier.padding(horizontal = if (compact) 12.dp else 20.dp),
        ) {
            EditorTool.entries.forEach { tool ->
                val color = tool.pen?.let { Color(InkColor.toArgb(state.styles.getValue(it).color)) } ?: ink.accent
                ToolButton(tool, selected = state.tool == tool, color = color, onClick = { onTool(tool) })
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp),
                modifier = Modifier
                    .height(86.dp)
                    .padding(start = 4.dp),
            ) {
                val pen = state.lastPen
                val current = state.styles.getValue(pen).color
                // On phones the colors live in the pen box only, so the tray fits.
                if (!compact) PenDefaults.trayColors(pen).forEach { c ->
                    ColorSwatch(
                        color = c,
                        selected = state.tool.pen != null && c.equals(current, ignoreCase = true),
                        onClick = { onColor(c) },
                    )
                }
                MoreColorsButton(onClick = onOpenPenBox)
            }
        }
    }
}

@Composable
private fun ToolButton(tool: EditorTool, selected: Boolean, color: Color, onClick: () -> Unit) {
    val rise by animateDpAsState(
        targetValue = if (selected) 2.dp else 16.dp,
        animationSpec = tween(Motion.medium, easing = Motion.easeOut),
        label = "toolRise",
    )
    val label = stringResource(tool.label)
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
            .testTag("tool-${tool.name}"),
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

internal val EditorTool.label: Int
    get() = when (this) {
        EditorTool.Ballpoint -> R.string.tool_ballpoint
        EditorTool.Fountain -> R.string.tool_fountain
        EditorTool.Pencil -> R.string.tool_pencil
        EditorTool.Highlighter -> R.string.tool_highlighter
        EditorTool.Eraser -> R.string.tool_eraser
        EditorTool.Lasso -> R.string.tool_lasso
    }

internal val PenTool.label: Int
    get() = when (this) {
        PenTool.Ballpoint -> R.string.tool_ballpoint
        PenTool.Fountain -> R.string.pen_type_fountain
        PenTool.Pencil -> R.string.tool_pencil
        PenTool.Highlighter -> R.string.tool_highlighter
    }

@Composable
fun ColorSwatch(color: String, selected: Boolean, onClick: () -> Unit, size: Dp = InkTokens.Size.swatch) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.color_swatch, color.take(7))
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
private fun DrawScope.drawToolGlyph(tool: EditorTool, color: Color) {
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
