// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.content.Context
import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.VideoView
import androidx.compose.foundation.layout.absoluteOffset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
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
 * The video playing in place on the page (PAG-27): the platform's VideoView over its frame, started by a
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
    var player by remember(id) { mutableStateOf<VideoView?>(null) }
    AndroidView(
        factory = { context ->
            VideoView(context).apply {
                setVideoPath(path)
                setOnPreparedListener {
                    from?.let { ms -> seekTo(ms.toInt()) }
                    start()
                }
                setOnClickListener { if (isPlaying) pause() else start() }
                contentDescription = video.title
                player = this
            }
        },
        update = { view -> from?.let { ms -> if (kotlin.math.abs(view.currentPosition - ms) > 1000) view.seekTo(ms.toInt()) } },
        onRelease = { view ->
            view.stopPlayback()
            canvas.videoTime(id, 0, false)
        },
        modifier = Modifier
            .absoluteOffset { IntOffset(r.x.roundToInt(), r.y.roundToInt()) }
            .size(with(density) { r.width.toDp() }, with(density) { r.height.toDp() })
            .testTag("videoPlayer"),
    )
    // Where the video is, four times a second: ink written meanwhile is tied to that time.
    LaunchedEffect(id, player) {
        val view = player ?: return@LaunchedEffect
        while (true) {
            canvas.videoTime(id, view.currentPosition.toLong(), view.isPlaying)
            delay(250)
        }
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
