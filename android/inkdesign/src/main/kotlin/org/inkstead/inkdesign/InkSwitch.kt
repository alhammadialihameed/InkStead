// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.inkdesign

import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchColors
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.design.InkTokens
import org.inkstead.app.design.LocalInkColors

/**
 * Switch (group 1, `design/elements/switch.json`): turns one setting on or off at once. Android ladder step:
 * native, the Material 3 Switch in the element's colors (no alpha; disabled is on-surface-disabled), with the check
 * on the knob when on. Use [InkSwitchRow] in a settings row, where the whole row flips it.
 *
 * Standing alone, the switch needs a [label] for TalkBack ("Off, Show streak, switch").
 */
@Composable
fun InkSwitch(
    checked: Boolean,
    onCheckedChange: ((Boolean) -> Unit)?,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val ink = LocalInkColors.current
    val haptics = LocalHapticFeedback.current
    val interactions = remember { MutableInteractionSource() }
    Switch(
        checked = checked,
        onCheckedChange = onCheckedChange?.let { change ->
            { on: Boolean ->
                // Android's toggle click (switch.json, motion).
                haptics.performHapticFeedback(if (on) HapticFeedbackType.ToggleOn else HapticFeedbackType.ToggleOff)
                change(on)
            }
        },
        enabled = enabled,
        thumbContent = if (checked) {
            { Icon(painterResource(InkIcon.Check.res), contentDescription = null, modifier = Modifier.size(SwitchDefaults.IconSize)) }
        } else {
            null
        },
        colors = inkSwitchColors(ink),
        interactionSource = interactions,
        modifier = modifier.inkFocusRing(interactions, SwitchTokens.focus(ink), corner = 16.dp),
    )
}

/**
 * A settings row with a switch at its trailing end (the variant "In a settings row"): [title], an optional [hint]
 * under it, and the whole row is the tap target. TalkBack reads it as one switch: "Off, Show streak, On the Study
 * screen, switch". At the largest text the label wraps and the switch stays centered on its first line.
 */
@Composable
fun InkSwitchRow(
    title: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    hint: String? = null,
    enabled: Boolean = true,
    /** A line under the hint that is part of the row, such as where the setting applies ("This device"). */
    below: (@Composable () -> Unit)? = null,
) {
    val ink = LocalInkColors.current
    val haptics = LocalHapticFeedback.current
    val interactions = remember { MutableInteractionSource() }
    val titleStyle = MaterialTheme.typography.bodyLarge
    // The switch's center on the first line's center: the line grows with the text size, the switch doesn't.
    val firstLine = with(LocalDensity.current) { titleStyle.lineHeight.toDp() }
    val switchTop = ((firstLine - SwitchHeight) / 2).coerceAtLeast(0.dp)
    Row(
        horizontalArrangement = Arrangement.spacedBy(16.dp),
        verticalAlignment = Alignment.Top,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 48.dp)
            .inkFocusRing(interactions, SwitchTokens.focus(ink), corner = 12.dp)
            .toggleable(
                value = checked,
                enabled = enabled,
                role = Role.Switch,
                interactionSource = interactions,
                indication = androidx.compose.material3.ripple(),
                onValueChange = { on ->
                    haptics.performHapticFeedback(if (on) HapticFeedbackType.ToggleOn else HapticFeedbackType.ToggleOff)
                    onCheckedChange(on)
                },
            )
            .padding(horizontal = 16.dp, vertical = 12.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(
                title,
                style = titleStyle,
                color = if (enabled) SwitchTokens.label(ink) else SwitchTokens.labelDisabled(ink),
            )
            if (hint != null) {
                Text(
                    hint,
                    style = MaterialTheme.typography.bodyMedium,
                    color = if (enabled) SwitchTokens.hint(ink) else SwitchTokens.labelDisabled(ink),
                )
            }
            below?.invoke()
        }
        // The row is the control; the switch only shows its state.
        Switch(
            checked = checked,
            onCheckedChange = null,
            enabled = enabled,
            thumbContent = if (checked) {
                { Icon(painterResource(InkIcon.Check.res), contentDescription = null, modifier = Modifier.size(SwitchDefaults.IconSize)) }
            } else {
                null
            },
            colors = inkSwitchColors(ink),
            modifier = Modifier.padding(top = switchTop),
        )
    }
}

/** The Material 3 Switch's height. */
private val SwitchHeight = 32.dp

/** switch.json's tokens on Material's slots: no alpha anywhere, disabled is on-surface-disabled. */
@Composable
private fun inkSwitchColors(ink: InkTokens.Colors): SwitchColors = SwitchDefaults.colors(
    checkedThumbColor = SwitchTokens.knobOn(ink),
    checkedTrackColor = SwitchTokens.trackOn(ink),
    checkedBorderColor = SwitchTokens.trackOn(ink),
    checkedIconColor = SwitchTokens.trackOn(ink),
    uncheckedThumbColor = SwitchTokens.knobOff(ink),
    uncheckedTrackColor = SwitchTokens.trackOff(ink),
    uncheckedBorderColor = SwitchTokens.edgeOff(ink),
    disabledCheckedThumbColor = SwitchTokens.knobDisabledOn(ink),
    disabledCheckedTrackColor = SwitchTokens.trackDisabledOn(ink),
    disabledCheckedBorderColor = SwitchTokens.trackDisabledOn(ink),
    disabledCheckedIconColor = SwitchTokens.trackDisabledOn(ink),
    disabledUncheckedThumbColor = SwitchTokens.knobDisabledOff(ink),
    disabledUncheckedTrackColor = SwitchTokens.trackDisabled(ink),
    disabledUncheckedBorderColor = SwitchTokens.edgeDisabled(ink),
)
