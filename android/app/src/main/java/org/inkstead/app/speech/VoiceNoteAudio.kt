// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.speech

import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.media.MediaPlayer
import android.os.BatteryManager
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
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
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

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

    /** The live transcript (AUD-08 step 8); null when it is off or has no speech model. */
    private val _transcript = MutableStateFlow<LiveTranscript?>(null)
    val transcript: StateFlow<LiveTranscript?> = _transcript.asStateFlow()

    private var mic: MicEncoder? = null
    private var lib: SpeechLibrary? = null

    /** Set while a live transcript runs; read on the encoder thread. */
    @Volatile private var liveLib: SpeechLibrary? = null
    private var livePasses: ScheduledFuture<*>? = null
    private val liveWorker: ScheduledExecutorService by lazy {
        Executors.newSingleThreadScheduledExecutor { r -> Thread(r, "inkstead-live").apply { isDaemon = true } }
    }

    val isRecording: Boolean get() = _live.value != null

    /** Starts recording into [conversation]. Returns the failure, or null when it runs. */
    fun start(
        context: Context,
        library: SpeechLibrary,
        conversation: String,
        locked: Boolean,
        settings: SpeechSettings = SpeechPrefs(context).load(),
    ): Throwable? {
        if (isRecording) return null
        if (AudioRecorder.isRecording) return IllegalStateException("A notebook is recording")
        AudioPlayer.pause()
        VoicePlayer.stop()
        val encoder = MicEncoder(context.applicationContext, AudioSettings(quality = AudioQuality.Speech), listener)
        return try {
            val target = if (conversation == VoiceConversation.INBOX) library.voiceInbox() else conversation
            val start = library.startVoiceNote(target)
            try {
                // One chunk: a voice note never reaches the core's rotation size.
                encoder.start(start.chunkPath, MAX_MS, AudioQuality.Speech.bitrate) { error("One chunk only") }
            } catch (e: Exception) {
                runCatching { library.cancelVoiceNote() }
                throw e
            }
            mic = encoder
            lib = library
            _live.value = Live(target, SystemClock.elapsedRealtime(), locked)
            if (settings.liveTranscript) startLive(context.applicationContext, library, settings.language)
            null
        } catch (e: Exception) {
            Log.w(TAG, "Could not start a voice note", e)
            e
        }
    }

    /** Hands the audio to the core and runs a live pass every second. Quietly off without a model. */
    private fun startLive(context: Context, library: SpeechLibrary, lang: String) {
        val started = runCatching { library.startLiveTranscript(lang, MicEncoder.SAMPLE_RATE) }
        if (started.isFailure) return
        _transcript.value = LiveTranscript("", "", 0, paused = false)
        liveLib = library
        livePasses = liveWorker.scheduleWithFixedDelay({
            if (liveLib !== library) return@scheduleWithFixedDelay
            library.setLiveLowPower(lowPower(context))
            runCatching { library.stepLiveTranscript() }
                .onSuccess { text -> if (text != null && liveLib === library) _transcript.value = text }
                .onFailure {
                    // The model did not load: no live text this time.
                    Log.w(TAG, "Live transcript stopped", it)
                    stopLive()
                }
        }, 1, 1, TimeUnit.SECONDS)
    }

    private fun stopLive() {
        val l = liveLib ?: return
        liveLib = null
        livePasses?.cancel(false)
        livePasses = null
        _transcript.value = null
        runCatching { l.stopLiveTranscript() }
    }

    /** Under 20% and not charging, battery saver, or a hot device (AUD-08). */
    private fun lowPower(context: Context): Boolean {
        val power = context.getSystemService(PowerManager::class.java)
        if (power?.isPowerSaveMode == true) return true
        if (android.os.Build.VERSION.SDK_INT >= 29 && (power?.currentThermalStatus ?: 0) >= PowerManager.THERMAL_STATUS_SEVERE) return true
        val battery = context.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED)) ?: return false
        val level = battery.getIntExtra(BatteryManager.EXTRA_LEVEL, -1)
        val scale = battery.getIntExtra(BatteryManager.EXTRA_SCALE, -1)
        val plugged = battery.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0
        return level >= 0 && scale > 0 && level * 100 < scale * 20 && !plugged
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
        stopLive()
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
        stopLive()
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

        override fun onPcm(pcm: ByteArray, bytes: Int) {
            val l = liveLib ?: return
            l.pushLiveAudio(pcm16ToFloat(pcm, bytes), MicEncoder.SAMPLE_RATE)
        }
    }

    /** Voice notes stop on their own after 8 hours, like recordings (AUD-04). */
    private const val MAX_MS = 8L * 3_600_000
    private const val TAG = "VoiceNoteRecorder"
}

/** 16-bit little-endian PCM as samples from -1 to 1. */
internal fun pcm16ToFloat(pcm: ByteArray, bytes: Int): FloatArray {
    val out = FloatArray(bytes / 2)
    for (i in out.indices) {
        val lo = pcm[2 * i].toInt() and 0xff
        val hi = pcm[2 * i + 1].toInt()
        out[i] = ((hi shl 8) or lo).toShort() / 32768f
    }
    return out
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
