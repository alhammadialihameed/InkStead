// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.core.content.ContextCompat
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.concurrent.Executors

/**
 * The one recording of this device (AUD-01, AUD-04). It belongs to the process, not to an
 * editor: the recording keeps going when the notebook closes, the app goes to the background
 * or the screen turns off, with [RecordingService] in the foreground. Call it on the main
 * thread.
 */
object AudioRecorder {
    /** Why the last recording ended by itself, for the editor to say. */
    enum class Ended { LowStorage, Failed }

    data class Stopped(val notebookId: String, val recording: Recording?, val ended: Ended? = null)

    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-recording").apply { isDaemon = true } }

    private val _live = MutableStateFlow<LiveRecording?>(null)

    /** The running recording, or null. */
    val live: StateFlow<LiveRecording?> = _live.asStateFlow()

    private val _level = MutableStateFlow(0f)

    /** The microphone level, 0 to 1, for the meter in the title bar. */
    val level: StateFlow<Float> = _level.asStateFlow()

    private val _stopping = MutableStateFlow(false)

    /** True while the core joins the chunks into the M4A. */
    val stopping: StateFlow<Boolean> = _stopping.asStateFlow()

    private val _stopped = MutableStateFlow<Stopped?>(null)

    /** The last recording that ended, until an editor has said so ([consumeStopped]). */
    val stopped: StateFlow<Stopped?> = _stopped.asStateFlow()

    private val _repaired = MutableStateFlow<List<RepairedRecording>>(emptyList())

    /** Recordings a crash cut off, finished at launch, until the app has said so. */
    val repaired: StateFlow<List<RepairedRecording>> = _repaired.asStateFlow()

    private var session: RecordingSession? = null
    private var mic: MicEncoder? = null
    private var settings = AudioSettings()
    private var app: Context? = null
    private var lastLevelAt = 0L

    val isRecording: Boolean get() = session?.isRecording == true

    /** AUD-25: the recorded samples, for the core's live transcript ([NotebookLiveTranscript]); encoder thread. */
    @Volatile
    var pcmTap: ((ByteArray, Int) -> Unit)? = null

    /** The microphone in use: `built-in`, `bluetooth`, `usb`, `wired` or `other`. */
    val route: String get() = _live.value?.route?.takeIf { it != "built-in" } ?: mic?.route ?: "built-in"

    fun now(): Long = SystemClock.elapsedRealtime()

    /**
     * Starts recording into [notebookId]. [title] is the default name in the UI language
     * ("Recording Oct 25, 2026, 09:14"). Returns the failure, or null when it runs.
     */
    fun start(context: Context, lib: AudioLibrary, notebookId: String, pageId: String?, title: String, settings: AudioSettings): Throwable? {
        if (isRecording) return IllegalStateException("Already recording")
        val ctx = context.applicationContext
        app = ctx
        this.settings = settings
        val encoder = MicEncoder(ctx, settings, micListener)
        val s = RecordingSession(lib, encoder, ::now) { value -> post { _live.value = value } }
        return try {
            s.start(notebookId, title, settings.quality.bitrate, pageId)
            session = s
            mic = encoder
            ContextCompat.startForegroundService(ctx, Intent(ctx, RecordingService::class.java))
            null
        } catch (e: Exception) {
            Log.w(TAG, "Could not start recording", e)
            e
        }
    }

    fun pause() = guarded { session?.pause() }

    fun resume() = guarded { session?.resume() }

    fun togglePause() {
        if (_live.value?.paused == true) resume() else pause()
    }

    /** "Mark moment"; returns its time. */
    fun mark(): Long? = runCatching { session?.mark() }.getOrNull()

    fun nameMark(atMs: Long, label: String) = guarded { session?.nameMark(atMs, label) }

    /** A page came on screen; logged when it belongs to the recorded notebook. */
    fun pageShown(notebookId: String, pageId: String) = guarded { session?.pageShown(notebookId, pageId) }

    /**
     * Stops and finishes the file on a background thread; [stopped] tells the editor. [done]
     * runs on the main thread with the recording, or null when finishing failed.
     */
    fun stop(ended: Ended? = null, done: (Recording?) -> Unit = {}) {
        val s = session ?: return
        val notebookId = s.live?.notebookId ?: ""
        session = null
        mic = null
        NotebookLiveTranscript.stop()
        _stopping.value = true
        _level.value = 0f
        worker.execute {
            val rec = runCatching { s.stop() }.onFailure { Log.e(TAG, "Stopping the recording failed", it) }.getOrNull()
            // AUD-25: questions asked during it go into its transcript once that is made.
            rec?.let { org.inkstead.app.ai.PendingRecordingQuestions.recordingSaved(it.id, it.file) }
            post {
                _stopping.value = false
                _live.value = null
                _stopped.value = Stopped(notebookId, rec, ended ?: if (rec == null) Ended.Failed else null)
                app?.let { it.stopService(Intent(it, RecordingService::class.java)) }
                done(rec)
            }
        }
    }

    fun consumeStopped() {
        _stopped.value = null
    }

    /** At launch: finishes recordings a crash left behind (AUD-01). Call off the main thread. */
    fun repair(lib: AudioLibrary) {
        if (isRecording) return
        val list = runCatching { lib.repairRecordings() }.onFailure { Log.w(TAG, "Repairing recordings failed", it) }.getOrDefault(emptyList())
        if (list.isNotEmpty()) post { _repaired.value = _repaired.value + list }
    }

    fun consumeRepaired() {
        _repaired.value = emptyList()
    }

    private fun guarded(block: () -> Unit) {
        try {
            block()
        } catch (e: Exception) {
            Log.w(TAG, "Recording call failed", e)
        }
    }

    private fun post(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) block() else main.post(block)
    }

    private val micListener = object : MicEncoder.Listener {
        override fun onLevel(level: Float) {
            val t = SystemClock.elapsedRealtime()
            if (t - lastLevelAt < LEVEL_EVERY_MS && level > 0f) return
            lastLevelAt = t
            _level.value = level
        }

        override fun onSilenced(silenced: Boolean, reason: String) = guarded {
            if (silenced) session?.interrupted(reason) else session?.interruptionEnded(settings.autoResume)
        }

        override fun onRoute(to: String) = guarded { session?.routeChanged(to) }

        override fun onLowStorage() = post { stop(Ended.LowStorage) }

        override fun onError(e: Throwable) = post { stop(Ended.Failed) }

        override fun onPcm(pcm: ByteArray, bytes: Int) {
            pcmTap?.invoke(pcm, bytes)
        }
    }

    private const val TAG = "AudioRecorder"
    private const val LEVEL_EVERY_MS = 125L
}
