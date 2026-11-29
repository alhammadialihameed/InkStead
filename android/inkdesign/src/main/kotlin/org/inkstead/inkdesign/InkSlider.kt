// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.LocalEink
import org.inkstead.app.design.LocalInkColors
import kotlin.math.roundToInt

/**
 * Slider (group 1, `design/elements/slider.json`): picks a value in a range by dragging, the [label] and its
 * [valueText] above, a [hint] in words below. Android ladder step: native, the Material 3 Slider (the bar thumb),
 * in the element's colors with no alpha. [steps] gives the stops between the ends (0 for continuous); the platform's
 * tick plays at each stop and at the ends. TalkBack: "Target retention, 90 percent, slider".
 *
 * [onValue] follows the finger; [onValueEnd] comes once when the finger lifts or the track is tapped, for screens
 * that save or apply only then (eye comfort strength, text size). In e-ink mode [onValue] also comes only then, while
 * the bar still follows the finger. The same names on all three platforms.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun InkSlider(
    label: String,
    value: Float,
    onValue: (Float) -> Unit,
    valueText: String,
    modifier: Modifier = Modifier,
    valueRange: ClosedFloatingPointRange<Float> = 0f..1f,
    steps: Int = 0,
    hint: String? = null,
    enabled: Boolean = true,
    onValueEnd: ((Float) -> Unit)? = null,
    /**
     * False where the screen shows the label and value itself, beside the bar (the replay timeline, text size): the
     * bar alone then, [label] and [valueText] still read with it, and [modifier] (a test tag, a weight) on the bar.
     */
    showLabel: Boolean = true,
) {
    val ink = LocalInkColors.current
    val eink = LocalEink.current
    val haptics = LocalHapticFeedback.current
    // While a finger is on it in e-ink mode: where the bar is, not yet reported.
    var dragging by remember { mutableStateOf<Float?>(null) }
    val shown = dragging ?: value
    // The last value reported or dragged to: the end comes before [value] has caught up with it.
    val last = remember { floatArrayOf(value) }
    if (dragging == null) last[0] = value
    val interactions = remember { MutableInteractionSource() }
    val colors = SliderDefaults.colors(
        thumbColor = SliderTokens.fill(ink),
        activeTrackColor = SliderTokens.fill(ink),
        inactiveTrackColor = SliderTokens.track(ink),
        activeTickColor = SliderTokens.fill(ink),
        inactiveTickColor = SliderTokens.fill(ink),
        disabledThumbColor = SliderTokens.fillDisabled(ink),
        disabledActiveTrackColor = SliderTokens.fillDisabled(ink),
        disabledInactiveTrackColor = SliderTokens.trackDisabled(ink),
        disabledActiveTickColor = SliderTokens.fillDisabled(ink),
        disabledInactiveTickColor = SliderTokens.fillDisabled(ink),
    )
    val muted = if (enabled) SliderTokens.value(ink) else SliderTokens.labelDisabled(ink)
    val bar: @Composable (Modifier) -> Unit = { barModifier ->
        Slider(
            value = shown,
            onValueChange = { next ->
                if (stopOf(next, valueRange, steps) != stopOf(shown, valueRange, steps)) {
                    haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                }
                last[0] = next
                if (eink) dragging = next else onValue(next)
            },
            onValueChangeFinished = {
                val end = last[0]
                dragging = null
                if (eink) onValue(end)
                onValueEnd?.invoke(end)
            },
            enabled = enabled,
            valueRange = valueRange,
            steps = steps,
            interactionSource = interactions,
            colors = colors,
            // Material's bar is 44 dp tall and the slider as tall as its bar: 48 dp makes the touch target 48 dp.
            thumb = {
                SliderDefaults.Thumb(
                    interactionSource = interactions,
                    colors = colors,
                    enabled = enabled,
                    thumbSize = DpSize(4.dp, 48.dp),
                )
            },
            modifier = barModifier
                .fillMaxWidth()
                .inkFocusRing(interactions, SliderTokens.focus(ink), corner = 12.dp)
                .semantics {
                    contentDescription = label
                    stateDescription = valueText
                },
        )
    }
    if (!showLabel && hint == null) {
        bar(modifier)
        return
    }
    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        // Read once, with the slider.
        if (showLabel) {
            SideOrUnder(Modifier.fillMaxWidth().clearAndSetSemantics {}) {
                Text(label, style = MaterialTheme.typography.bodyLarge, color = if (enabled) SliderTokens.label(ink) else SliderTokens.labelDisabled(ink))
                Text(valueText, style = MaterialTheme.typography.bodyLarge, color = muted)
            }
        }
        bar(Modifier)
        if (hint != null) Text(hint, style = MaterialTheme.typography.bodyMedium, color = muted)
    }
}

/** The stop (or end, for a continuous slider) [value] is at: the tick plays when it changes. */
private fun stopOf(value: Float, range: ClosedFloatingPointRange<Float>, steps: Int): Int {
    val span = range.endInclusive - range.start
    if (span <= 0f) return 0
    val t = ((value - range.start) / span).coerceIn(0f, 1f)
    return if (steps > 0) (t * (steps + 1)).roundToInt() else when (t) {
        0f -> 0
        1f -> 2
        else -> 1
    }
}
