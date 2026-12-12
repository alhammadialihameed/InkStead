// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.whiteboard

import androidx.compose.foundation.Canvas
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.text.style.TextOverflow
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.Json
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.rememberScrollState
import androidx.compose.ui.semantics.semantics
import org.inkstead.app.canvas.WhiteboardMath
import org.inkstead.app.ink.ViewTransform
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.AbsoluteAlignment
import androidx.compose.ui.Alignment
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import java.text.NumberFormat
import kotlin.math.roundToInt
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.inkdesign.InkEmptyState
import org.inkstead.inkdesign.InkIconButton
import org.inkstead.inkdesign.LumenSurfaces

// A whiteboard has no fixed page width. The view uses display density as its unit scale.
internal fun boardZoom(scale: Float, density: Float): Int? =
    (100f * scale / density).takeIf { it.isFinite() && it > 0f }?.roundToInt()

internal fun stepZoom(view: ViewTransform, width: Float, height: Float, density: Float, zoomIn: Boolean): ViewTransform {
    val limits = WhiteboardMath.scaleLimits(density)
    return view.zoom(if (zoomIn) 1.25f else 0.8f, width / 2, height / 2, limits.start, limits.endInclusive)
}

@Composable
internal fun EmptyBoard(modifier: Modifier) {
    // Paper can stay light in dark mode. Keep the text on its own surface without intercepting pen input.
    InkEmptyState(
        stringResource(R.string.lumen_board_empty),
        text = stringResource(R.string.lumen_board_hint),
        modifier = modifier.widthIn(max = 360.dp).background(LocalInkColors.current.surfaceRaised, RoundedCornerShape(28.dp))
            .testTag("whiteboard.empty"),
    )
}

@Composable
internal fun BoardControls(
    scale: Float,
    compact: Boolean,
    onFit: () -> Unit,
    onZoom: (Boolean) -> Unit,
    frames: @Composable () -> Unit,
    modifier: Modifier,
    minimap: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    Column(modifier, horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        if (!compact) minimap()
        Surface(
            shape = RoundedCornerShape(50),
            color = ink.surfaceSunken,
            shadowElevation = LumenSurfaces.cardShadow(ink, LocalEink.current),
        ) {
            Row(Modifier.horizontalScroll(rememberScrollState()).padding(horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                frames()
                InkIconButton(painterResource(R.drawable.ic_lumen_minus), stringResource(R.string.canvas_zoom_out), { onZoom(false) },
                    modifier = Modifier.testTag("whiteboard.zoomOut"), tint = ink.onSurface)
                boardZoom(scale, LocalDensity.current.density)?.let { percent ->
                    val value = NumberFormat.getPercentInstance(LocalConfiguration.current.locales[0]).format(percent / 100.0)
                    val spoken = stringResource(R.string.lumen_board_zoom, value)
                    Text(
                        "\u2066$value\u2069",
                        style = MaterialTheme.typography.labelLarge,
                        color = ink.onSurface,
                        modifier = Modifier.padding(horizontal = 8.dp).testTag("whiteboard.zoom")
                            .clearAndSetSemantics { contentDescription = spoken },
                    )
                }
                InkIconButton(painterResource(R.drawable.ic_plus), stringResource(R.string.canvas_zoom_in), { onZoom(true) },
                    modifier = Modifier.testTag("whiteboard.zoomIn"), tint = ink.onSurface)
                if (!compact) InkIconButton(
                    painterResource(R.drawable.ic_cv_fit), stringResource(R.string.cv_fit_content), onFit,
                    modifier = Modifier.testTag("whiteboard.fit"), tint = ink.onSurface,
                )
            }
        }

    }
}

internal fun boardBarDots(color: Color) = Modifier.drawBehind {
    val step = 24.dp.toPx()
    // Only the bands around the native paper need dots. No view or pen state is read here.
    var y = step / 2
    while (y < size.height) {
        val band = y < 112.dp.toPx() || y > size.height - 64.dp.toPx()
        var x = step / 2
        while (x < size.width) {
            if (band || x < 48.dp.toPx() || x > size.width - 48.dp.toPx()) drawCircle(color, 1.2f, Offset(x, y))
            x += step
        }
        y += step
    }
}

@Composable
internal fun BoardContext(scale: Float) {
    val percent = boardZoom(scale, LocalDensity.current.density) ?: return
    val value = NumberFormat.getPercentInstance(LocalConfiguration.current.locales[0]).format(percent / 100.0)
    Text(
        stringResource(R.string.lumen_area_whiteboard) + " · \u2066$value\u2069",
        style = MaterialTheme.typography.bodySmall, color = LocalInkColors.current.onSurfaceMuted,
        modifier = Modifier.testTag("pageContext"),
    )
}

internal fun frameName(frame: CanvasObject): String? =
    runCatching { Json.obj(frame.json)["title"] as? String }.getOrNull()?.trim()?.takeIf { it.isNotEmpty() }

@Composable
internal fun BoardLabels(frames: List<CanvasObject>, transform: ViewTransform) {
    val ink = LocalInkColors.current
    Box(Modifier.fillMaxSize(), contentAlignment = AbsoluteAlignment.TopLeft) {
        Canvas(Modifier.matchParentSize()) {
            val dash = Stroke(1.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 4.dp.toPx())))
            frames.forEach { frame ->
                drawRoundRect(
                    ink.outlineStrong, Offset(transform.toScreenX(frame.x), transform.toScreenY(frame.y)),
                    Size(frame.w * transform.scale, frame.h * transform.scale), CornerRadius(8.dp.toPx()), style = dash,
                )
            }
        }
        frames.forEach { frame ->
            val title = androidx.compose.runtime.remember(frame.json) { frameName(frame) } ?: return@forEach
            val width = with(LocalDensity.current) { (frame.w * transform.scale).toDp() }
            if (width >= 60.dp) Text(
                title,
                Modifier.absoluteOffset {
                    IntOffset(transform.toScreenX(frame.x).roundToInt(), transform.toScreenY(frame.y).roundToInt() - 21.dp.roundToPx())
                }.widthIn(max = width).background(ink.onSurface, RoundedCornerShape(50))
                    .padding(horizontal = 11.dp, vertical = 5.dp).testTag("whiteboard.frameLabel"),
                color = ink.surface, style = MaterialTheme.typography.labelSmall,
                maxLines = 1, overflow = TextOverflow.Ellipsis,
            )
        }
    }
}

@Composable
internal fun BoardActions(
    tool: EditorTool,
    connector: Boolean,
    onSelect: () -> Unit,
    onPen: () -> Unit,
    onNote: () -> Unit,
    onShape: () -> Unit,
    onConnector: () -> Unit,
    onAdd: () -> Unit,
    modifier: Modifier,
    menu: @Composable () -> Unit,
) {
    val ink = LocalInkColors.current
    Surface(modifier.testTag("whiteboard.actions"), shape = RoundedCornerShape(32.dp), color = ink.accentContainer,
        shadowElevation = LumenSurfaces.cardShadow(ink, LocalEink.current)) {
        Row(Modifier.horizontalScroll(rememberScrollState()).padding(6.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            @Composable fun action(icon: Int, label: Int, tag: String, on: Boolean, click: () -> Unit) {
                InkIconButton(
                    painterResource(icon), stringResource(label), click,
                    modifier = Modifier.background(if (on) ink.accent else ink.accentContainer, RoundedCornerShape(16.dp))
                        .semantics { if (tag != "insert" && tag != "note") selected = on }
                        .testTag("whiteboard.$tag"),
                    tint = if (on) ink.onAccent else ink.onAccentContainer,
                )
            }
            action(R.drawable.ic_lumen_pointer, R.string.tool_lasso, "select", tool == EditorTool.Lasso, onSelect)
            action(R.drawable.ic_pen, R.string.pen_box, "pen", tool.pen != null, onPen)
            action(R.drawable.ic_lumen_sticky, R.string.m12_insert_sticky, "note", false, onNote)
            action(R.drawable.ic_lumen_shapes, R.string.cv_tool_shapes, "shape", tool == EditorTool.Shapes && !connector, onShape)
            action(R.drawable.ic_lumen_arrow, R.string.cv_shape_connector, "connector", tool == EditorTool.Shapes && connector, onConnector)
            Spacer(Modifier.align(Alignment.CenterVertically).size(1.dp, 28.dp).background(ink.outlineStrong))
            Box {
                action(R.drawable.ic_plus, R.string.cv_insert, "insert", true, onAdd)
                menu()
            }
        }
    }
}
