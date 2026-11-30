// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import androidx.compose.foundation.layout.Row
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import kotlinx.coroutines.delay
import org.inkstead.app.R
import org.inkstead.app.design.InkAlertDialog
import org.inkstead.inkdesign.InkButton
import org.inkstead.inkdesign.InkButtonStyle
import java.io.File

/** After this long a recording asks whether to go on (owner-kept rows, flow 5, `5:rec-keep-going`), as on Apple. */
const val ASK_AFTER_HOURS = 4

/** Whether a recording [elapsedMs] long that hasn't asked yet asks now. */
fun asksToKeepGoing(elapsedMs: Long, asked: Boolean, hours: Int = ASK_AFTER_HOURS): Boolean =
    !asked && hours > 0 && elapsedMs >= hours * 3_600_000L

/**
 * "Still recording?" once a recording has run [ASK_AFTER_HOURS] hours: Keep going, or Stop recording (which keeps
 * everything up to now). Shown over whatever screen is open, once per recording; the recording goes on while it asks.
 */
@Composable
fun LongRecordingAsk() {
    val live by AudioRecorder.live.collectAsState()
    val id = live?.id ?: return
    var asked by remember(id) { mutableStateOf(false) }
    var showing by remember(id) { mutableStateOf(false) }
    LaunchedEffect(id) {
        while (!asked) {
            val l = AudioRecorder.live.value ?: break
            if (asksToKeepGoing(l.elapsedAt(AudioRecorder.now()), asked)) {
                asked = true
                showing = true
            }
            delay(30_000)
        }
    }
    if (!showing) return
    LongRecordingDialog(
        onKeepGoing = { showing = false },
        onStop = {
            showing = false
            AudioRecorder.stop()
        },
    )
}

/** The question of [LongRecordingAsk]. Closing it keeps the recording going. */
@Composable
internal fun LongRecordingDialog(onKeepGoing: () -> Unit, onStop: () -> Unit) {
    InkAlertDialog(
        onDismissRequest = onKeepGoing,
        modifier = Modifier.testTag("recKeepGoing"),
        title = { Text(stringResource(R.string.rec_keep_going_title)) },
        text = { Text(stringResource(R.string.rec_keep_going_text, ASK_AFTER_HOURS)) },
        confirmButton = {
            InkButton(stringResource(R.string.rec_keep_going), onKeepGoing, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("recKeepGoingYes"))
        },
        dismissButton = {
            InkButton(stringResource(R.string.rec_stop_recording), onStop, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("recKeepGoingStop"))
        },
    )
}

/** Recording with little storage left: Record anyway, Free up space (the device's storage page) or Cancel. */
@Composable
internal fun LowStorageDialog(freeMb: Long, onRecord: () -> Unit, onFreeUp: () -> Unit, onCancel: () -> Unit) {
    InkAlertDialog(
        onDismissRequest = onCancel,
        title = { Text(stringResource(R.string.audio_low_storage_title)) },
        text = { Text(stringResource(R.string.audio_low_storage_text, freeMb)) },
        confirmButton = { InkButton(stringResource(R.string.audio_record_anyway), onRecord, style = InkButtonStyle.Quiet) },
        dismissButton = {
            Row {
                // Free up space (owner-kept rows, flow 5, `5:rec-storage`): the device's storage page.
                InkButton(stringResource(R.string.rec_free_up_space), onFreeUp, style = InkButtonStyle.Quiet, modifier = Modifier.testTag("recFreeUpSpace"))
                InkButton(stringResource(R.string.cancel), onCancel, style = InkButtonStyle.Quiet)
            }
        },
    )
}

/**
 * The files Export with transcript shares, written to [dir]: [audio] under the recording's [title], then its
 * [transcript] as Markdown when there is one.
 */
internal fun recordingFiles(audio: File, dir: File, title: String, ext: String, transcript: String?): List<File> {
    val name = title.replace(Regex("[\\\\/:*?\"<>|]"), " ").trim().ifEmpty { "Recording" }
    val copy = audio.copyTo(File(dir, "$name.$ext"), overwrite = true)
    val text = transcript?.takeIf { it.isNotBlank() }?.let { File(dir, "$name.md").apply { writeText(it) } }
    return listOfNotNull(copy, text)
}
