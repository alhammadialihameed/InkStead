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
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.viewinterop.AndroidView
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
    val r = screen.transform.toScreenRect(InkRect(o.x, o.y, o.w, o.h))
    val density = LocalDensity.current
    var player by remember(id) { mutableStateOf<PageVideoPlayer?>(null) }
    // Clipped to the page area: a frame scrolled under the editor's bars must not cover them.
    Box(Modifier.fillMaxSize().clipToBounds()) {
        AndroidView(
            factory = { context ->
                PageVideoPlayer(context, path, startAt = from).apply {
                    contentDescription = video.title
                    player = this
                }
            },
            // A tap on ink tied to the video plays it from that ink's time (#405).
            update = { view -> from?.let { ms -> if (kotlin.math.abs(view.currentPosition - ms) > 1000) view.playFrom(ms) } },
            onRelease = { view ->
                view.release()
                canvas.videoTime(id, 0, false)
            },
            modifier = Modifier
                .absoluteOffset { IntOffset(r.x.roundToInt(), r.y.roundToInt()) }
                .size(with(density) { r.width.toDp() }, with(density) { r.height.toDp() })
                .testTag("videoPlayer"),
        )
    }
    // Where the video is, four times a second: ink written meanwhile is tied to that time.
    LaunchedEffect(id, player) {
        val view = player ?: return@LaunchedEffect
        while (true) {
            canvas.videoTime(id, view.currentPosition.toLong(), view.isPlaying)
            delay(250)
        }
    }
}

/**
 * A video drawn into a TextureView, so it is clipped and stacked like any other view. A VideoView is a
 * SurfaceView: its surface sits over the window, and a frame scrolled under the editor's bars covered
 * them and took their taps. Plays from [startAt] once prepared; a tap pauses it or plays it again.
 */
internal class PageVideoPlayer(context: Context, private val path: String, private val startAt: Long?) :
    TextureView(context), TextureView.SurfaceTextureListener {
    private var media: MediaPlayer? = null
    private var surface: Surface? = null

    val isPlaying: Boolean get() = runCatching { media?.isPlaying == true }.getOrDefault(false)
    val currentPosition: Int get() = runCatching { media?.currentPosition ?: 0 }.getOrDefault(0)

    init {
        surfaceTextureListener = this
        setOnClickListener {
            val m = media ?: return@setOnClickListener
            runCatching { if (m.isPlaying) m.pause() else m.start() }
        }
    }

    /** Plays from [ms] (a tap on tied ink), on that exact frame. */
    fun playFrom(ms: Long) {
        val m = media ?: return
        runCatching {
            VideoSeek.playFrom(
                object : VideoSeek.Player {
                    override fun seekTo(ms: Long, mode: Int) = m.seekTo(ms, mode)
                    override fun start() = m.start()
                },
                ms,
            )
        }
    }

    override fun onSurfaceTextureAvailable(texture: SurfaceTexture, width: Int, height: Int) {
        val s = Surface(texture)
        surface = s
        media = runCatching {
            MediaPlayer().apply {
                setSurface(s)
                setDataSource(path)
                setOnPreparedListener { mp ->
                    startAt?.let { mp.seekTo(it, MediaPlayer.SEEK_CLOSEST) }
                    mp.start()
                }
                prepareAsync()
            }
        }.getOrNull()
    }

    override fun onSurfaceTextureSizeChanged(texture: SurfaceTexture, width: Int, height: Int) = Unit

    override fun onSurfaceTextureDestroyed(texture: SurfaceTexture): Boolean {
        release()
        return true
    }

    override fun onSurfaceTextureUpdated(texture: SurfaceTexture) = Unit

    fun release() {
        runCatching { media?.release() }
        media = null
        surface?.release()
        surface = null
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
