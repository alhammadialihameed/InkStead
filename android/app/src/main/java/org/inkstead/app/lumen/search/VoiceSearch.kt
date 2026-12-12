// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.search

import android.Manifest
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.withContext
import org.inkstead.app.R
import org.inkstead.app.audio.AudioRecorder
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.speech.SpeechBridge
import org.inkstead.app.speech.SpeechLibrary
import org.inkstead.app.speech.VoiceNoteRecorder
import org.inkstead.app.speech.deviceRamMb
import org.inkstead.inkdesign.InkIconButton
import java.util.concurrent.atomic.AtomicBoolean

@Composable
internal fun VoiceSearch(repository: InkRepository, onLeave: () -> Unit, onResult: (String) -> Unit) {
    val context = LocalContext.current
    val language = LocalConfiguration.current.locales[0].language
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val receive by rememberUpdatedState(onResult)
    val clear by rememberUpdatedState(onLeave)
    var resumed by remember { mutableStateOf(false) }
    var speech by remember(repository, language) { mutableStateOf<SpeechLibrary?>(null) }
    var session by remember { mutableStateOf<AtomicBoolean?>(null) }
    var message by remember { mutableStateOf<Int?>(null) }
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) resumed = true
            if (event == Lifecycle.Event.ON_STOP) clear()
            if (event == Lifecycle.Event.ON_PAUSE) {
                resumed = false
                session = null
                message = null
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(repository, language, resumed, repository.revision) {
        if (!resumed) return@LaunchedEffect
        speech = withContext(Dispatchers.IO) {
            runCatching {
                val support = SpeechBridge.support?.takeIf { it.engineBuiltIn }
                support?.library(repository.library)?.takeIf { lib ->
                    lib.speechModels(deviceRamMb(context)).any { it.installed && (!it.englishOnly || language == "en") }
                }
            }.getOrNull()
        }
    }
    val lib = speech ?: return
    fun begin() {
        message = R.string.voice_live_listening
        session = AtomicBoolean()
    }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { allowed ->
        if (allowed) begin() else message = R.string.daily_mic_denied
    }
    LaunchedEffect(session, resumed, language) {
        val stop = session ?: return@LaunchedEffect
        if (!resumed) return@LaunchedEffect
        try {
            val result = withContext(Dispatchers.IO) {
                listen(context, lib, language, stop) {
                    withContext(Dispatchers.Main) { message = R.string.voice_transcribing }
                }
            }
            if (result.isNotBlank()) receive(result)
            message = if (result.isBlank()) R.string.daily_speech_failed else null
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            message = R.string.daily_speech_failed
        } finally {
            if (session === stop) session = null
        }
    }
    Column(Modifier.widthIn(max = 112.dp)) {
        InkIconButton(
            painterResource(if (session == null) R.drawable.ic_mic else R.drawable.ic_stop),
            stringResource(if (session == null) R.string.daily_speak else R.string.daily_finish),
            {
                val active = session
                if (active != null) active.set(true)
                else if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED) begin()
                else permission.launch(Manifest.permission.RECORD_AUDIO)
            },
            modifier = Modifier.testTag("voiceSearch"),
            enabled = message != R.string.voice_transcribing,
        )
        message?.let { Text(stringResource(it)) }
    }
}

private const val RATE = 16_000

// One bounded utterance. Release the microphone before the blocking local inference pass.
// The library has one shared live session, also used by notebook and voice recordings.
private suspend fun listen(
    context: android.content.Context, lib: SpeechLibrary, language: String, stop: AtomicBoolean,
    processing: suspend () -> Unit,
): String {
    check(!AudioRecorder.isRecording && !VoiceNoteRecorder.isRecording)
    if (context.checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) return ""
    val mono = AudioFormat.CHANNEL_IN_MONO
    val pcm = AudioFormat.ENCODING_PCM_16BIT
    val minimum = AudioRecord.getMinBufferSize(RATE, mono, pcm)
    check(minimum > 0)
    val mic = AudioRecord(MediaRecorder.AudioSource.VOICE_RECOGNITION, RATE, mono, pcm, maxOf(minimum, RATE))
    val buffer = ShortArray(RATE / 20)
    var started = false
    try {
        var count = 0
        try {
            mic.startRecording()
            check(mic.recordingState == AudioRecord.RECORDSTATE_RECORDING)
            lib.startLiveTranscript(language, RATE)
            started = true
            while (!stop.get() && count < RATE * 10) {
                currentCoroutineContext().ensureActive()
                val n = mic.read(buffer, 0, buffer.size)
                check(n > 0)
                lib.pushLiveAudio(FloatArray(n) { buffer[it] / 32768f }, RATE)
                count += n
            }
        } finally {
            mic.release()
            buffer.fill(0)
        }
        processing()
        // The core schedules its first pass after three seconds, including silence.
        if (count < RATE * 3) lib.pushLiveAudio(FloatArray(RATE * 3 - count), RATE)
        lib.stepLiveTranscript()
        currentCoroutineContext().ensureActive()
        val result = lib.stopLiveTranscript()
        started = false
        return result?.stable.orEmpty().trim()
    } finally {
        if (started) lib.stopLiveTranscript()
    }
}
