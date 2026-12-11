// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.library.LibraryPaths
import org.inkstead.app.recognize.HandwritingReaders
import org.inkstead.app.scan.OcrBridge
import org.inkstead.app.scan.ScanImages
import java.io.File
import java.util.concurrent.ConcurrentHashMap

/**
 * Reads the printed text of a picture on a notebook page with the platform's text reader
 * (PictureReaders; none until the core engine comes, DOC-13) and has the core keep it next to the picture (`assets/<file>.ocr.json`), so
 * search finds its words as a Scan hit. Used right after a scan is saved as notebook pages, and by
 * [HandwritingQueue] for pictures that were never read. Off the main thread.
 */
object NotebookPictureReader {
    /** Pictures being read now (`<notebook>/assets/<file>`), so the save and the queue never read one twice. */
    private val reading = ConcurrentHashMap.newKeySet<String>()

    /** True when this build reads pictures (not until the core engine, DOC-13). */
    val available: Boolean get() = OcrBridge.available

    /** Pictures are read at most this long on the long side (about 250 dpi on a letter page). */
    private const val READ_LONG_SIDE = 3000

    private fun key(notebookPath: String, src: String) = LibraryPaths.join(notebookPath, src)

    fun languages(): List<String> = OcrBridge.languages(HandwritingReaders.preferredLanguages())

    /**
     * Reads the picture [src] of the notebook at [notebookPath] from [file]. False when there is no
     * reader, the picture is already being read, it can't be decoded or the reader failed.
     */
    fun read(library: InkLibraryHandle, notebookPath: String, src: String, file: File, langs: List<String> = languages()): Boolean =
        readWith(library, notebookPath, src, langs) {
            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(file.path, bounds)
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return@readWith null
            var sample = 1
            while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= READ_LONG_SIDE) sample *= 2
            val bitmap = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return@readWith null
            Decoded(bitmap, bounds.outWidth, bounds.outHeight)
        }

    /** Reads a picture just saved, from its pixels in memory ([gray] gives the decoded picture). */
    fun readSaved(library: InkLibraryHandle, notebookPath: String, src: String, langs: List<String>, gray: () -> Bitmap?): Boolean =
        readWith(library, notebookPath, src, langs) { gray()?.let { Decoded(it, it.width, it.height) } }

    private class Decoded(val bitmap: Bitmap, val width: Int, val height: Int)

    private inline fun readWith(library: InkLibraryHandle, notebookPath: String, src: String, langs: List<String>, decode: () -> Decoded?): Boolean {
        val api = OcrBridge.of(library) ?: return false
        val key = key(notebookPath, src)
        if (!reading.add(key)) return false
        try {
            val d = decode() ?: return false
            try {
                val gray = ScanImages.grayPixels(d.bitmap)
                // The words are kept in the picture's own pixels, whatever size it was read at.
                api.ocrPage(key, 0, "px", d.width.toDouble(), d.height.toDouble(), d.bitmap.width, d.bitmap.height, gray, langs)
            } finally {
                d.bitmap.recycle()
            }
            return true
        } catch (e: Exception) {
            return false
        } finally {
            reading -= key
        }
    }
}
