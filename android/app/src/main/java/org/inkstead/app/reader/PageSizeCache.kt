// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import org.inkstead.app.document.DocSize
import org.inkstead.app.document.PageSizes
import org.inkstead.app.library.LibraryItem
import java.io.File
import java.security.MessageDigest

/**
 * The page sizes of PDFs opened before, in the app cache (`cache/doc-sizes/<key>`). Reading
 * them from the core means PDFium loads every page, seconds on a long PDF, so the reader does
 * that once in the background and opens from here after. The key changes with the file's size
 * and modified time, so a replaced PDF is read again.
 */
object PageSizeCache {
    private fun file(context: Context, item: LibraryItem): File {
        val raw = "${item.path}|${item.size}|${item.modifiedMs}"
        val key = MessageDigest.getInstance("SHA-256").digest(raw.toByteArray()).joinToString("") { "%02x".format(it) }.take(24)
        return File(context.cacheDir, "doc-sizes/$key")
    }

    /** The cached sizes of [item]'s [count] pages, or null. Blocking. */
    fun read(context: Context, item: LibraryItem, count: Int): List<DocSize>? =
        runCatching { file(context, item).takeIf { it.isFile }?.readBytes()?.let { PageSizes.decode(it, count) } }.getOrNull()

    /** Blocking. */
    fun write(context: Context, item: LibraryItem, sizes: List<DocSize>) {
        runCatching {
            val f = file(context, item)
            f.parentFile?.mkdirs()
            val tmp = File(f.path + ".tmp")
            tmp.writeBytes(PageSizes.encode(sizes))
            tmp.renameTo(f)
        }
    }
}
