// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.study

import android.app.NotificationManager
import android.content.Intent
import android.provider.Settings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import org.inkstead.app.R
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.knowledge.KbChip

/**
 * Settings › Study timer and focus (LRN-09, LRN-10): focus mode with the timer, the end sound,
 * and the Android extras, Do Not Disturb and screen pinning. All off by default but the sound.
 */
@Composable
fun TimerSettingsSection() {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    Text(
        text = stringResource(R.string.timer_settings),
        style = MaterialTheme.typography.labelMedium,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2),
    )
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column {
            Minutes(R.string.timer_set_block, TimerPrefs.FOCUS_MIN, 25, listOf(15, 25, 30, 45, 50, 60, 90))
            Minutes(R.string.timer_set_short, TimerPrefs.SHORT_MIN, 5, listOf(1, 3, 5, 10, 15))
            Minutes(R.string.timer_set_long, TimerPrefs.LONG_MIN, 15, listOf(10, 15, 20, 30))
            Minutes(R.string.timer_set_long_every, TimerPrefs.LONG_EVERY, 4, listOf(2, 3, 4, 5, 6), unit = false)
            Toggle(R.string.timer_set_auto_continue, TimerPrefs.AUTO_CONTINUE)
            Toggle(R.string.timer_set_daily_line, TimerPrefs.DAILY_LINE)
            Toggle(R.string.timer_set_focus_with_timer, TimerPrefs.FOCUS_WITH_TIMER)
            Toggle(R.string.timer_set_sound, TimerPrefs.END_SOUND)
            Toggle(R.string.timer_set_dnd, TimerPrefs.FOCUS_DND, body = R.string.timer_set_dnd_body) { on ->
                // Do Not Disturb needs the user's permission, given in the system settings.
                val nm = context.getSystemService(NotificationManager::class.java)
                if (on && nm?.isNotificationPolicyAccessGranted == false) {
                    runCatching { context.startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)) }
                }
            }
            Toggle(R.string.timer_set_pin, TimerPrefs.FOCUS_PIN, last = true)
        }
    }
}

/** A length in minutes (or a count, without [unit]) as a row of choices. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun Minutes(label: Int, key: String, default: Int, options: List<Int>, unit: Boolean = true) {
    val ink = LocalInkColors.current
    var value by remember { mutableIntStateOf(TimerPrefs.minutes(key, default)) }
    Column(Modifier.fillMaxWidth().padding(horizontal = Spacing.s4, vertical = Spacing.s3), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
        Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(Spacing.s2), verticalArrangement = Arrangement.spacedBy(Spacing.s2)) {
            for (m in (options + value).distinct().sorted()) {
                KbChip(if (unit) stringResource(R.string.study_quiz_minutes, m) else m.toString(), selected = m == value, tag = "timerSetting-$key-$m") {
                    value = m
                    TimerPrefs.setMinutes(key, m)
                    StudyTimer.refresh()
                }
            }
        }
    }
    HorizontalDivider(color = ink.outline)
}

@Composable
private fun Toggle(label: Int, key: String, body: Int? = null, last: Boolean = false, onChange: (Boolean) -> Unit = {}) {
    val ink = LocalInkColors.current
    val context = LocalContext.current
    var value by remember { mutableStateOf(TimerPrefs.get(context, key)) }
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .toggleable(value = value, role = Role.Switch, onValueChange = {
                value = it
                TimerPrefs.set(context, key, it)
                onChange(it)
            })
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .testTag("timerSetting-$key"),
    ) {
        Column(Modifier.weight(1f)) {
            Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
            body?.let { Text(stringResource(it), style = MaterialTheme.typography.bodySmall, color = ink.onSurfaceMuted) }
        }
        Switch(
            checked = value,
            onCheckedChange = null,
            colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent),
        )
    }
    if (!last) HorizontalDivider(color = ink.outline)
}
