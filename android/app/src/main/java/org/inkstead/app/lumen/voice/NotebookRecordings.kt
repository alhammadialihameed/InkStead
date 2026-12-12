// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Icon
import androidx.compose.ui.res.painterResource
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.audio.AudioTime
import org.inkstead.app.audio.TimeLink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.lumen.library.lumenSegment
import org.inkstead.app.speech.RecordingList
import org.inkstead.app.speech.RecordingSummary
import org.inkstead.app.speech.SpeechJobState
import org.inkstead.app.speech.VoiceConversation
import org.inkstead.app.ui.formatDate
import org.inkstead.inkdesign.InkButton

internal val LocalOpenRecording = compositionLocalOf<((TimeLink) -> Unit)?> { null }

internal fun LazyListScope.recordingSection(list: RecordingList, more: () -> Unit, open: (RecordingSummary) -> Unit, enabled: Boolean = true) {
    item {
        Column(Modifier.padding(vertical = 12.dp)) {
            Text(stringResource(R.string.info_recordings), style = MaterialTheme.typography.titleMedium, color = LocalInkColors.current.onSurface)
            if (!list.loading && !list.failed && list.total == 0L) {
                Text(stringResource(R.string.recording_empty), color = LocalInkColors.current.onSurfaceMuted)
            }
        }
    }
    itemsIndexed(list.rows) { i, row ->
        RecordingRow(row, list.jobs[row.path], open, enabled, Modifier.fillMaxWidth().lumenSegment(i, list.rows.size))
    }
    item {
        when {
            list.loading -> Text(stringResource(R.string.recording_loading), color = LocalInkColors.current.onSurfaceMuted)
            list.failed -> InkButton(stringResource(R.string.recording_retry), more)
            list.offset < list.total -> InkButton(stringResource(R.string.recording_more), more, Modifier.testTag("recordingsMore"))
        }
    }
}

@Composable
private fun RecordingRow(row: RecordingSummary, job: SpeechJobState?, onOpen: (RecordingSummary) -> Unit, enabled: Boolean, modifier: Modifier) {
    val ink = LocalInkColors.current
    val time = voiceTime(AudioTime.format(row.durationMs, AudioTime.wantsArabicDigits(LocalConfiguration.current.locales[0])))
    val source = if (row.owner == VoiceConversation.INBOX) stringResource(R.string.voice_inbox)
        else row.owner.substringAfterLast('/').substringBeforeLast('.')
    val state = when (job) {
        SpeechJobState.Paused -> R.string.transcript_paused
        SpeechJobState.WaitingModel -> R.string.speech_waiting_model
        SpeechJobState.NoSpeech -> R.string.transcript_no_speech_title
        SpeechJobState.Failed -> R.string.speech_failed
        SpeechJobState.Running -> R.string.voice_transcribing
        SpeechJobState.Queued -> R.string.shell_queued
        SpeechJobState.Done, null -> if (row.hasTranscript) R.string.shell_transcribed else R.string.voice_not_transcribed
    }
    Row(modifier.clickable(enabled = enabled, role = Role.Button) { onOpen(row) }
        .heightIn(min = 60.dp).padding(horizontal = 14.dp, vertical = 10.dp).testTag("voiceRecording"),
        horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(painterResource(R.drawable.ic_mic), null,
            Modifier.size(40.dp).background(ink.surfaceSunken, CircleShape).padding(9.dp), tint = ink.onSurface)
        Column(Modifier.weight(1f)) {
            Text(row.title.ifBlank { source }, color = ink.onSurface, style = MaterialTheme.typography.titleSmall)
            val date = formatDate(LocalContext.current, row.startedMs)
            Text("\u2068$source\u2069 · $date · $time", color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodySmall)
            row.waveform?.takeIf { it.isNotEmpty() }?.let { bars ->
                Canvas(Modifier.widthIn(max = 180.dp).fillMaxWidth().height(28.dp).padding(vertical = 4.dp).testTag("recordingWave")) {
                    val step = size.width / bars.size
                    bars.forEachIndexed { index, level ->
                        val x = (index + 0.5f) * step
                        val half = center.y * level.coerceIn(0.06f, 1f)
                        drawLine(ink.accent, Offset(x, center.y - half), Offset(x, center.y + half), step * 0.55f, StrokeCap.Round)
                    }
                }
            }
            Text(stringResource(state), color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodySmall)
            if (!row.local) Text(stringResource(R.string.audio_not_on_device), color = ink.onSurface, style = MaterialTheme.typography.bodySmall)
        }
    }
}
