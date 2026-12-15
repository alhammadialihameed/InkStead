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
import androidx.compose.foundation.verticalScroll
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
import org.inkstead.app.design.InkTokens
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
    /** Saves the pen in hand as a preset under the name the person gave it (Ali 2026-11-26, A9). */
    val onSavePreset: (String) -> Unit,
    val onDeletePreset: (String) -> Unit,
    val onPenType: (PenTool) -> Unit,
    val onWidth: (Float) -> Unit,
    val onColor: (String) -> Unit,
    val onEraserMode: (EraserMode) -> Unit,
    val onEraserSize: (Float) -> Unit,
    val onClose: () -> Unit,
    val fingerDrawing: Pair<Boolean, () -> Unit>? = null,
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
    /** The watercolor's paper texture (flow 12, `f12_m12_watercolor_the_brush`); null hides the switch. */
    val watercolorTexture: Boolean = true,
    val onWatercolorTexture: ((Boolean) -> Unit)? = null,
)

/** Width in pt, whole or with one decimal. */
internal fun ptLabel(pt: Float): String =
    String.format(Locale.ROOT, "%.1f", pt).trimEnd('0').trimEnd('.')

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
    /** Locked Quick Capture can change its pen without exposing the library's named presets. */
    showPresets: Boolean = true,
    /** Inside the Lumen inspector's Pen tab (LumenArea.Notebook): no card of its own around it. */
    inPanel: Boolean = false,
    lumen: Boolean = false,
    localizeDefaults: Boolean = lumen || org.inkstead.app.ui.LocalAppSettings.current?.lumen?.notebook == true,
) {
    val ink = LocalInkColors.current
    if (lumen && !inPanel && actions.fingerDrawing != null) {
        org.inkstead.app.lumen.notebook.CanvasSheet(
            stringResource(if (state.tool == EditorTool.Eraser) state.tool.label else state.lastPen.label),
            "lumen.penCard", actions.onClose,
            // The Android tablet pen card uses a neutral Material scrim in standard light mode.
            tabletScrim = if (ink == org.inkstead.app.design.InkTokens.light) {
                androidx.compose.ui.graphics.Color.Black.copy(alpha = 0.32f)
            } else ink.scrim,
        ) {
            Column(Modifier.fillMaxWidth().testTag("penBox"), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                if (state.tool == EditorTool.Eraser) {
                    EraserSettings(state, actions)
                } else {
                    var wheel by remember { mutableStateOf(false) }
                    org.inkstead.app.lumen.notebook.LumenPenControls(state.penStyle, actions) { wheel = true }
                    if (wheel) ColorWheelDialog(
                        state.penStyle.color, onDismiss = { wheel = false },
                        onPick = { wheel = false; actions.onColor(it) },
                    )
                    org.inkstead.app.lumen.notebook.PenPreferences(state, actions)
                }
                if (showPresets) {
                    HorizontalDivider(color = ink.outline)
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(stringResource(R.string.pen_box_hint), Modifier.weight(1f), style = MaterialTheme.typography.bodyMedium)
                        PresetActions(state, actions, localizeDefaults)
                    }
                    PresetRow(state, actions, localizeDefaults, wrap = true)
                }
                PenTypes(state.lastPen, actions, extraPens, narrow = true)
            }
        }
        return
    }
    val title = stringResource(R.string.pen_box)
    Surface(
        color = ink.surfaceRaised,
        shape = RoundedCornerShape(if (lumen) 28.dp else 22.dp),
        border = if (inPanel || (lumen && !org.inkstead.app.design.LocalEink.current)) null else BorderStroke(1.dp, ink.outline),
        shadowElevation = if (inPanel || (lumen && org.inkstead.app.design.LocalEink.current)) 0.dp else 8.dp,
        modifier = modifier
            .widthIn(max = 620.dp)
            .semantics { contentDescription = title }
            .testTag("penBox"),
    ) {
        androidx.compose.foundation.layout.BoxWithConstraints {
            // Narrow (the 340 dp inspector, a phone's card beside a rail): the hint under the title, and the pens and the
            // colors wrap onto a second row instead of running off the side.
            val narrow = maxWidth < PEN_BOX_NARROW
            Column(
                verticalArrangement = Arrangement.spacedBy(14.dp),
                // At the largest text the watercolor box (wetness, paper texture) is taller than a phone: it scrolls.
                modifier = Modifier.verticalScroll(androidx.compose.foundation.rememberScrollState()).padding(horizontal = 18.dp, vertical = 16.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    // One pen box for every pen; with the highlighter in hand it says what the highlighter does
                    // (flow 12, Ali 2026-11-26: "Highlighter · Paints under the ink").
                    if (lumen) {
                        org.inkstead.app.lumen.notebook.LumenToolArt(
                            state.tool, Color(InkColor.toArgb(state.penStyle.color)), Modifier.size(22.dp, 52.dp),
                        )
                    }
                    val highlighter = state.tool == EditorTool.Highlighter
                    val heading = when {
                        lumen -> stringResource(state.tool.label)
                        highlighter -> stringResource(R.string.tool_highlighter)
                        else -> title
                    }
                    val hint = stringResource(if (highlighter) R.string.pen_box_highlighter_hint else R.string.pen_box_hint)
                    if (narrow) {
                        Column(Modifier.weight(1f)) {
                            Text(heading, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                            Text(hint, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
                        }
                    } else {
                        Text(heading, style = MaterialTheme.typography.titleSmall, color = ink.onSurface)
                        Text(hint, style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted, modifier = Modifier.weight(1f, fill = false))
                        Spacer(Modifier.weight(1f))
                    }
                    if (showPresets) {
                        PresetActions(state, actions, localizeDefaults)
                    }
                    // No Close: the pen again, Back, or picking a tool puts the box away (A9).
                }
                var wheel by remember { mutableStateOf(false) }
                if (lumen && state.tool != EditorTool.Eraser) {
                    org.inkstead.app.lumen.notebook.LumenPenControls(state.penStyle, actions) { wheel = true }
                    if (wheel) ColorWheelDialog(
                        state.penStyle.color, onDismiss = { wheel = false },
                        onPick = { wheel = false; actions.onColor(it) },
                    )
                }
                if (showPresets) {
                    PresetRow(state, actions, localizeDefaults, wrap = lumen)
                    HorizontalDivider(color = ink.outline)
                }
                if (state.tool == EditorTool.Eraser) EraserSettings(state, actions) else PenSettings(state, actions, extraPens, narrow, lumen)
            }
        }
    }
}

/** Below this width the pen box wraps its pens and colors (the inspector panel is 340 dp, less its padding). */
internal val PEN_BOX_NARROW = 420.dp

@Composable
private fun PresetRow(state: EditorState, actions: PenBoxActions, localizeDefaults: Boolean, wrap: Boolean = false) {
    val ink = LocalInkColors.current
    val density = androidx.compose.ui.platform.LocalDensity.current
    // Hold a pen, then drag it along the row: it lands in the slot it is dropped over.
    var dragging by remember { mutableStateOf<String?>(null) }
    var dragX by remember { mutableStateOf(0f) }
    // A pen's name has room at every text size: the pens grow with the font (M3 accessibility), all alike, so a
    // dragged pen still moves one width per slot.
    // Wide enough for "fountain pen", the longest line of the default names; narrow enough that on a phone the
    // fourth pen shows its start, so the row reads as one that scrolls.
    val presetWidth = 80.dp * density.fontScale.coerceIn(1f, 2f)
    val stepPx = with(density) { (presetWidth + 8.dp).toPx() }
    val earlier = stringResource(R.string.move_earlier)
    val later = stringResource(R.string.move_later)
    val saveLabel = stringResource(R.string.save_current_pen)
    var naming by remember { mutableStateOf(false) }
    if (naming) {
        val suggested = stringResource(R.string.preset_name, state.presets.size + 1)
        org.inkstead.app.ui.NameDialog(
            title = saveLabel,
            initial = suggested,
            confirmLabel = stringResource(R.string.collab_save_name),
            onDismiss = { naming = false },
            placeholder = stringResource(R.string.pen_name),
        ) { name ->
            naming = false
            actions.onSavePreset(name.take(24))
        }
    }
    val chips: @Composable () -> Unit = {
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
                    .background(if (on) org.inkstead.inkdesign.PenBoxTokens.selectedFill(ink) else org.inkstead.inkdesign.PenBoxTokens.tile(ink))
                    .then(if (on) Modifier.border(2.dp, org.inkstead.inkdesign.PenBoxTokens.selectedEdge(ink), RoundedCornerShape(12.dp)) else Modifier)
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
                // Two lines, so "Black fountain pen" reads whole; every tile keeps two, so the row stays even.
                // A name longer still ends in an ellipsis, never loses its middle.
                Text(
                    org.inkstead.app.lumen.notebook.shownPenName(preset, localizeDefaults),
                    style = MaterialTheme.typography.labelMedium,
                    color = ink.onSurface,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                    minLines = 2,
                    maxLines = 2,
                    overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 2.dp).testTag("presetName-$index"),
                )
            }
        }
    }
    val saveButton: @Composable () -> Unit = {
        Box(
            contentAlignment = Alignment.Center,
            modifier = Modifier
                .size(width = 52.dp, height = 52.dp)
                .clip(RoundedCornerShape(12.dp))
                .border(1.5.dp, org.inkstead.inkdesign.PenBoxTokens.tileEdge(ink), RoundedCornerShape(12.dp))
                .clickable { naming = true }
                .semantics { contentDescription = saveLabel; role = Role.Button },
        ) {
            Icon(painterResource(R.drawable.ic_plus), contentDescription = null, tint = ink.onSurfaceMuted)
        }
    }
    if (wrap) {
        FlowRow(
            Modifier.fillMaxWidth().testTag("presetFlow"),
            horizontalArrangement = Arrangement.spacedBy(8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            itemVerticalAlignment = Alignment.CenterVertically,
        ) {
            if (state.presets.isEmpty()) {
                Text(stringResource(R.string.no_presets), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            } else {
                chips()
            }
            saveButton()
        }
        return
    }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        if (state.presets.isEmpty()) {
            Text(stringResource(R.string.no_presets), style = MaterialTheme.typography.bodyMedium, color = ink.onSurfaceMuted)
            Spacer(Modifier.weight(1f))
        } else {
            Row(
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.weight(1f).horizontalScroll(rememberScrollState(), enabled = dragging == null),
            ) {
                chips()
            }
        }
        saveButton()
    }
}

@Composable
private fun PenSettings(state: EditorState, actions: PenBoxActions, extraPens: Boolean, narrow: Boolean, lumen: Boolean) {
    val ink = LocalInkColors.current
    val pen = state.lastPen
    val style = state.styles.getValue(pen)
    PenTypes(pen, actions, extraPens, narrow)
    if (!lumen) {
        // Three widths (width-picker.json), then Opacity beside them (flow 2, Pen settings A2); the board has no width
        // slider. Where there is no room beside them (a phone at large text), Opacity goes under them.
        FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            val widths = PenDefaults.widthOptions(pen)
            org.inkstead.inkdesign.InkWidthPicker(
                // "3 pt", "5 pt", "8 pt", with the width in hand in mm under them (A9).
                names = widths.map { stringResource(R.string.width_pt, ptLabel(it)) },
                dots = listOf(6.dp, 10.dp, 16.dp),
                selected = widths.indexOfFirst { abs(it - style.width) < 0.05f },
                onSelect = { actions.onWidth(widths[it]) },
                modifier = Modifier.align(Alignment.CenterVertically).testTag("widthPicker"),
            )
            Text(
                stringResource(R.string.width_mm, mmLabel(style.width)),
                style = MaterialTheme.typography.bodySmall,
                color = LocalInkColors.current.onSurfaceMuted,
                modifier = Modifier.align(Alignment.CenterVertically).testTag("widthMm"),
            )
            val opacity = actions.opacity
            val onOpacity = actions.onOpacity
            if (opacity != null && onOpacity != null) {
                org.inkstead.inkdesign.InkSlider(
                    label = stringResource(R.string.pen_opacity),
                    value = opacity,
                    onValue = onOpacity,
                    valueText = stringResource(R.string.nb_percent, Math.round(opacity * 100)),
                    valueRange = 0.1f..1f,
                    modifier = Modifier.weight(1f).widthIn(min = 160.dp).align(Alignment.CenterVertically).padding(start = Spacing.s3).testTag("opacitySlider"),
                )
            }
        }
    }
    val onFill = actions.onHighlighterFill
    if (pen == PenTool.Highlighter && onFill != null) HighlighterFill(state, actions, onFill)
    val onWet = actions.onWatercolorWetness
    if (pen == PenTool.Watercolor && onWet != null) WatercolorWetness(actions.watercolorWetness, onWet)
    if (pen == PenTool.Watercolor) actions.onWatercolorTexture?.let { onTexture ->
        org.inkstead.inkdesign.InkSwitchRow(
            title = stringResource(R.string.cv_watercolor_texture),
            checked = actions.watercolorTexture,
            onCheckedChange = onTexture,
            modifier = Modifier.testTag("watercolorTexture"),
        )
    }
    if (lumen) return
    val palette = PenDefaults.paletteFor(pen)
    var wheel by remember { mutableStateOf(false) }
    val custom = palette.none { it.equals(style.color, ignoreCase = true) }
    val swatches: @Composable () -> Unit = {
        palette.forEach { c ->
            ColorSwatch(c, selected = c.equals(style.color, ignoreCase = true), onClick = { actions.onColor(c) })
        }
    }
    if (narrow) {
        // Narrow: the colors wrap onto a second row, the wheel last among them, every swatch at its full size.
        FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp), modifier = Modifier.testTag("penColors")) {
            swatches()
            ColorWheelButton(selected = custom, onClick = { wheel = true })
        }
    } else {
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically, modifier = Modifier.testTag("penColors")) {
            swatches()
            Spacer(Modifier.weight(1f))
            // The color wheel ends the row: any color, ringed while the pen has one outside the palette.
            ColorWheelButton(selected = custom, onClick = { wheel = true })
        }
    }
    if (wheel) {
        ColorWheelDialog(style.color, onDismiss = { wheel = false }, onPick = { wheel = false; actions.onColor(it) })
    }
}

/** Stroke | Fill within lines, then Close gaps 0 to 5 mm (flow 12, fill A1). */
@Composable
internal fun HighlighterFill(state: EditorState, actions: PenBoxActions, onFill: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    // Stroke | Fill within lines as a Material 3 segmented button (`f12_fill`).
    Box(Modifier.testTag("highlighterMode")) {
        org.inkstead.inkdesign.InkSegmented(
            options = listOf(stringResource(R.string.fill_mode_stroke), stringResource(R.string.fill_mode_fill)),
            selected = if (state.highlighterFill) 1 else 0,
            onSelect = { onFill(it == 1) },
            tags = listOf("highlighterStroke", "highlighterFill"),
        )
    }
    if (state.highlighterFill) {
        val onGap = actions.onFillGapMm
        if (onGap != null) {
            val label = stringResource(R.string.fill_close_gaps)
            org.inkstead.inkdesign.InkSlider(
                label = label,
                value = actions.fillGapMm,
                onValue = { onGap((it * 2).roundToInt() / 2f) },
                valueText = stringResource(R.string.fill_gap_mm, mmText(actions.fillGapMm)),
                valueRange = 0f..5f,
                modifier = Modifier.testTag("fillGapSlider"),
            )
        }
    }
    // In both modes (`f12_fill`): a held finger fills without this panel.
    Text(stringResource(R.string.fill_tip_finger), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted)
}

/** Wetness: Dry · Medium · Wet, the core's three steps (PEN-34 T4). */
@Composable
private fun WatercolorWetness(wetness: Float, onWetness: (Float) -> Unit) {
    val ink = LocalInkColors.current
    val steps = org.inkstead.app.ink.Watercolor.WETNESS_STEPS
    val on = org.inkstead.app.ink.Watercolor.wetnessStep(wetness, steps)
    val names = listOf(R.string.cv_watercolor_dry, R.string.cv_watercolor_medium, R.string.cv_watercolor_wet)
    // Dry · Medium · Wet as a Material 3 segmented button under its name (`f12_m12_watercolor_the_brush`).
    androidx.compose.foundation.layout.Column(
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier.testTag("watercolorWetness"),
    ) {
        Text(stringResource(R.string.cv_watercolor_wetness), style = MaterialTheme.typography.labelLarge, color = ink.onSurface)
        org.inkstead.inkdesign.InkSegmented(
            options = names.map { stringResource(it) },
            selected = on,
            onSelect = { onWetness(steps[it]) },
            modifier = Modifier.fillMaxWidth(),
            tags = listOf("wetness-0", "wetness-1", "wetness-2"),
        )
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
            // Phase 5 (M3 sizes, 5.7): selected keeps an edge, the accent one, instead of losing it to the fill.
            .border(if (selected) 1.5.dp else 1.dp, if (selected) org.inkstead.inkdesign.PenBoxTokens.selectedEdge(ink) else ink.outline, RoundedCornerShape(999.dp))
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
            // The highlighter shows through, at half strength.
            alpha = if (tool == PenTool.Highlighter) 0.5f else 1f,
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

/** The color wheel at the end of the pen box's colors: opens the wheel for any color. */
@Composable
private fun ColorWheelButton(selected: Boolean, onClick: () -> Unit) {
    val ink = LocalInkColors.current
    val label = stringResource(R.string.color_wheel)
    Box(
        contentAlignment = Alignment.Center,
        modifier = Modifier
            // Phase 5 (M3 sizes, 4.1): a 48 dp touch box.
            .size(maxOf(org.inkstead.app.design.InkTokens.Size.swatch + 8.dp, org.inkstead.app.design.InkTokens.Size.hitTarget))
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

/** The color wheel button: the ink palette around a circle (decoration; its ring carries it). */
private val WHEEL = InkTokens.Ink.run { listOf(inkRed, inkOrange, hlYellow, inkGreen, inkBlue, inkPurple, inkRed) }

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
    org.inkstead.inkdesign.InkSlider(
        label = stringResource(label),
        value = value,
        onValue = onChange,
        // Hue in degrees; saturation and brightness in percent.
        valueText = if (range.endInclusive > 1f) "${Math.round(value)}°" else stringResource(R.string.nb_percent, Math.round(value * 100)),
        valueRange = range,
    )
}

@Composable
private fun PresetActions(state: EditorState, actions: PenBoxActions, localizeDefaults: Boolean) {
    // Renames or deletes the chosen saved pen (flow 2, Pen settings A4; the name is no longer a field, A9).
    val chosen = state.presets.firstOrNull { it.id == state.activePresetId }
    var renaming by remember { mutableStateOf(false) }
    org.inkstead.inkdesign.InkToolbarButton(
        painterResource(R.drawable.ic_pencil),
        stringResource(R.string.rename_preset),
        { renaming = true },
        enabled = chosen != null,
        modifier = Modifier.testTag("renamePreset"),
    )
    if (renaming && chosen != null) {
        val initial = org.inkstead.app.lumen.notebook.shownPenName(chosen, localizeDefaults)
        org.inkstead.app.ui.NameDialog(
            title = stringResource(R.string.rename_preset),
            initial = initial,
            confirmLabel = stringResource(R.string.action_rename),
            onDismiss = { renaming = false },
            placeholder = stringResource(R.string.pen_name),
        ) { name ->
            renaming = false
            if (name != initial) actions.onRenamePreset(chosen.id, name.take(24))
        }
    }
    org.inkstead.inkdesign.InkToolbarButton(
        painterResource(R.drawable.ic_trash),
        stringResource(R.string.delete_preset),
        { chosen?.let { actions.onDeletePreset(it.id) } },
        enabled = chosen != null,
        modifier = Modifier.testTag("deletePreset"),
    )
}

@Composable
private fun PenTypes(pen: PenTool, actions: PenBoxActions, extraPens: Boolean, narrow: Boolean) {
    val chips: @Composable () -> Unit = {
        PenTool.entries.filter { it != PenTool.Tape && (extraPens || it.ordinal <= PenTool.Highlighter.ordinal) }.forEach { t ->
            Chip(stringResource(t.label), selected = t == pen, onClick = { actions.onPenType(t) })
        }
    }
    if (narrow) {
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.testTag("penTypes")) { chips() }
    } else {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.horizontalScroll(rememberScrollState()).testTag("penTypes"),
        ) { chips() }
    }
}
