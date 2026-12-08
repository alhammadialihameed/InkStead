// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import android.graphics.SurfaceTexture
import android.media.MediaPlayer
import android.view.Surface
import android.view.TextureView
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.ui.Alignment
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import org.inkstead.app.R
import org.inkstead.app.media.LocalVideoPip
import org.inkstead.app.media.VideoPipAvailability
import org.inkstead.app.media.VideoPipResult
import org.inkstead.inkdesign.InkIconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.IntOffset
import org.inkstead.app.encryption.CoverableAndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PageVideo
import java.io.ByteArrayOutputStream
import kotlin.math.roundToInt

/**
 * The video playing in place on the page (PAG-27): a [PageVideoPlayer] over its frame, started by a
 * tap (never by itself, UI-23). While it plays the core ties new ink to its time; a tap on it pauses or
 * plays it again.
 */
@Composable
fun VideoOverlay(screen: CanvasScreenState) {
    val canvas = screen.canvas
    val id = screen.state.playingVideo ?: return
    val o = canvas.editor.scene.objectOf(id) ?: return
    val video = PageVideo.of(o) ?: return
    val path = remember(id, video.src) { canvas.videoFile(video) } ?: return
    val from = screen.state.playFromMs
    // On a turned page the player keeps the video's shape and turns with the page (PAG-28).
    val (r, turn) = screen.transform.toScreenFrame(InkRect(o.x, o.y, o.w, o.h))
    val density = LocalDensity.current
    val context = LocalContext.current
    val pip = LocalVideoPip.current
    val inPip = pip?.inPipMode == true
    var player by remember(id) { mutableStateOf<PageVideoPlayer?>(null) }
    // Clipped to the page area: a frame scrolled under the editor's bars must not cover them.
    // Keyed on the video: playing another one releases this player and makes a new one.
    Box(Modifier.fillMaxSize().clipToBounds()) {
        val frameModifier = if (inPip) {
            Modifier.fillMaxSize().testTag("videoPlayer")
        } else {
            Modifier
                .absoluteOffset { IntOffset(r.x.roundToInt(), r.y.roundToInt()) }
                .size(with(density) { r.width.toDp() }, with(density) { r.height.toDp() })
                .graphicsLayer { rotationZ = turn.toFloat() }
                .testTag("videoPlayer")
        }
        key(id, path) {
            Box(frameModifier) {
                CoverableAndroidView(
                    factory = { ctx ->
                        PageVideoPlayer(ctx, path, startAt = from, onError = {
                            canvas.stopVideo()
                            canvas.notify(org.inkstead.app.canvas.CanvasNotice.VideoCannotPlay)
                        }).apply {
                            contentDescription = video.title
                            player = this
                        }
                    },
                    // A tap on ink tied to the video plays it from that ink's time (#405).
                    update = { view ->
                        from?.let { ms -> if (kotlin.math.abs(view.currentPosition - ms) > 1000) view.playFrom(ms) }
                    },
                    onRelease = { view ->
                        view.release()
                        canvas.videoTime(id, 0, false)
                    },
                    modifier = Modifier.fillMaxSize(),
                )
                if (!inPip) {
                    val unsupportedMsg = stringResource(R.string.video_pip_unsupported)
                    val disabledMsg = stringResource(R.string.video_pip_disabled)
                    InkIconButton(
                        painter = painterResource(R.drawable.ic_pip),
                        label = stringResource(R.string.video_pip_enter),
                        onClick = {
                            val hint = android.graphics.Rect(
                                r.x.roundToInt(),
                                r.y.roundToInt(),
                                (r.x + r.width).roundToInt(),
                                (r.y + r.height).roundToInt(),
                            )
                            val result = pip?.requestPip(
                                width = o.w.roundToInt().coerceAtLeast(16),
                                height = o.h.roundToInt().coerceAtLeast(9),
                                sourceHint = hint,
                            ) ?: VideoPipResult.Unavailable(VideoPipAvailability.UnsupportedDevice)
                            when (result) {
                                is VideoPipResult.Entered -> Unit
                                is VideoPipResult.Unavailable -> {
                                    val msg = if (result.reason == VideoPipAvailability.DisabledInSettings) disabledMsg else unsupportedMsg
                                    android.widget.Toast.makeText(context, msg, android.widget.Toast.LENGTH_SHORT).show()
                                }
                                is VideoPipResult.Failed -> {
                                    android.widget.Toast.makeText(context, unsupportedMsg, android.widget.Toast.LENGTH_SHORT).show()
                                }
                            }
                        },
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .padding(4.dp)
                            .testTag("videoPipButton"),
                    )
                }
            }
        }
    }
    // The app leaving the screen pauses the video unless it entered Picture in Picture.
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(lifecycle, player, pip) {
        val view = player
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP && pip?.inPipMode != true) view?.stop()
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    // Where the video is, four times a second while the app is on screen: ink written meanwhile is
    // tied to that time.
    LaunchedEffect(id, player) {
        val view = player ?: return@LaunchedEffect
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            while (true) {
                canvas.videoTime(id, view.currentPosition.toLong(), view.isPlaying)
                delay(250)
            }
        }
    }
}

/**
 * A video drawn into a TextureView, so it is clipped and stacked like any other view. A VideoView is a
 * SurfaceView: its surface sits over the window, and a frame scrolled under the editor's bars covered
 * them and took their taps. Plays from [startAt] once prepared; a tap pauses it or plays it again.
 * [onError] is called once when the file cannot be played.
 */
internal class PageVideoPlayer(
    context: Context,
    private val path: String,
    private val startAt: Long?,
    private val onError: () -> Unit = {},
) : TextureView(context), TextureView.SurfaceTextureListener {
    private var media: MediaPlayer? = null
    private var control: VideoControl? = null
    private var surface: Surface? = null

    val isPlaying: Boolean get() = runCatching { media?.isPlaying == true }.getOrDefault(false)
    val currentPosition: Int get() = if (control?.isPrepared == true) runCatching { media?.currentPosition ?: 0 }.getOrDefault(0) else 0

    init {
        surfaceTextureListener = this
        setOnClickListener { control?.tap() }
    }

    /** Plays from [ms] (a tap on tied ink), on that exact frame; once prepared, if it is not yet. */
    fun playFrom(ms: Long) {
        control?.playFrom(ms)
    }

    /** The app left the screen. */
    fun stop() {
        control?.stop()
    }

    override fun onSurfaceTextureAvailable(texture: SurfaceTexture, width: Int, height: Int) {
        val s = Surface(texture)
        surface = s
        val m = MediaPlayer()
        val c = VideoControl(
            object : VideoControl.Player {
                override val isPlaying: Boolean get() = m.isPlaying
                override fun start() = m.start()
                override fun pause() = m.pause()
                override fun seekTo(ms: Long, mode: Int) = m.seekTo(ms, mode)
            },
            startAt,
            onError = { post(onError) },
        )
        media = m
        control = c
        m.setOnPreparedListener { c.prepared() }
        m.setOnErrorListener { _, _, _ ->
            c.failed()
            true
        }
        try {
            m.setSurface(s)
            m.setDataSource(path)
            m.prepareAsync()
        } catch (e: Exception) {
            c.failed()
        }
    }

    override fun onSurfaceTextureSizeChanged(texture: SurfaceTexture, width: Int, height: Int) = Unit

    override fun onSurfaceTextureDestroyed(texture: SurfaceTexture): Boolean {
        release()
        return true
    }

    override fun onSurfaceTextureUpdated(texture: SurfaceTexture) = Unit

    fun release() {
        control = null
        runCatching { media?.release() }
        media = null
        surface?.release()
        surface = null
    }
}

/**
 * What a tap, the app leaving the screen and a playback error do to a page video's player (#426). A
 * MediaPlayer fails start(), pause() and seekTo() before it is prepared (error -38), so a tap waits for
 * it and a time to play from becomes its start. An error is reported once, and the player is left alone
 * after it.
 */
internal class VideoControl(private val player: Player, startAt: Long?, private val onError: () -> Unit) {
    /** What the control needs of a player, so it can be tested without a device. */
    interface Player {
        val isPlaying: Boolean
        fun start()
        fun pause()
        fun seekTo(ms: Long, mode: Int)
    }

    var isPrepared = false
        private set
    var hasFailed = false
        private set
    private var from: Long? = startAt

    fun prepared() {
        if (hasFailed) return
        isPrepared = true
        val at = from
        from = null
        if (at != null) {
            VideoSeek.playFrom(seekPlayer, at)
        } else {
            player.start()
        }
    }

    fun tap() {
        if (!isPrepared || hasFailed) return
        if (player.isPlaying) player.pause() else player.start()
    }

    fun playFrom(ms: Long) {
        if (hasFailed) return
        if (isPrepared) VideoSeek.playFrom(seekPlayer, ms) else from = ms
    }

    fun stop() {
        if (isPrepared && !hasFailed && player.isPlaying) player.pause()
    }

    fun failed() {
        if (hasFailed) return
        hasFailed = true
        onError()
    }

    private val seekPlayer = object : VideoSeek.Player {
        override fun seekTo(ms: Long, mode: Int) = player.seekTo(ms, mode)
        override fun start() = player.start()
    }
}

/**
 * Playing from a time: on the closest frame, not the keyframe before it (a plain seek can land seconds
 * early: 0:00 for 0:08 in a clip with a keyframe every 8 s), and playing, also when the video was paused.
 */
internal object VideoSeek {
    /** What [playFrom] needs of a player, so it can be tested without a device. */
    interface Player {
        fun seekTo(ms: Long, mode: Int)
        fun start()
    }

    fun playFrom(player: Player, ms: Long) {
        player.seekTo(ms, MediaPlayer.SEEK_CLOSEST)
        player.start()
    }
}

/** A video file for Insert › Video: its bytes, first image, size in pixels, length and name. */
class PickedVideo(val bytes: ByteArray, val ext: String, val poster: ByteArray?, val width: Int, val height: Int, val seconds: Double, val title: String)

object VideoImport {
    /** Reads a picked video; null when it can't be read. [tooBig] is told when it is over 500 MB. */
    fun read(context: Context, uri: Uri, tooBig: () -> Unit): PickedVideo? = runCatching {
        val resolver = context.contentResolver
        var title = ""
        var size = -1L
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                title = c.getString(0).orEmpty()
                size = if (c.isNull(1)) -1L else c.getLong(1)
            }
        }
        if (size > PageVideo.MAX_BYTES) {
            tooBig()
            return null
        }
        val bytes = resolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
        if (bytes.size > PageVideo.MAX_BYTES) {
            tooBig()
            return null
        }
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(context, uri)
            val ms = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            var w = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: 0
            var h = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: 0
            val turn = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            if (turn % 180 != 0) w = h.also { h = w }
            val poster = retriever.getFrameAtTime(0)?.let { frame ->
                ByteArrayOutputStream().use { out ->
                    frame.compress(Bitmap.CompressFormat.JPEG, 80, out)
                    out.toByteArray()
                }
            }
            val ext = title.substringAfterLast('.', "mp4").lowercase().ifEmpty { "mp4" }
            PickedVideo(bytes, ext, poster, w, h, ms / 1000.0, title.substringBeforeLast('.'))
        } finally {
            retriever.release()
        }
    }.getOrNull()
}
