// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.notebook

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.editor.PenBoxActions
import org.inkstead.app.editor.mmLabel
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.selectableGroup
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.semantics.Role
import kotlinx.coroutines.launch
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.editor.LocalInkRepository
import org.inkstead.app.editor.behaviorLabel
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.PenPressure
import org.inkstead.app.ink.PressureCurveChoice
import org.inkstead.app.ink.Watercolor
import org.inkstead.app.inktools.FingerModifiers
import org.inkstead.app.inktools.InkToolsBridge
import org.inkstead.app.ui.LocalAppSettings
import org.inkstead.app.ui.pressureCurveTitle
import org.inkstead.inkdesign.InkSwitchRow
import org.inkstead.inkdesign.InkSlider
import kotlin.math.abs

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
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(stringResource(R.string.width), style = MaterialTheme.typography.labelLarge)
        PenChoices(
            options = choices.map { stringResource(R.string.width_mm, mmLabel(it)) },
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
        Text(stringResource(R.string.cv_color), style = MaterialTheme.typography.labelLarge)
        Row(Modifier.fillMaxWidth().testTag("penColors")) {
            Row(Modifier.weight(1f, fill = false).horizontalScroll(rememberScrollState())) {
                colors.forEach { color -> Swatch(color, color.equals(style.color, true)) { actions.onColor(color) } }
            }
            Swatch(null, colors.none { it.equals(style.color, true) }, "lumen.penWheel", onWheel)
        }
    }
}

@Composable
private fun PenChoices(options: List<String>, selected: Int, onSelect: (Int) -> Unit, modifier: Modifier) {
    val ink = LocalInkColors.current
    FlowRow(modifier.selectableGroup(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        options.forEachIndexed { index, label ->
            val active = index == selected
            Box(
                Modifier.sizeIn(minWidth = 48.dp, minHeight = 48.dp)
                    .selectable(active, role = Role.RadioButton) { onSelect(index) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    Modifier.background(if (active) ink.accent else ink.surfaceSunken, RoundedCornerShape(50))
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    color = if (active) ink.onAccent else ink.onSurface,
                    style = MaterialTheme.typography.labelLarge,
                )
            }
        }
    }
}

@Composable
internal fun PenPreferences(state: EditorState, actions: PenBoxActions) {
    val pen = state.lastPen
    if (pen == PenTool.Watercolor) {
        actions.onWatercolorWetness?.let { change ->
            val steps = Watercolor.WETNESS_STEPS
            Text(stringResource(R.string.cv_watercolor_wetness), style = MaterialTheme.typography.labelLarge)
            PenChoices(
                listOf(R.string.cv_watercolor_dry, R.string.cv_watercolor_medium, R.string.cv_watercolor_wet).map { stringResource(it) },
                Watercolor.wetnessStep(actions.watercolorWetness, steps), { change(steps[it]) }, Modifier.testTag("watercolorWetness"),
            )
        }
        actions.onWatercolorTexture?.let { change ->
            InkSwitchRow(stringResource(R.string.cv_watercolor_texture), actions.watercolorTexture, change, Modifier.testTag("watercolorTexture"))
        }
    }
    FingerModifiers.groupOf(pen.name.lowercase())?.let { HeldFinger(it) }
    if (pen == PenTool.Highlighter) actions.onHighlighterFill?.let {
        org.inkstead.app.editor.HighlighterFill(state, actions, it)
    }
    LocalAppSettings.current?.let { settings ->
        Text(stringResource(R.string.settings_pressure), style = MaterialTheme.typography.labelLarge)
        val choices = PressureCurveChoice.entries
        PenChoices(
            choices.map { stringResource(pressureCurveTitle(it)) },
            PenPressure.choice(settings.pressureCurve)?.ordinal ?: -1,
            { settings.updatePressureCurve(choices[it]) }, Modifier.testTag("pen.pressure"),
        )
    }
    actions.fingerDrawing?.let { (on, toggle) ->
        InkSwitchRow(stringResource(R.string.settings_draw_finger), on, { toggle() }, Modifier.testTag("pen.drawFinger"))
    }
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
