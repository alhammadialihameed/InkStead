// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.withContext
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.document.DocKind
import org.inkstead.app.document.DocFiles
import org.inkstead.app.document.TileGrid
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.library.LibraryItem
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Page thumbnails, made on demand and kept on disk as WebP (DOC-14) in the app cache, never in
 * the library: `cache/doc-thumbs/<key>/p0001.webp`. The key changes with the file's size and
 * modified time, so a replaced PDF gets new thumbnails.
 */
object DocThumbnails {
    const val LIBRARY_PX = 360
    const val PANEL_PX = 240

    private val memory = object : LruCache<String, Bitmap>(24 shl 20) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.allocationByteCount
    }

    /** Thumbnails render one at a time, apart from the reader's own tiles. */
    val dispatcher = Executors.newSingleThreadExecutor { r ->
        Thread(r, "inkstead-thumbs").apply { priority = Thread.MIN_PRIORITY; isDaemon = true }
    }.asCoroutineDispatcher()

    private fun key(item: LibraryItem): String {
        val raw = "${item.path}|${item.size}|${item.modifiedMs}"
        return MessageDigest.getInstance("SHA-256").digest(raw.toByteArray()).joinToString("") { "%02x".format(it) }.take(24)
    }

    fun file(context: Context, item: LibraryItem, page: Int): File =
        File(context.cacheDir, "doc-thumbs/${key(item)}/p%04d.webp".format(page + 1))

    fun cached(context: Context, item: LibraryItem, page: Int): Bitmap? {
        val f = file(context, item, page)
        val id = f.path
        memory.get(id)?.let { return it }
        if (!f.isFile) return null
        return BitmapFactory.decodeFile(f.path)?.also { memory.put(id, it) }
    }

    fun store(context: Context, item: LibraryItem, page: Int, bitmap: Bitmap) {
        val f = file(context, item, page)
        memory.put(f.path, bitmap)
        runCatching {
            f.parentFile?.mkdirs()
            f.outputStream().use {
                val format = if (android.os.Build.VERSION.SDK_INT >= 30) {
                    Bitmap.CompressFormat.WEBP_LOSSY
                } else {
                    @Suppress("DEPRECATION")
                    Bitmap.CompressFormat.WEBP
                }
                bitmap.compress(format, 80, it)
            }
        }
    }

    /** The first page of a PDF or the cover of an EPUB, for the library grid. Blocking. */
    suspend fun forLibrary(context: Context, repository: InkRepository, item: LibraryItem): Bitmap? {
        cached(context, item, 0)?.let { return it }
        val made = when (DocFiles.kindOf(item.path)) {
            DocKind.Pdf -> runCatching {
                repository.io {
                    val doc = DocumentBridge.documents.openDocument(this, item.path)
                    val size = doc.pageSize(0)
                    val png = doc.renderPage(0, TileGrid.previewScale(size.width, size.height, LIBRARY_PX))
                    BitmapFactory.decodeByteArray(png, 0, png.size)
                }
            }.getOrNull()
            DocKind.Epub -> repository.fileOf(item.path)?.let { file -> EpubCovers.cover(context, file, LIBRARY_PX) }
            null -> null
        } ?: return null
        store(context, item, 0, made)
        return made
    }
}

/** A library tile's picture for a PDF or EPUB; [fallback] shows until (and unless) it loads. */
@Composable
fun DocumentThumbnail(repository: InkRepository, item: LibraryItem, fallback: @Composable () -> Unit) {
    val context = LocalContext.current
    var bitmap by remember(item.path, item.modifiedMs) { mutableStateOf(DocThumbnails.cached(context, item, 0)) }
    LaunchedEffect(item.path, item.modifiedMs) {
        if (bitmap == null) {
            bitmap = withContext(DocThumbnails.dispatcher) { runCatching { DocThumbnails.forLibrary(context, repository, item) }.getOrNull() }
        }
    }
    val b = bitmap
    if (b == null) {
        fallback()
    } else {
        Image(b.asImageBitmap(), contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
    }
}

