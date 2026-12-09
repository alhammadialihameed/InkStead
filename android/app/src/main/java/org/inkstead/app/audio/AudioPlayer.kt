// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.audio

import android.content.ComponentName
import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.session.MediaController
import androidx.media3.session.SessionToken
import com.google.common.util.concurrent.ListenableFuture
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.remember
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.io.File
import java.util.concurrent.Executors

/**
 * Playback of recordings (AUD-02, AUD-05): one ExoPlayer for the process, with speed steps that
 * keep the pitch. [PlaybackService] puts a media session on it for the notification, the lock
 * screen and headset buttons. The position is saved through the core, so another device can
 * continue. Call it on the main thread.
 */
/**
 * Readers of the player that show less than every frame (Phase 5, late frames): the position, which changes about 30
 * times a second while playing, is cut to what they show, so they recompose only when that changes. A performance
 * run turns the cut off with the debug extra `perf.playerEveryFrame` to measure before and after in one build.
 */
object PlayerReaders {
    @Volatile
    var throttle = true

    /** The player state with its position cut to whole [stepMs]; 0 drops the position (only which recording, playing). */
    @Composable
    fun state(stepMs: Long): androidx.compose.runtime.State<AudioPlayer.State?> {
        val flow: Flow<AudioPlayer.State?> = remember(stepMs) {
            if (!throttle) AudioPlayer.state else AudioPlayer.state.map { s -> s?.let { cut(it, stepMs) } }.distinctUntilChanged()
        }
        val initial = remember(stepMs) { AudioPlayer.state.value?.let { if (throttle) cut(it, stepMs) else it } }
        return flow.collectAsState(initial)
    }

    internal fun cut(s: AudioPlayer.State, stepMs: Long): AudioPlayer.State =
        s.copy(positionMs = if (stepMs <= 0) 0 else s.positionMs / stepMs * stepMs)
}

object AudioPlayer {
    data class State(
        val notebookId: String,
        val notebookTitle: String,
        val recording: Recording,
        val playing: Boolean,
        val positionMs: Long,
        val durationMs: Long,
        val speed: Float,
        /** The file is not on this device (yet). */
        val missing: Boolean = false,
        /** The notebook's library path, so the library's mini player can open it (R11). */
        val notebookPath: String = "",
    )

    private val _state = MutableStateFlow<State?>(null)

    /** What is loaded, or null. The position updates about 30 times a second while playing. */
    val state: StateFlow<State?> = _state.asStateFlow()

    private val main = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-playback").apply { isDaemon = true } }
    private var player: ExoPlayer? = null
    private var controller: ListenableFuture<MediaController>? = null
    private var lib: AudioLibrary? = null
    private var lastSavedAt = 0L

    /** The player, made on first use; [PlaybackService]'s session has it through [sessionPlayer]. */
    fun player(context: Context): ExoPlayer = player ?: ExoPlayer.Builder(context.applicationContext)
        .setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_SPEECH).build(),
            true,
        )
        .setHandleAudioBecomingNoisy(true)
        .setSeekBackIncrementMs(SKIP_MS)
        .setSeekForwardIncrementMs(SKIP_MS)
        .build()
        .also { p ->
            player = p
            p.addListener(object : Player.Listener {
                override fun onEvents(player: Player, events: Player.Events) {
                    publish()
                    if (events.contains(Player.EVENT_IS_PLAYING_CHANGED)) {
                        if (player.isPlaying) main.post(tick) else savePosition(force = true)
                    }
                }
            })
        }

    private var sessionPlayer: SessionPlayer? = null

    /** The player for [PlaybackService]'s session, made once: it listens to [player] for as long as that lives. */
    internal fun sessionPlayer(context: Context): SessionPlayer =
        sessionPlayer ?: SessionPlayer(context, player(context)).also { sessionPlayer = it }

    /**
     * Loads a recording and seeks to [startMs] (the saved position when null); plays when
     * [play]. A recording already loaded only seeks.
     */
    @androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
    fun load(
        context: Context,
        lib: AudioLibrary,
        notebookId: String,
        notebookTitle: String,
        rec: Recording,
        path: String,
        startMs: Long?,
        play: Boolean,
        speed: Float,
        notebookPath: String = "",
    ) {
        val p = player(context)
        this.lib = lib
        val current = _state.value
        if (current?.recording?.id != rec.id || current.notebookId != notebookId) {
            current?.let { savePosition(force = true) }
            val missing = !File(path).isFile
            _state.value = State(notebookId, notebookTitle, rec, false, startMs ?: 0, rec.durationMs, speed, missing, notebookPath)
            if (missing) {
                p.stop()
                p.clearMediaItems()
                return
            }
            val item = MediaItem.Builder()
                .setUri(Uri.fromFile(File(path)))
                .setMediaId(rec.id)
                .setMediaMetadata(MediaMetadata.Builder().setTitle(rec.title).setArtist(notebookTitle).build())
                .build()
            p.setMediaItem(item, startMs ?: 0)
            p.playbackParameters = PlaybackParameters(speed)
            p.skipSilenceEnabled = skipSilence
            p.prepare()
            if (startMs == null) {
                // Where playback stopped last, on any device (AUD-05).
                io.execute {
                    val saved = runCatching { lib.playbackPosition(rec.id) }.getOrNull()
                    if (saved != null && saved > 0) main.post { if (_state.value?.recording?.id == rec.id && !p.isPlaying) p.seekTo(saved) }
                }
            }
        } else if (startMs != null) {
            p.seekTo(startMs)
        }
        connectSession(context)
        if (play) p.play()
        publish()
    }

    fun playPause() {
        val p = player ?: return
        if (p.isPlaying) p.pause() else {
            if (p.playbackState == Player.STATE_ENDED) p.seekTo(0)
            p.play()
        }
    }

    fun play() = player?.play()

    fun pause() = player?.pause()

    fun seekTo(ms: Long) {
        val p = player ?: return
        p.seekTo(ms.coerceIn(0, duration().coerceAtLeast(0)))
        publish()
    }

    /** Back or forward by [stepMs] (negative is back). */
    fun skip(stepMs: Long) {
        val p = player ?: return
        seekTo(AudioTimeline.skip(p.currentPosition, stepMs, duration()))
    }

    /**
     * Skip silence (flow 5): the player finds the silent stretches in the sound it decodes and
     * leaves them out, so a lecture's pauses go by quickly. Positions stay those of the file.
     */
    @androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
    fun setSkipSilence(on: Boolean) {
        skipSilence = on
        player?.skipSilenceEnabled = on
    }

    private var skipSilence = false

    fun setSpeed(speed: Float) {
        val p = player ?: return
        p.playbackParameters = PlaybackParameters(speed)
        publish()
    }

    /** Unloads; the next [load] starts fresh. */
    fun close() {
        savePosition(force = true)
        player?.stop()
        player?.clearMediaItems()
        _state.value = null
    }

    /** Unloads when the recording was deleted. */
    fun forget(rec: String) {
        if (_state.value?.recording?.id == rec) close()
    }

    /** The title shown in the player changed. */
    fun renamed(rec: Recording) {
        val s = _state.value ?: return
        if (s.recording.id == rec.id) _state.value = s.copy(recording = rec)
    }

    private fun duration(): Long {
        val p = player ?: return 0
        val d = p.duration
        return if (d == C.TIME_UNSET || d <= 0) _state.value?.durationMs ?: 0 else d
    }

    private fun publish() {
        val p = player ?: return
        val s = _state.value ?: return
        _state.value = s.copy(
            playing = p.isPlaying,
            positionMs = p.currentPosition.coerceAtLeast(0),
            durationMs = duration(),
            speed = p.playbackParameters.speed,
        )
    }

    private val tick: Runnable = object : Runnable {
        override fun run() {
            val p = player ?: return
            publish()
            savePosition(force = false)
            if (p.isPlaying) main.postDelayed(this, TICK_MS)
        }
    }

    private fun savePosition(force: Boolean) {
        val s = _state.value ?: return
        val l = lib ?: return
        val now = android.os.SystemClock.elapsedRealtime()
        if (!force && now - lastSavedAt < SAVE_EVERY_MS) return
        lastSavedAt = now
        val rec = s.recording.id
        val at = player?.currentPosition ?: s.positionMs
        io.execute { runCatching { l.setPlaybackPosition(rec, at) } }
    }

    /** Binding a controller starts [PlaybackService], which shows the media notification. */
    private fun connectSession(context: Context) {
        if (controller != null) return
        val app = context.applicationContext
        controller = MediaController.Builder(app, SessionToken(app, ComponentName(app, PlaybackService::class.java))).buildAsync()
    }

    private const val TICK_MS = 33L
    private const val SAVE_EVERY_MS = 5_000L
    private const val SKIP_MS = 15_000L
}
