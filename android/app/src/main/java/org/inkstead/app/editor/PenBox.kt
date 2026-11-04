// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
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
import androidx.compose.ui.graphics.StrokeCap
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
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.EraserMode
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenPreset
import org.inkstead.app.ink.PenTool
import java.util.Locale
import kotlin.math.abs

/** Actions of the pen box; the screen passes the controller's methods. */
class PenBoxActions(
    val onPreset: (PenPreset) -> Unit,
    val onSavePreset: () -> Unit,
    val onDeletePreset: (String) -> Unit,
    val onPenType: (PenTool) -> Unit,
    val onWidth: (Float) -> Unit,
    val onColor: (String) -> Unit,
    val onEraserMode: (EraserMode) -> Unit,
    val onEraserSize: (Float) -> Unit,
    val onClose: () -> Unit,
)

/** Width in pt shown in mm with one or two decimals. */
internal fun mmLabel(pt: Float): String {
    val mm = pt / PenDefaults.PT_PER_MM
    val text = String.format(Locale.ROOT, if (mm < 1f) "%.2f" else "%.1f", mm)
    return text.trimEnd('0').trimEnd('.')
}

/**
 * The pen box (PEN-08, PEN-09): presets on top, then the pen type, widths with a slider, and the
 * color row. With the eraser active it shows the eraser mode and size instead.
 */
@Composable
fun PenBox(
    state: EditorState,
    actions: PenBoxActions,
    modifier: Modifier = Modifier,
    /** The M4 pens (calligraphy, SoftPaint, brush); the PDF reader keeps the M1 four. */
    extraPens: Boolean = false,
) {
    val ink = LocalInkColors.current
    val title = stringResource(R.string.pen_box)
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(22.dp),
        border = BorderStroke(1.dp, ink.outline),
        shadowElevation = 8.dp,
        modifier = modifier
            .widthIn(max = 620.dp)
            .semantics { contentDescription = title }
            .testTag("penBox"),
    ) {
        Column(
            verticalArrangement = Arrangement.spacedBy(14.dp),
            modifier = Modifier.padding(horizontal = 18.dp, vertical = 16.dp),
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(title, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                Text(stringResource(R.string.pen_box_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                Spacer(Modifier.weight(1f))
                IconButton(onClick = actions.onClose) {
                    Icon(painterResource(R.drawable.ic_close), contentDescription = stringResource(R.string.close), tint = ink.onSurface)
                }
            }
            PresetRow(state, actions)
            HorizontalDivider(color = ink.outline)
            if (state.tool == EditorTool.Eraser) EraserSettings(state, actions) else PenSettings(state, actions, extraPens)
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun PresetRow(state: EditorState, actions: PenBoxActions) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (state.presets.isEmpty()) {
            Text(stringResource(R.string.no_presets), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.weight(1f))
        } else {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.weight(1f)) {
                items(state.presets, key = { it.id }) { preset ->
                    var menu by remember { mutableStateOf(false) }
                    val on = preset.id == state.activePresetId
                    Box {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            modifier = Modifier
                                .width(68.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(if (on) ink.accentContainer.copy(alpha = 0.3f) else ink.surface)
                                .then(if (on) Modifier.border(2.dp, ink.accent, RoundedCornerShape(12.dp)) else Modifier)
                                .combinedClickable(onClick = { actions.onPreset(preset) }, onLongClick = { menu = true })
                                .semantics { role = Role.Button; selected = on }
                                .padding(vertical = 6.dp),
                        ) {
                            StrokeSample(preset.style.color, preset.style.width, preset.style.tool, Modifier.size(width = 52.dp, height = 22.dp))
                            Text(preset.name, style = MaterialTheme.typography.labelMedium, color = ink.onSurface, maxLines = 1)
                        }
                        InkDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                            DropdownMenuItem(
                                text = { Text(stringResource(R.string.delete_preset)) },
                                onClick = { menu = false; actions.onDeletePreset(preset.id) },
                            )
                        }
                    }
                }
            }
        }
        val saveLabel = stringResource(R.string.save_current_pen)
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(width = 52.dp, height = 52.dp)
                .clip(RoundedCornerShape(12.dp))
                .border(1.5.dp, ink.outlineStrong.copy(alpha = 0.5f), RoundedCornerShape(12.dp))
                .clickable(onClick = actions.onSavePreset)
                .semantics { contentDescription = saveLabel; role = Role.Button },
        ) {
            Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted)
        }
    }
}

@Composable
private fun PenSettings(state: EditorState, actions: PenBoxActions, extraPens: Boolean) {
    val ink = LocalInkColors.current
    val pen = state.lastPen
    val style = state.styles.getValue(pen)
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier.horizontalScroll(rememberScrollState()),
    ) {
        // The pen's name before its kinds, as in the prototype (flow 2, Pen settings).
        Text(
            stringResource(pen.label),
            style = MaterialTheme.typography.titleSmall,
            color = ink.onSurface,
            maxLines = 2,
            modifier = Modifier.width(110.dp),
        )
        PenTool.entries.filter { it != PenTool.Tape && (extraPens || it.ordinal <= PenTool.Highlighter.ordinal) }.forEach { t ->
            Chip(stringResource(t.label), selected = t == pen, onClick = { actions.onPenType(t) })
        }
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        PenDefaults.widthOptions(pen).forEach { w ->
            val on = abs(w - style.width) < 0.05f
            val label = stringResource(R.string.width_option, mmLabel(w))
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(width = 56.dp, height = 48.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (on) ink.onSurface else ink.surface)
                    .clickable(onClick = { actions.onWidth(w) })
                    .semantics { contentDescription = label; role = Role.Button; selected = on },
            ) {
                val dark = isSystemInDarkTheme()
                val c = if (on) ink.surfaceRaised else Color(InkColor.toArgb(style.color))
                    .let { if (dark && isDarkNeutral(it)) ink.inkDisplayCap else it }
                // The prototype's wave, in a 40 by 30 box.
                Canvas(Modifier.size(width = 36.dp, height = 26.dp)) {
                    val px = (w * 1.6f).coerceIn(1.5f, 16f) * density / 2
                    val k = size.width / 40f
                    val wave = androidx.compose.ui.graphics.Path().apply {
                        moveTo(5f * k, 22f * k)
                        cubicTo(9f * k, 8f * k, 15f * k, 6f * k, 17f * k, 16f * k)
                        cubicTo(19f * k, 26f * k, 23f * k, 28f * k, 27f * k, 18f * k)
                        cubicTo(31f * k, 8f * k, 33f * k, 8f * k, 35f * k, 12f * k)
                    }
                    drawPath(wave, c, style = androidx.compose.ui.graphics.drawscope.Stroke(width = px, cap = StrokeCap.Round))
                }
            }
        }
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(Spacing.s3)) {
        val range = PenDefaults.widthRange(pen)
        Text(stringResource(R.string.width), style = MaterialTheme.typography.bodyMedium, color = ink.onSurface)
        Slider(
            value = style.width.coerceIn(range),
            onValueChange = { actions.onWidth(it) },
            valueRange = range,
            colors = SliderDefaults.colors(thumbColor = ink.accent, activeTrackColor = ink.accent, inactiveTrackColor = ink.surfaceSunken),
            modifier = Modifier
                .weight(1f)
                .testTag("widthSlider"),
        )
        Text(
            stringResource(R.string.width_mm, mmLabel(style.width)),
            style = MaterialTheme.typography.bodyMedium,
            color = ink.onSurfaceMuted,
            modifier = Modifier.widthIn(min = 56.dp),
        )
    }
    StrokeSample(style.color, style.width, style.tool, Modifier.fillMaxWidth().height(28.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        PenDefaults.paletteFor(pen).forEach { c ->
            ColorSwatch(c, selected = c.equals(style.color, ignoreCase = true), onClick = { actions.onColor(c) })
        }
    }
}

@Composable
private fun EraserSettings(state: EditorState, actions: PenBoxActions) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Chip(stringResource(R.string.eraser_precise), state.eraserMode == EraserMode.Precise) { actions.onEraserMode(EraserMode.Precise) }
        Chip(stringResource(R.string.eraser_whole), state.eraserMode == EraserMode.WholeStroke) { actions.onEraserMode(EraserMode.WholeStroke) }
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        PenDefaults.eraserSizes.forEach { d ->
            val on = abs(d - state.eraserSize) < 0.05f
            val label = stringResource(R.string.eraser_size, mmLabel(d))
            Box(
                contentAlignment = Alignment.Center,
                modifier = Modifier
                    .size(width = 56.dp, height = 48.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(if (on) ink.onSurface else ink.surface)
                    .clickable(onClick = { actions.onEraserSize(d) })
                    .semantics { contentDescription = label; role = Role.Button; selected = on },
            ) {
                val c = if (on) ink.surfaceRaised else ink.onSurface
                Canvas(Modifier.size(28.dp)) {
                    drawCircle(c, radius = (d / PenDefaults.PT_PER_MM).coerceIn(2f, 12f) * density, style = androidx.compose.ui.graphics.drawscope.Stroke(1.5f * density))
                }
            }
        }
    }
}

@Composable
private fun Chip(label: String, selected: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    Text(
        text = label,
        style = MaterialTheme.typography.labelLarge,
        color = if (selected) ink.onAccentContainer else ink.onSurface,
        modifier = Modifier
            .clip(RoundedCornerShape(999.dp))
            .background(if (selected) ink.accentContainer else ink.surfaceRaised)
            .border(1.dp, if (selected) ink.accentContainer else ink.outline, RoundedCornerShape(999.dp))
            .clickable(onClick = onClick)
            .semantics { role = Role.Button; this.selected = selected }
            .padding(horizontal = 12.dp, vertical = 7.dp),
    )
}

/** A short wavy line in a pen's color and width, for presets and the width preview. */
@Composable
fun StrokeSample(color: String, width: Float, tool: PenTool, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val dark = isSystemInDarkTheme()
    val c = Color(InkColor.toArgb(color))
        // Dark inks are shown at the display cap in the dark theme, as on a tinted page.
        .let { if (dark && isDarkNeutral(it)) ink.inkDisplayCap else it }
        .let { if (tool == PenTool.Highlighter) it.copy(alpha = 0.5f) else it }
    Canvas(modifier) {
        val w = (width * 1.4f).coerceIn(1.5f, size.height * 0.8f / density) * density
        val path = androidx.compose.ui.graphics.Path().apply {
            val y = size.height / 2
            moveTo(w, y)
            cubicTo(size.width * 0.3f, y - size.height * 0.3f, size.width * 0.6f, y + size.height * 0.3f, size.width - w, y)
        }
        drawPath(
            path,
            c,
            style = androidx.compose.ui.graphics.drawscope.Stroke(
                width = w,
                cap = if (tool == PenTool.Highlighter) StrokeCap.Butt else StrokeCap.Round,
            ),
        )
    }
}

private fun isDarkNeutral(c: Color): Boolean {
    val hi = maxOf(c.red, c.green, c.blue)
    val lo = minOf(c.red, c.green, c.blue)
    return hi - lo < 0.1f && hi < 0.35f
}
