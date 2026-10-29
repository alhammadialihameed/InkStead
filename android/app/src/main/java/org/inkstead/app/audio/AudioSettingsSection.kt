// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.canvas.CvChip
import org.inkstead.app.design.InkTokens.Size
import org.inkstead.app.design.InkTokens.Spacing
import org.inkstead.app.design.LocalInkColors

/**
 * The M5 audio settings (AUD-01 to AUD-06): recording quality, microphone, noise suppression,
 * the notice, resuming after an interruption, taps on ink, playback, and the space audio takes
 * per notebook. The values live on this device; an open editor picks changes up at once.
 */
@Composable
fun AudioSettingsSection(lib: AudioLibrary?) {
    val context = LocalContext.current
    val prefs = remember(context) { AudioPrefs(context) }
    var s by remember { mutableStateOf(prefs.load()) }
    fun set(next: AudioSettings) {
        s = next
        prefs.save(next)
    }

    Group(stringResource(R.string.audio_settings_recording)) {
        Choices(R.string.audio_set_quality, AudioQuality.entries.map { it.key to qualityLabel(it.bitrate) }, s.quality.key) { set(s.copy(quality = AudioQuality.of(it))) }
        Choices(
            R.string.audio_set_mic,
            listOf(
                MicSource.Automatic.key to stringResource(R.string.audio_mic_auto),
                MicSource.BuiltIn.key to stringResource(R.string.audio_mic_builtin),
                MicSource.External.key to stringResource(R.string.audio_mic_external),
            ),
            s.micSource.key,
        ) { set(s.copy(micSource = MicSource.of(it))) }
        Toggle(R.string.audio_set_noise, s.noiseSuppression) { set(s.copy(noiseSuppression = it)) }
        Toggle(R.string.audio_set_notice, s.notice) { set(s.copy(notice = it)) }
        Toggle(R.string.audio_set_auto_resume, s.autoResume) { set(s.copy(autoResume = it)) }
    }
    Group(stringResource(R.string.audio_settings_playback)) {
        Choices(R.string.audio_set_lead_in, AudioChoices.leadIns.map { it.toString() to stringResource(R.string.audio_seconds_short, it) }, s.leadInS.toString()) {
            set(s.copy(leadInS = it.toInt()))
        }
        Choices(
            R.string.audio_set_tap_marks,
            listOf(
                TapMarks.Dotted.key to stringResource(R.string.audio_marks_dotted),
                TapMarks.Glow.key to stringResource(R.string.audio_marks_glow),
                TapMarks.Nothing.key to stringResource(R.string.audio_marks_nothing),
            ),
            s.tapMarks.key,
        ) { set(s.copy(tapMarks = TapMarks.of(it))) }
        Choices(R.string.audio_set_skip, AudioChoices.skipSteps.map { it.toString() to stringResource(R.string.audio_seconds_short, it) }, s.skipS.toString()) {
            set(s.copy(skipS = it.toInt()))
        }
        Choices(R.string.audio_set_speed, PlaybackSpeeds.steps.map { it.toString() to PlaybackSpeeds.label(it) }, s.defaultSpeed.toString()) {
            set(s.copy(defaultSpeed = it.toFloat()))
        }
    }
    if (lib != null) {
        var usage by remember { mutableStateOf<List<AudioUsage>?>(null) }
        LaunchedEffect(lib) { usage = withContext(Dispatchers.IO) { runCatching { lib.audioUsage() }.getOrDefault(emptyList()) } }
        Group(stringResource(R.string.audio_settings_space)) {
            val list = usage.orEmpty()
            if (list.isEmpty()) {
                Text(
                    stringResource(if (usage == null) R.string.audio_space_loading else R.string.audio_space_none),
                    style = MaterialTheme.typography.bodyMedium,
                    color = LocalInkColors.current.onSurfaceMuted,
                    modifier = Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s3),
                )
            }
            list.forEach { u ->
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    modifier = Modifier.fillMaxWidth().heightIn(min = Size.hitTarget).padding(horizontal = Spacing.s4, vertical = Spacing.s2).testTag("audioUsage"),
                ) {
                    Column(Modifier.weight(1f)) {
                        Text(u.path.removeSuffix(".ink"), style = MaterialTheme.typography.bodyLarge, color = LocalInkColors.current.onSurface)
                        Text(
                            androidx.compose.ui.res.pluralStringResource(R.plurals.audio_count, u.recordings, u.recordings),
                            style = MaterialTheme.typography.bodySmall,
                            color = LocalInkColors.current.onSurfaceMuted,
                        )
                    }
                    Text(android.text.format.Formatter.formatShortFileSize(context, u.bytes), style = MaterialTheme.typography.bodyMedium, color = LocalInkColors.current.onSurfaceMuted)
                }
                HorizontalDivider(color = LocalInkColors.current.outline)
            }
        }
    }
}

@Composable
private fun Group(title: String, content: @Composable () -> Unit) {
    val ink = LocalInkColors.current
    Text(
        text = title,
        style = MaterialTheme.typography.labelMedium,
        color = ink.onSurfaceMuted,
        modifier = Modifier.padding(start = Spacing.s4, top = Spacing.s6, bottom = Spacing.s2),
    )
    Surface(color = ink.surfaceRaised, shape = MaterialTheme.shapes.large, modifier = Modifier.fillMaxWidth()) {
        Column { content() }
    }
}

@Composable
private fun Toggle(label: Int, value: Boolean, onChange: (Boolean) -> Unit) {
    val ink = LocalInkColors.current
    Row(
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier
            .fillMaxWidth()
            .toggleable(value = value, role = Role.Switch, onValueChange = onChange)
            .heightIn(min = Size.hitTarget)
            .padding(horizontal = Spacing.s4, vertical = Spacing.s2)
            .testTag("audioSetting-$label"),
    ) {
        Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface, modifier = Modifier.weight(1f))
        Switch(checked = value, onCheckedChange = null, colors = SwitchDefaults.colors(checkedTrackColor = ink.accent, checkedThumbColor = ink.onAccent))
    }
    HorizontalDivider(color = ink.outline)
}

@Composable
private fun Choices(label: Int, options: List<Pair<String, String>>, selected: String, onPick: (String) -> Unit) {
    val ink = LocalInkColors.current
    Column(Modifier.padding(horizontal = Spacing.s4, vertical = Spacing.s2)) {
        Text(stringResource(label), style = MaterialTheme.typography.bodyLarge, color = ink.onSurface)
        Row(
            horizontalArrangement = Arrangement.spacedBy(Spacing.s2),
            modifier = Modifier.padding(top = Spacing.s2).horizontalScroll(rememberScrollState()),
        ) {
            options.forEach { (value, text) -> CvChip(text, value == selected, { onPick(value) }) }
        }
    }
    HorizontalDivider(color = ink.outline, modifier = Modifier.padding(top = 2.dp))
}
