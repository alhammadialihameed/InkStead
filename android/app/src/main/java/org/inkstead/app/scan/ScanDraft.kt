// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import java.io.DataInputStream
import java.io.DataOutputStream
import java.io.File
import java.io.FileOutputStream
import java.security.MessageDigest

/** Only scan-local photo names and edits. Never persist an editor handle or a library write destination. */
internal data class ScanDraft(val pages: List<ScanPage>, val selected: Int) {
    fun write(dir: File) {
        if (!dir.isDirectory) return
        val temp = File(dir, "pages.tmp")
        FileOutputStream(temp).use { stream ->
            val out = DataOutputStream(stream.buffered())
            out.writeInt(VERSION)
            out.writeInt(selected)
            out.writeInt(pages.size)
            pages.forEach { page ->
                out.writeLong(page.id)
                out.writeUTF(File(page.file).name)
                out.writeInt(page.photoWidth)
                out.writeInt(page.photoHeight)
                out.writeInt(page.rotation)
                out.writeUTF(page.filter.name)
                out.writeBoolean(page.whiteboard)
                page.quad.corners.forEach { point ->
                    out.writeFloat(point.x)
                    out.writeFloat(point.y)
                }
            }
            out.flush()
            stream.fd.sync()
        }
        check(temp.renameTo(File(dir, "pages")))
    }

    companion object {
        private const val VERSION = 1
        private val photo = Regex("p[0-9]+[.]jpg")

        fun root(privateDir: File, library: String): File {
            val key = MessageDigest.getInstance("SHA-256").digest(library.toByteArray()).joinToString("") { "%02x".format(it) }
            return File(privateDir, "scans/$key")
        }

        fun read(dir: File): ScanDraft? = runCatching {
            val index = File(dir, "pages")
            DataInputStream(index.inputStream().buffered()).use { input ->
                require(input.readInt() == VERSION)
                val selected = input.readInt()
                val count = input.readInt()
                require(count > 0 && count <= index.length() / 32)
                val pages = List(count) {
                    val id = input.readLong()
                    val file = File(dir, input.readUTF().also { require(photo.matches(it)) })
                    require(id > 0 && file.isFile && file.length() > 0)
                    val w = input.readInt()
                    val h = input.readInt()
                    val rotation = input.readInt()
                    require(w in 1..ScanImages.PHOTO_MAX && h in 1..ScanImages.PHOTO_MAX && rotation in 0..270 && rotation % 90 == 0)
                    val filter = ScanFilter.valueOf(input.readUTF())
                    val whiteboard = input.readBoolean()
                    val quad = ScanQuad(List(4) {
                        ScanPoint(input.readFloat(), input.readFloat()).also { require(it.x in 0f..1f && it.y in 0f..1f) }
                    })
                    ScanPage(id, file.path, w, h, quad, rotation, filter, whiteboard)
                }
                require(pages.distinctBy { it.id }.size == count)
                ScanDraft(pages, selected.coerceIn(pages.indices))
            }
        }.getOrNull()

        /** Use a fresh id even when the last shot was deleted or two book pages share one photo. */
        fun restore(dir: File): ScanFlow? {
            val draft = read(dir) ?: return null
            val lastFile = dir.listFiles().orEmpty().filter { photo.matches(it.name) }
                .mapNotNull { it.nameWithoutExtension.drop(1).toLongOrNull() }.maxOrNull() ?: 0L
            val last = maxOf(lastFile, draft.pages.maxOf { it.id })
            if (last == Long.MAX_VALUE) return null
            return ScanFlow(ScanOrigin.Library(""), dir, smartScan = true, firstId = last + 1).apply {
                pages = draft.pages
                selected = draft.selected
                screen = ScanScreen.Review
            }
        }
    }
}
