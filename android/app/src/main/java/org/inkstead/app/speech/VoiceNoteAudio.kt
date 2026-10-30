// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import android.content.Context
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.inkstead.app.audio.AudioPlayer
import org.inkstead.app.audio.AudioQuality
import org.inkstead.app.audio.AudioRecorder
import org.inkstead.app.audio.AudioSettings
import org.inkstead.app.audio.MicEncoder
import java.util.concurrent.Executors

/**
 * The microphone side of a voice note (AUD-07): the same encoder as a notebook recording
 * (AUD-01), writing ADTS frames to the chunk the core names. The core keeps a journal, so a
 * crash leaves a note it repairs at the next launch. Call it on the main thread.
 */
object VoiceNoteRecorder {
    data class Live(val conversation: String, val startedAt: Long, val locked: Boolean)

    sealed interface Result {
        data class Sent(val message: VoiceMessage) : Result
        data object TooShort : Result
        data class Failed(val error: Throwable) : Result
    }

    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-voice").apply { isDaemon = true } }

    private val _live = MutableStateFlow<Live?>(null)
    val live: StateFlow<Live?> = _live.asStateFlow()

    private val _level = MutableStateFlow(0f)
    val level: StateFlow<Float> = _level.asStateFlow()

    private var mic: MicEncoder? = null
    private var lib: SpeechLibrary? = null

    val isRecording: Boolean get() = _live.value != null

    /** Starts recording into [conversation]. Returns the failure, or null when it runs. */
    fun start(context: Context, library: SpeechLibrary, conversation: String, locked: Boolean): Throwable? {
        if (isRecording) return null
        if (AudioRecorder.isRecording) return IllegalStateException("A notebook is recording")
        AudioPlayer.pause()
        VoicePlayer.stop()
        val encoder = MicEncoder(context.applicationContext, AudioSettings(quality = AudioQuality.Speech), listener)
        return try {
            val start = library.startVoiceNote(conversation)
            try {
                // One chunk: a voice note never reaches the core's rotation size.
                encoder.start(start.chunkPath, MAX_MS, AudioQuality.Speech.bitrate) { error("One chunk only") }
            } catch (e: Exception) {
                runCatching { library.cancelVoiceNote() }
                throw e
            }
            mic = encoder
            lib = library
            _live.value = Live(conversation, SystemClock.elapsedRealtime(), locked)
            null
        } catch (e: Exception) {
            Log.w(TAG, "Could not start a voice note", e)
            e
        }
    }

    fun lock() {
        _live.value = _live.value?.copy(locked = true)
    }

    fun elapsedMs(now: Long = SystemClock.elapsedRealtime()): Long = _live.value?.let { now - it.startedAt } ?: 0

    /** Stops and sends; [done] runs on the main thread. */
    fun finish(done: (Result) -> Unit) {
        val m = mic ?: return
        val l = lib ?: return
        mic = null
        lib = null
        _live.value = null
        _level.value = 0f
        worker.execute {
            val result = runCatching {
                m.stop()
                l.finishVoiceNote()
            }.fold(
                onSuccess = { if (it == null) Result.TooShort else Result.Sent(it) },
                onFailure = { Result.Failed(it) },
            )
            main.post { done(result) }
        }
    }

    fun cancel() {
        val m = mic ?: return
        val l = lib ?: return
        mic = null
        lib = null
        _live.value = null
        _level.value = 0f
        worker.execute {
            runCatching {
                m.stop()
                l.cancelVoiceNote()
            }.onFailure { Log.w(TAG, "Cancelling the voice note failed", it) }
        }
    }

    private val listener = object : MicEncoder.Listener {
        override fun onLevel(level: Float) {
            _level.value = level
        }

        override fun onSilenced(silenced: Boolean, reason: String) {}

        override fun onRoute(to: String) {}

        override fun onLowStorage() {
            main.post { finish {} }
        }

        override fun onError(e: Throwable) {
            Log.w(TAG, "Voice note recording failed", e)
            main.post { cancel() }
        }
    }

    /** Voice notes stop on their own after 8 hours, like recordings (AUD-04). */
    private const val MAX_MS = 8L * 3_600_000
    private const val TAG = "VoiceNoteRecorder"
}

/** Plays one voice note at a time, with the position for the word highlight (AUD-07 point 5). */
object VoicePlayer {
    data class State(val messageId: String, val playing: Boolean, val positionMs: Long, val durationMs: Long)

    private val main = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null

    private val _state = MutableStateFlow<State?>(null)
    val state: StateFlow<State?> = _state.asStateFlow()

    private val tick = object : Runnable {
        override fun run() {
            val p = player ?: return
            val s = _state.value ?: return
            _state.value = s.copy(positionMs = p.currentPosition.toLong(), playing = p.isPlaying)
            if (p.isPlaying) main.postDelayed(this, 50)
        }
    }

    fun toggle(id: String, path: String) {
        val s = _state.value
        if (s?.messageId == id && s.playing) pause() else play(id, path, null)
    }

    fun play(id: String, path: String, fromMs: Long?) {
        if (_state.value?.messageId != id || player == null) {
            stop()
            val p = runCatching {
                MediaPlayer().apply {
                    setDataSource(path)
                    prepare()
                }
            }.onFailure { Log.w("VoicePlayer", "Could not play $path", it) }.getOrNull() ?: return
            p.setOnCompletionListener {
                _state.value = _state.value?.copy(playing = false, positionMs = 0)
            }
            player = p
            _state.value = State(id, false, 0, p.duration.toLong())
        }
        val p = player ?: return
        if (fromMs != null) p.seekTo(fromMs.toInt())
        AudioPlayer.pause()
        p.start()
        _state.value = _state.value?.copy(playing = true)
        main.removeCallbacks(tick)
        main.post(tick)
    }

    fun pause() {
        player?.pause()
        _state.value = _state.value?.copy(playing = false)
        main.removeCallbacks(tick)
    }

    fun stop() {
        main.removeCallbacks(tick)
        player?.release()
        player = null
        _state.value = null
    }
}
