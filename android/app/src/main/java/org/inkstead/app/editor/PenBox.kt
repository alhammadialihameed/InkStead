// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.BorderStroke
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.foundation.layout.heightIn
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.zIndex
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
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
import androidx.compose.foundation.layout.FlowRow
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
import kotlin.math.roundToInt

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
    /** Hold to reorder (flow 2, Pen settings A4). */
    val onMovePreset: (from: Int, to: Int) -> Unit = { _, _ -> },
    /** The chosen saved pen's name, edited before the kinds. */
    val onRenamePreset: (id: String, name: String) -> Unit = { _, _ -> },
    /** The pen's opacity; null where strokes cannot carry one (the PDF reader, notebooks without the canvas). */
    val opacity: Float? = null,
    val onOpacity: ((Float) -> Unit)? = null,
    /**
     * Fill within lines for the highlighter (PEN-32, flow 12 fill A1): "Stroke" or "Fill within
     * lines" and the gap closing in mm. Null where the core can't fill (the PDF reader, the stub).
     */
    val onHighlighterFill: ((Boolean) -> Unit)? = null,
    val fillGapMm: Float = 2f,
    val onFillGapMm: ((Float) -> Unit)? = null,
    /** The watercolor brush's wetness, 0 (dry) to 1 (wet) (PEN-34, flow 12 "Watercolor: the brush"). */
    val watercolorWetness: Float = 0.5f,
    val onWatercolorWetness: ((Float) -> Unit)? = null,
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
                Text(stringResource(R.string.pen_box_hint), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f, fill = false))
                Spacer(Modifier.weight(1f))
                // Deletes the chosen saved pen (flow 2, Pen settings A4).
                val chosen = state.presets.firstOrNull { it.id == state.activePresetId }
                IconButton(onClick = { chosen?.let { actions.onDeletePreset(it.id) } }, enabled = chosen != null, modifier = Modifier.testTag("deletePreset")) {
                    Icon(
                        painterResource(R.drawable.ic_trash),
                        contentDescription = stringResource(R.string.delete_preset),
                        tint = if (chosen != null) ink.onSurface else ink.onSurfaceMuted.copy(alpha = 0.4f),
                    )
                }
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

@Composable
private fun PresetRow(state: EditorState, actions: PenBoxActions) {
    val ink = LocalInkColors.current
    val density = androidx.compose.ui.platform.LocalDensity.current
    // Hold a pen, then drag it along the row: it lands in the slot it is dropped over.
    var dragging by remember { mutableStateOf<String?>(null) }
    var dragX by remember { mutableStateOf(0f) }
    // A pen's name has room at every text size: the pens grow with the font (M3 accessibility), all alike, so a
    // dragged pen still moves one width per slot.
    val presetWidth = 68.dp * density.fontScale.coerceIn(1f, 2f)
    val stepPx = with(density) { (presetWidth + 8.dp).toPx() }
    val earlier = stringResource(R.string.move_earlier)
    val later = stringResource(R.string.move_later)
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (state.presets.isEmpty()) {
            Text(stringResource(R.string.no_presets), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.weight(1f))
        } else {
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.weight(1f).horizontalScroll(rememberScrollState(), enabled = dragging == null),
            ) {
                state.presets.forEachIndexed { index, preset ->
                    val on = preset.id == state.activePresetId
                    val lifted = dragging == preset.id
                    val count = state.presets.size
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .width(presetWidth)
                            .zIndex(if (lifted) 1f else 0f)
                            .graphicsLayer {
                                translationX = if (lifted) dragX else 0f
                                scaleX = if (lifted) 1.06f else 1f
                                scaleY = if (lifted) 1.06f else 1f
                                shadowElevation = if (lifted) 8f else 0f
                            }
                            .clip(RoundedCornerShape(12.dp))
                            .background(if (on) ink.accentContainer.copy(alpha = 0.3f) else ink.surface)
                            .then(if (on) Modifier.border(2.dp, ink.accent, RoundedCornerShape(12.dp)) else Modifier)
                            .pointerInput(preset.id, index, count) {
                                detectDragGesturesAfterLongPress(
                                    onDragStart = { dragging = preset.id; dragX = 0f },
                                    onDrag = { change, amount -> change.consume(); dragX += amount.x },
                                    onDragEnd = {
                                        val to = PresetOrder.slot(index, dragX, stepPx, count)
                                        dragging = null
                                        dragX = 0f
                                        if (to != index) actions.onMovePreset(index, to)
                                    },
                                    onDragCancel = { dragging = null; dragX = 0f },
                                )
                            }
                            .clickable { actions.onPreset(preset) }
                            .semantics {
                                role = Role.Button
                                selected = on
                                customActions = listOfNotNull(
                                    if (index > 0) CustomAccessibilityAction(earlier) { actions.onMovePreset(index, index - 1); true } else null,
                                    if (index < count - 1) CustomAccessibilityAction(later) { actions.onMovePreset(index, index + 1); true } else null,
                                )
                            }
                            .testTag("preset-$index")
                            .padding(vertical = 6.dp),
                    ) {
                        StrokeSample(preset.style.color, preset.style.width, preset.style.tool, Modifier.size(width = 52.dp, height = 22.dp))
                        Text(
                            preset.name, style = MaterialTheme.typography.labelMedium, color = ink.onSurface, maxLines = 1,
                            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                        )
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
        // The pen's name before its kinds, as in the prototype (flow 2, Pen settings A2): the chosen
        // saved pen's name to edit, or the kind's name while no saved pen is chosen.
        PenNameField(state, stringResource(pen.label), actions)
        PenTool.entries.filter { it != PenTool.Tape && (extraPens || it.ordinal <= PenTool.Highlighter.ordinal) }.forEach { t ->
            Chip(stringResource(t.label), selected = t == pen, onClick = { actions.onPenType(t) })
        }
    }
    // Five widths, then Opacity beside them (flow 2, Pen settings A2); the board has no width slider. Where there
    // is no room beside them (a phone at large text), Opacity goes under them instead of losing its words.
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            modifier = Modifier.align(Alignment.CenterVertically),
        ) {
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
        val opacity = actions.opacity
        val onOpacity = actions.onOpacity
        if (opacity != null && onOpacity != null) {
            Column(Modifier.weight(1f).widthIn(min = 160.dp).align(Alignment.CenterVertically).padding(start = Spacing.s3)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.pen_opacity), style = MaterialTheme.typography.labelLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
                    Text(stringResource(R.string.nb_percent, Math.round(opacity * 100)), style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
                }
                val opacityLabel = stringResource(R.string.pen_opacity)
                Slider(
                    value = opacity,
                    onValueChange = onOpacity,
                    valueRange = 0.1f..1f,
                    colors = SliderDefaults.colors(thumbColor = ink.accent, activeTrackColor = ink.accent, inactiveTrackColor = ink.surfaceSunken),
                    modifier = Modifier.semantics { contentDescription = opacityLabel }.testTag("opacitySlider"),
                )
            }
        }
    }
    val onFill = actions.onHighlighterFill
    if (pen == PenTool.Highlighter && onFill != null) HighlighterFill(state, actions, onFill)
    val onWet = actions.onWatercolorWetness
    if (pen == PenTool.Watercolor && onWet != null) WatercolorWetness(actions.watercolorWetness, onWet)
    Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
        val palette = PenDefaults.paletteFor(pen)
        palette.forEach { c ->
            ColorSwatch(c, selected = c.equals(style.color, ignoreCase = true), onClick = { actions.onColor(c) })
        }
        Spacer(Modifier.weight(1f))
        // The color wheel ends the row: any color, ringed while the pen has one outside the palette.
        var wheel by remember { mutableStateOf(false) }
        val custom = palette.none { it.equals(style.color, ignoreCase = true) }
        ColorWheelButton(selected = custom, onClick = { wheel = true })
        if (wheel) {
            ColorWheelDialog(style.color, onDismiss = { wheel = false }, onPick = { wheel = false; actions.onColor(it) })
        }
    }
}

/** Stroke | Fill within lines, then Close gaps 0 to 5 mm (flow 12, fill A1). */
@Composable
private fun HighlighterFill(state: EditorState, actions: PenBoxActions, onFill: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.testTag("highlighterMode")) {
        Chip(stringResource(R.string.fill_mode_stroke), !state.highlighterFill) { onFill(false) }
        Chip(stringResource(R.string.fill_mode_fill), state.highlighterFill) { onFill(true) }
    }
    if (state.highlighterFill) {
        val onGap = actions.onFillGapMm
        if (onGap != null) {
            val label = stringResource(R.string.fill_close_gaps)
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text(label, style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
                Slider(
                    value = actions.fillGapMm,
                    onValueChange = { onGap((it * 2).roundToInt() / 2f) },
                    valueRange = 0f..5f,
                    colors = SliderDefaults.colors(thumbColor = ink.accent, activeTrackColor = ink.accent, inactiveTrackColor = ink.surfaceSunken),
                    modifier = Modifier.weight(1f).semantics { contentDescription = label }.testTag("fillGapSlider"),
                )
                Text(stringResource(R.string.fill_gap_mm, mmText(actions.fillGapMm)), style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
            }
        }
        Text(stringResource(R.string.fill_under_ink), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    } else {
        Text(stringResource(R.string.fill_tip_finger), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
    }
}

/** Wetness: Dry · Medium · Wet, the core's three steps (PEN-34 T4). */
@Composable
private fun WatercolorWetness(wetness: Float, onWetness: (Float) -> Unit) {
    val ink = LocalInkColors.current
    val steps = org.inkstead.app.ink.Watercolor.WETNESS_STEPS
    val on = org.inkstead.app.ink.Watercolor.wetnessStep(wetness, steps)
    val names = listOf(R.string.cv_watercolor_dry, R.string.cv_watercolor_medium, R.string.cv_watercolor_wet)
    // The chips go to the next line where they don't fit beside the name (a phone at large text).
    FlowRow(
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier.testTag("watercolorWetness"),
    ) {
        Text(
            stringResource(R.string.cv_watercolor_wetness), style = MaterialTheme.typography.labelLarge, color = ink.onSurface,
            modifier = Modifier.align(Alignment.CenterVertically).padding(end = Spacing.s2),
        )
        steps.forEachIndexed { i, w -> Box(Modifier.align(Alignment.CenterVertically)) { Chip(stringResource(names[i]), i == on) { onWetness(w) } } }
    }
}

private fun mmText(mm: Float): String = String.format(Locale.ROOT, "%.1f", mm).trimEnd('0').trimEnd('.')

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

@Composable
private fun PenNameField(state: EditorState, kindName: String, actions: PenBoxActions) {
    val ink = LocalInkColors.current
    val chosen = state.presets.firstOrNull { it.id == state.activePresetId }
    var text by remember(chosen?.id, chosen?.name) { mutableStateOf(chosen?.name ?: kindName) }
    val label = stringResource(R.string.pen_name)
    androidx.compose.foundation.text.BasicTextField(
        value = if (chosen != null) text else kindName,
        onValueChange = { v ->
            text = v.take(24)
            chosen?.let { actions.onRenamePreset(it.id, text) }
        },
        enabled = chosen != null,
        singleLine = true,
        textStyle = MaterialTheme.typography.labelLarge.copy(color = ink.onSurface),
        cursorBrush = androidx.compose.ui.graphics.SolidColor(ink.accent),
        modifier = Modifier
            .width(110.dp)
            .heightIn(min = 34.dp)
            .clip(RoundedCornerShape(8.dp))
            .border(1.5.dp, if (chosen != null) ink.accent else ink.outline, RoundedCornerShape(8.dp))
            .semantics { contentDescription = label }
            .testTag("penName"),
        decorationBox = { inner -> Box(Modifier.padding(horizontal = 10.dp, vertical = 8.dp), contentAlignment = Alignment.CenterStart) { inner() } },
    )
}

private fun isDarkNeutral(c: Color): Boolean {
    val hi = maxOf(c.red, c.green, c.blue)
    val lo = minOf(c.red, c.green, c.blue)
    return hi - lo < 0.1f && hi < 0.35f
}

/** The color wheel at the end of the pen box's colors: opens the wheel for any color. */
@Composable
private fun ColorWheelButton(selected: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.color_wheel)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            .size(org.inkstead.app.design.InkTokens.Size.swatch + 8.dp)
            .clip(androidx.compose.foundation.shape.CircleShape)
            .clickable(onClick = onClick)
            .semantics { contentDescription = label; role = Role.Button; this.selected = selected }
            .testTag("colorWheel"),
    ) {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(org.inkstead.app.design.InkTokens.Size.swatch)
                .then(if (selected) Modifier.border(2.dp, ink.accent, androidx.compose.foundation.shape.CircleShape).padding(3.dp) else Modifier)
                .clip(androidx.compose.foundation.shape.CircleShape)
                .background(androidx.compose.ui.graphics.Brush.sweepGradient(WHEEL)),
        ) {
            Box(Modifier.size(10.dp).clip(androidx.compose.foundation.shape.CircleShape).background(ink.surfaceRaised))
        }
    }
}

private val WHEEL = listOf(Color(0xFFD62828), Color(0xFFF07F1A), Color(0xFFFFE14D), Color(0xFF2A9D4B), Color(0xFF1F5FBF), Color(0xFF7B3FB8), Color(0xFFD62828))

/** A pen color from hue, saturation and brightness, with a preview of the stroke. */
@Composable
private fun ColorWheelDialog(current: String, onDismiss: () -> Unit, onPick: (String) -> Unit) {
    val ink = LocalInkColors.current
    val start = remember(current) {
        FloatArray(3).also { android.graphics.Color.colorToHSV(InkColor.toArgb(current), it) }
    }
    var hue by remember { mutableStateOf(start[0]) }
    var sat by remember { mutableStateOf(start[1]) }
    var value by remember { mutableStateOf(start[2]) }
    val argb = android.graphics.Color.HSVToColor(floatArrayOf(hue, sat, value))
    org.inkstead.app.design.InkAlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.color_wheel)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(40.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(Color(argb))
                        .testTag("colorWheelPreview"),
                )
                WheelSlider(R.string.color_hue, hue, 0f..360f) { hue = it }
                WheelSlider(R.string.color_saturation, sat, 0f..1f) { sat = it }
                WheelSlider(R.string.color_brightness, value, 0f..1f) { value = it }
            }
        },
        confirmButton = {
            androidx.compose.material3.TextButton(onClick = { onPick(InkColor.fromArgb(argb)) }, modifier = Modifier.testTag("colorWheelUse")) {
                Text(stringResource(R.string.color_use), color = ink.accent)
            }
        },
        dismissButton = {
            androidx.compose.material3.TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel), color = ink.onSurface) }
        },
    )
}

@Composable
private fun WheelSlider(label: Int, value: Float, range: ClosedFloatingPointRange<Float>, onChange: (Float) -> Unit) {
    val ink = LocalInkColors.current
    val name = stringResource(label)
    Text(name, style = MaterialTheme.typography.labelLarge, color = ink.onSurfaceMuted)
    Slider(
        value = value,
        onValueChange = onChange,
        valueRange = range,
        colors = SliderDefaults.colors(thumbColor = ink.accent, activeTrackColor = ink.accent, inactiveTrackColor = ink.surfaceSunken),
        modifier = Modifier.semantics { contentDescription = name },
    )
}
