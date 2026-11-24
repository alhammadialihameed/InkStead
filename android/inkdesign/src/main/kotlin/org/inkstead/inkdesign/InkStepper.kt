// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedIconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.path
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.ProgressBarRangeInfo
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.progressBarRangeInfo
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.setProgress
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import org.inkstead.app.design.LocalInkColors

/**
 * Stepper (group 1, `design/elements/stepper.json`): raises or lowers a small whole number one [step] at a time, the
 * number in view: new cards a day. Android ladder step: own control (Material 3 has no stepper), a row of two
 * OutlinedIconButtons with the value between them; at a limit its button is disabled. Holding a button repeats the
 * step, faster after a second. TalkBack reads "New cards a day, 20" and can adjust it; the buttons are [fewerLabel]
 * and [moreLabel] ("Fewer", "More"), which the app passes in its language.
 */
@Composable
fun InkStepper(
    label: String,
    value: Int,
    onValueChange: (Int) -> Unit,
    range: IntRange,
    fewerLabel: String,
    moreLabel: String,
    modifier: Modifier = Modifier,
    step: Int = 1,
    hint: String? = null,
    enabled: Boolean = true,
    valueText: String = value.toString(),
) {
    val ink = LocalInkColors.current
    val textColor = if (enabled) StepperTokens.label(ink) else StepperTokens.labelDisabled(ink)
    SideOrUnder(
        modifier.fillMaxWidth().semantics(mergeDescendants = false) {
            contentDescription = label
            stateDescription = valueText
            progressBarRangeInfo = ProgressBarRangeInfo(value.toFloat(), range.first.toFloat()..range.last.toFloat(), steps = 0)
            if (enabled) {
                setProgress { target ->
                    val next = (Math.round(target / step) * step).coerceIn(range.first, range.last)
                    if (next != value) onValueChange(next)
                    true
                }
            }
        },
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(label, style = MaterialTheme.typography.bodyLarge, color = textColor)
            if (hint != null) {
                Text(hint, style = MaterialTheme.typography.bodyMedium, color = if (enabled) StepperTokens.hint(ink) else StepperTokens.labelDisabled(ink))
            }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            // − at the leading side, + at the trailing side (the right and the left in Arabic).
            StepButton(MinusIcon, null, fewerLabel, enabled && value - step >= range.first) {
                onValueChange((value - step).coerceAtLeast(range.first))
            }
            Text(
                valueText,
                style = MaterialTheme.typography.titleMedium,
                color = if (enabled) StepperTokens.value(ink) else StepperTokens.labelDisabled(ink),
                textAlign = TextAlign.Center,
                modifier = Modifier.widthIn(min = 40.dp),
            )
            StepButton(null, InkIcon.Plus, moreLabel, enabled && value + step <= range.last) {
                onValueChange((value + step).coerceAtMost(range.last))
            }
        }
    }
}

/** One of the stepper's round buttons: a tap is one step, holding repeats it, faster after a second. */
@Composable
private fun StepButton(vector: ImageVector?, icon: InkIcon?, label: String, enabled: Boolean, onStep: () -> Unit) {
    val ink = LocalInkColors.current
    val haptics = LocalHapticFeedback.current
    val interactions = remember { MutableInteractionSource() }
    val pressed by interactions.collectIsPressedAsState()
    val step by rememberUpdatedState(onStep)
    var repeated by remember { mutableStateOf(false) }
    LaunchedEffect(pressed, enabled) {
        if (!pressed || !enabled) return@LaunchedEffect
        repeated = false
        delay(500)
        var held = 500L
        while (true) {
            repeated = true
            haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
            step()
            val wait = if (held < 1500) 150L else 50L
            delay(wait)
            held += wait
        }
    }
    OutlinedIconButton(
        onClick = {
            // A hold already stepped; the release that ends it is no extra step.
            if (repeated) {
                repeated = false
            } else {
                haptics.performHapticFeedback(HapticFeedbackType.SegmentTick)
                onStep()
            }
        },
        enabled = enabled,
        interactionSource = interactions,
        border = BorderStroke(1.dp, if (enabled) StepperTokens.edge(ink) else StepperTokens.edgeDisabled(ink)),
        colors = IconButtonDefaults.outlinedIconButtonColors(
            contentColor = StepperTokens.symbol(ink),
            disabledContentColor = StepperTokens.symbolDisabled(ink),
        ),
        modifier = Modifier
            .size(48.dp)
            .inkFocusRing(interactions, StepperTokens.focus(ink), corner = 24.dp)
            .semantics { contentDescription = label },
    ) {
        when {
            icon != null -> Icon(painterResource(icon.res), contentDescription = null)
            vector != null -> Icon(vector, contentDescription = null)
        }
    }
}

/** The minus of design/icons' plus (its horizontal stroke): design/icons has no minus of its own yet. */
private val MinusIcon: ImageVector = ImageVector.Builder("Minus", 24.dp, 24.dp, 24f, 24f).apply {
    path(
        stroke = SolidColor(androidx.compose.ui.graphics.Color.Black),
        strokeLineWidth = 1.75f,
        strokeLineCap = StrokeCap.Round,
        strokeLineJoin = StrokeJoin.Round,
    ) {
        moveTo(5f, 12f)
        horizontalLineTo(19f)
    }
}.build()
