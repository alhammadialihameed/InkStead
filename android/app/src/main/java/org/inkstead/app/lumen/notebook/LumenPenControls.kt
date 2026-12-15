// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.CornerSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import java.util.Locale
import kotlinx.coroutines.launch
import org.inkstead.app.R
import org.inkstead.app.canvas.CanvasPrefs
import org.inkstead.app.canvas.CanvasPrefsStore
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.HoldToShape
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.PenBoxActions
import org.inkstead.app.editor.behaviorLabel
import org.inkstead.app.editor.label
import org.inkstead.app.editor.mmLabel
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenPressure
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.PressureCurveChoice
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.Watercolor
import org.inkstead.app.inktools.FingerModifiers
import org.inkstead.app.inktools.InkToolsBridge
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.PalmSize
import org.inkstead.app.ui.pressureCurveTitle
import org.inkstead.inkdesign.InkSlider
import org.inkstead.inkdesign.InkSwitchRow
import org.inkstead.inkdesign.LumenTones
import org.inkstead.inkdesign.lumenCard
import kotlin.math.abs

/** Full tool name for the Lumen pen sheet header ("Fountain pen", not the short chip label "Fountain"). */
@StringRes
internal fun lumenPenSheetTitle(tool: EditorTool, lastPen: PenTool): Int = when {
    tool == EditorTool.Eraser -> tool.label
    else -> EditorTool.entries.firstOrNull { it.pen == lastPen }?.label ?: lastPen.label
}

/** Width in mm formatted like the Lumen pen card presets (0.3, 0.5, 0.7, 1.0). */
internal fun lumenWidthMmLabel(pt: Float): String {
    val mm = pt / PenDefaults.PT_PER_MM
    if (mm < 1f) {
        val twoDecimals = String.format(Locale.ROOT, "%.2f", mm).trimEnd('0')
        return if (twoDecimals.endsWith('.')) "${twoDecimals}0" else twoDecimals
    }
    return if (mm < 10f) String.format(Locale.ROOT, "%.1f", mm) else mmLabel(pt)
}

/** Material 3 Expressive connected button group corners: pill ends and selected pill, 8 dp inner corners. */
internal fun connectedChoiceShape(index: Int, count: Int, selected: Boolean): RoundedCornerShape {
    val round = CornerSize(50)
    if (selected || count <= 1) return RoundedCornerShape(round)
    val inner = CornerSize(8.dp)
    val start = if (index == 0) round else inner
    val end = if (index == count - 1) round else inner
    return RoundedCornerShape(topStart = start, topEnd = end, bottomEnd = end, bottomStart = start)
}

/** Keep width, opacity and ink together before the saved pens and the tool-specific settings. */
@Composable
internal fun LumenPenControls(style: StrokeStyle, actions: PenBoxActions, onWheel: () -> Unit) {
    val pen = style.tool
    val widths = when (pen) {
        PenTool.Ballpoint, PenTool.Fountain -> listOf(.3f, .5f, .7f, 1f).map { PenDefaults.mm(it) }
        else -> PenDefaults.widthOptions(pen)
    }
    // A pen saved at another width must display its actual width, also in the large-text menu.
    val choices = if (widths.any { abs(it - style.width) < .05f }) widths else (widths.take(3) + style.width).sorted()
    val muted = LocalInkColors.current.onSurfaceMuted
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(stringResource(R.string.width), style = MaterialTheme.typography.labelLarge, color = muted)
        PenChoices(
            options = choices.map { stringResource(R.string.width_mm, lumenWidthMmLabel(it)) },
            selected = choices.indexOfFirst { abs(it - style.width) < .05f },
            onSelect = { actions.onWidth(choices[it]) },
            modifier = Modifier.fillMaxWidth().testTag("widthPicker"),
        )
    }
    val opacity = actions.opacity
    val changeOpacity = actions.onOpacity
    if (opacity != null && changeOpacity != null) {
        InkSlider(
            label = stringResource(R.string.pen_opacity), value = opacity, onValue = changeOpacity,
            valueText = stringResource(R.string.nb_percent, Math.round(opacity * 100)),
            valueRange = .1f..1f, modifier = Modifier.fillMaxWidth().testTag("opacitySlider"),
        )
    }
    val colors = when (pen) {
        PenTool.Highlighter, PenTool.Tape -> PenDefaults.paletteFor(pen)
        else -> penCardColors
    }
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(stringResource(R.string.cv_color), style = MaterialTheme.typography.labelLarge, color = muted)
        FlowRow(
            Modifier.fillMaxWidth().testTag("penColors"),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            colors.forEach { color -> Swatch(color, color.equals(style.color, true), diameter = 32.dp) { actions.onColor(color) } }
            Swatch(null, colors.none { it.equals(style.color, true) }, "lumen.penWheel", 32.dp, onClick = onWheel)
        }
    }
}

@Composable
private fun PenChoices(
    options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier,
    tags: List<String> = emptyList(),
) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current || LocalAppSettings.current?.display?.eink == true
    FlowRow(modifier.selectableGroup(), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        options.forEachIndexed { index, label ->
            val active = index == selected
            val shape = connectedChoiceShape(index, options.size, active)
            Box(
                Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                    .then(tags.getOrNull(index)?.let { Modifier.testTag(it) } ?: Modifier)
                    .selectable(active, role = Role.RadioButton) { onSelect(index) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    Modifier.clip(shape)
                        .background(if (active) ink.accentFill else LumenTones.secondary(ink), shape)
                        .then(if (eink && !active) Modifier.border(1.dp, ink.outlineStrong, shape) else Modifier)
                        .padding(horizontal = 14.dp, vertical = 8.dp),
                    color = if (active) ink.onAccentFill else LumenTones.onSecondary(ink),
                    style = MaterialTheme.typography.labelLarge.copy(fontWeight = FontWeight.SemiBold),
                )
            }
        }
    }
}

@Composable
private fun PenGroup(content: @Composable ColumnScope.() -> Unit) {
    Column(
        Modifier.fillMaxWidth().lumenCard().padding(horizontal = 14.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp), content = content,
    )
}

@Composable
internal fun PenPreferences(state: EditorState, actions: PenBoxActions) {
    val pen = state.lastPen
    if (pen == PenTool.Watercolor) {
        actions.onWatercolorWetness?.let { change ->
            val steps = Watercolor.WETNESS_STEPS
            Column {
                Text(stringResource(R.string.cv_watercolor_wetness), style = MaterialTheme.typography.labelLarge,
                    color = LocalInkColors.current.onSurfaceMuted)
                PenChoices(
                    listOf(R.string.cv_watercolor_dry, R.string.cv_watercolor_medium, R.string.cv_watercolor_wet).map { stringResource(it) },
                    Watercolor.wetnessStep(actions.watercolorWetness, steps), { change(steps[it]) }, Modifier.testTag("watercolorWetness"),
                )
                Text(stringResource(R.string.lumen_nb_wet_hint), style = MaterialTheme.typography.bodySmall,
                    color = LocalInkColors.current.onSurfaceMuted)
            }
        }
    }
    if (pen == PenTool.Watercolor) actions.onWatercolorTexture?.let { change ->
        PenGroup {
            InkSwitchRow(stringResource(R.string.cv_watercolor_texture), actions.watercolorTexture, change,
                Modifier.testTag("watercolorTexture"), hint = stringResource(R.string.lumen_nb_texture_hint))
        }
    }
    FingerModifiers.groupOf(pen.name.lowercase())?.let { HeldFinger(it) }
    if (pen == PenTool.Highlighter) actions.onHighlighterFill?.let { fill ->
        Column {
            PenChoices(
                listOf(stringResource(R.string.fill_mode_stroke), stringResource(R.string.fill_mode_fill)),
                if (state.highlighterFill) 1 else 0, { fill(it == 1) }, Modifier.testTag("highlighterMode"),
                listOf("highlighterStroke", "highlighterFill"),
            )
            if (state.highlighterFill) actions.onFillGapMm?.let { gap ->
                InkSlider(
                    stringResource(R.string.fill_close_gaps), actions.fillGapMm,
                    { gap(Math.round(it * 2) / 2f) },
                    stringResource(R.string.fill_gap_mm, java.text.NumberFormat.getInstance().format(actions.fillGapMm)),
                    Modifier.testTag("fillGapSlider"), valueRange = 0f..5f, steps = 9,
                )
            }
            Text(stringResource(R.string.fill_tip_finger), style = MaterialTheme.typography.bodySmall,
                color = LocalInkColors.current.onSurfaceMuted)
        }
    }
    val settings = LocalAppSettings.current
    if (settings != null || actions.fingerDrawing != null) PenGroup {
        if (settings != null) {
            Text(stringResource(R.string.settings_pressure), style = MaterialTheme.typography.labelLarge)
            val choices = PressureCurveChoice.entries
            PenChoices(
                choices.map { stringResource(pressureCurveTitle(it)) },
                PenPressure.choice(settings.pressureCurve)?.ordinal ?: -1,
                { settings.updatePressureCurve(choices[it]) }, Modifier.testTag("pen.pressure"),
            )
        }
        actions.fingerDrawing?.let { (on, toggle) ->
            InkSwitchRow(stringResource(R.string.settings_draw_finger), on, { toggle() }, Modifier.testTag("pen.drawFinger"),
                hint = stringResource(if (on) R.string.lumen_nb_finger_on else R.string.lumen_nb_hint))
        }
    }
    StylusPreferences()
}

/**
 * The Stylus group of the pen settings (Tablet-Notebook board): what holding the side button does, the palm size the
 * touch rules use and Hold to make a shape. The same values as Settings › Pen and handwriting; an open page takes a
 * change at its next touch.
 */
@Composable
private fun StylusPreferences() {
    val context = androidx.compose.ui.platform.LocalContext.current
    val store = remember(context) { CanvasPrefsStore(context) }
    var prefs by remember(store) { mutableStateOf(store.load()) }
    fun set(next: CanvasPrefs) {
        prefs = next
        store.save(next)
        CanvasPrefsStore.changed(next)
    }
    val muted = LocalInkColors.current.onSurfaceMuted
    Text(stringResource(R.string.lumen_pen_stylus), style = MaterialTheme.typography.titleSmall,
        modifier = Modifier.padding(start = 4.dp, top = 8.dp).semantics { heading() })
    PenGroup {
        val buttons = listOf("eraser" to R.string.tool_eraser, "lasso" to R.string.tool_lasso,
            "highlighter" to R.string.tool_highlighter, "nothing" to R.string.cv_nothing)
        Text(stringResource(R.string.lumen_pen_side_button), style = MaterialTheme.typography.labelLarge)
        Text(stringResource(R.string.lumen_pen_side_button_hint), style = MaterialTheme.typography.bodySmall, color = muted)
        PenChoices(
            buttons.map { stringResource(it.second) }, buttons.indexOfFirst { it.first == prefs.sideButtonHold }.coerceAtLeast(0),
            { set(prefs.copy(sideButtonHold = buttons[it].first)) }, Modifier.testTag("pen.sideButton"),
        )
        LocalAppSettings.current?.let { settings ->
            val palms = PalmSize.entries
            Text(stringResource(R.string.lumen_pen_palm), style = MaterialTheme.typography.labelLarge,
                modifier = Modifier.padding(top = 8.dp))
            Text(stringResource(R.string.lumen_pen_palm_hint), style = MaterialTheme.typography.bodySmall, color = muted)
            PenChoices(
                listOf(R.string.palm_small, R.string.palm_medium, R.string.palm_large).map { stringResource(it) },
                palms.indexOf(settings.palm), { settings.updatePalm(palms[it]) }, Modifier.testTag("pen.palm"),
            )
        }
        val holds = HoldToShape.entries
        Text(stringResource(R.string.cv_set_hold_for_shape), style = MaterialTheme.typography.labelLarge,
            modifier = Modifier.padding(top = 8.dp))
        PenChoices(
            holds.map { stringResource(holdLabel(it)) }, holds.indexOf(prefs.holdToShape),
            { set(prefs.copy(holdToShape = holds[it])) }, Modifier.testTag("pen.holdToShape"),
        )
    }
}

internal fun holdLabel(hold: HoldToShape): Int = when (hold) {
    HoldToShape.Off -> R.string.cv_off
    HoldToShape.Short -> R.string.cv_hold_short
    HoldToShape.Long -> R.string.cv_hold_long
}

@Composable
private fun HeldFinger(group: String) {
    val repository = LocalInkRepository.current ?: return
    val api = remember(repository) { InkToolsBridge.of(repository.library) }
    val scope = rememberCoroutineScope()
    var value by remember(api) { mutableStateOf<FingerModifiers?>(null) }
    LaunchedEffect(api) { value = runCatching { repository.io { api.fingerModifiers() } }.getOrNull() }
    val current = value?.takeIf { it.enabled } ?: return
    val options = FingerModifiers.choices(group).filter { api.isNative || it != FingerModifiers.FILL }
    PenGroup {
        Text(stringResource(R.string.settings_finger_held), style = MaterialTheme.typography.labelLarge)
        PenChoices(
            options.map { behaviorLabel(it) }, options.indexOf(current.of(group)),
            { index ->
                val next = current.with(group, options[index])
                value = next
                scope.launch {
                    runCatching { repository.io { api.setFingerModifiers(next) } }.onFailure { value = current }
                }
            }, Modifier.testTag("pen.heldFinger"),
        )
    }
}
