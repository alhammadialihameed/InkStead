// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.voice

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.audio.AudioTime
import org.inkstead.app.audio.Recording
import org.inkstead.app.audio.TimeLink
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.speech.SpeechJobState
import org.inkstead.app.speech.audioLibraryPath

internal val LocalOpenRecording = compositionLocalOf<((TimeLink) -> Unit)?> { null }

internal data class VoiceRecording(val path: String, val book: String, val recording: Recording, val job: SpeechJobState?)

@Composable
internal fun RecordingRow(row: VoiceRecording, onOpen: (TimeLink) -> Unit, modifier: Modifier) {
    val ink = LocalInkColors.current
    val rec = row.recording
    val time = voiceTime(AudioTime.format(rec.durationMs, AudioTime.wantsArabicDigits(LocalConfiguration.current.locales[0])))
    val state = when (row.job) {
        SpeechJobState.Paused -> R.string.transcript_paused
        SpeechJobState.WaitingModel -> R.string.speech_waiting_model
        SpeechJobState.NoSpeech -> R.string.transcript_no_speech_title
        SpeechJobState.Failed -> R.string.speech_failed
        SpeechJobState.Running -> R.string.voice_transcribing
        SpeechJobState.Queued -> R.string.shell_queued
        SpeechJobState.Done -> R.string.shell_transcribed
        null -> if (rec.transcript == null) R.string.voice_not_transcribed else R.string.shell_transcribed
    }
    Column(
        modifier.clickable(role = Role.Button) {
            onOpen(TimeLink(row.path, rec.id, rec.ext, 0L, audioLibraryPath(row.path, rec)))
        }.heightIn(min = 48.dp).padding(12.dp).testTag("voiceRecording"),
    ) {
        Text(rec.title, color = ink.onSurface, style = MaterialTheme.typography.titleSmall)
        Text("${stringResource(state)} · $time · ${row.book}", color = ink.onSurfaceMuted, style = MaterialTheme.typography.bodySmall)
    }
}
