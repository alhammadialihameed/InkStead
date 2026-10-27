// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import android.content.Context
import android.graphics.Bitmap
import android.graphics.ImageDecoder
import android.media.ExifInterface
import android.net.Uri
import android.webkit.MimeTypeMap
import java.io.ByteArrayOutputStream
import java.io.File

/**
 * Images for the canvas (PAG-17, Q-PAG-7): read from the Photo Picker, the camera or Files, made
 * ready to store. HEIC and HEIF become JPEG at quality 90, large images shrink to 4,096 px on the
 * long side unless "Keep original" is on, and location data never stays in the file.
 */
object CanvasImages {
    class Prepared(val bytes: ByteArray, val ext: String, val width: Int, val height: Int)

    fun prepare(context: Context, uri: Uri, keepOriginal: Boolean, stripLocation: Boolean): Prepared? = runCatching {
        val resolver = context.contentResolver
        val mime = resolver.getType(uri).orEmpty()
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)?.lowercase()
            ?: uri.lastPathSegment?.substringAfterLast('.', "")?.lowercase().orEmpty()
        val raw = resolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
        prepareBytes(context, raw, ext, keepOriginal, stripLocation)
    }.getOrNull()

    fun prepareBytes(context: Context, raw: ByteArray, extIn: String, keepOriginal: Boolean, stripLocation: Boolean): Prepared? {
        val ext = when (extIn) {
            "jpeg" -> "jpg"
            "" -> "jpg"
            else -> extIn
        }
        val heic = ext == "heic" || ext == "heif"
        var bitmap: Bitmap? = null
        val source = ImageDecoder.createSource(java.nio.ByteBuffer.wrap(raw))
        var w = 0
        var h = 0
        val decoded = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
            w = info.size.width
            h = info.size.height
            val (tw, th) = ImageLayout.storedSize(w, h, keepOriginal)
            if (tw != w || th != h) decoder.setTargetSize(tw, th)
            decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
        }
        bitmap = decoded
        val shrunk = decoded.width != w || decoded.height != h
        // ImageDecoder turns the picture upright from its EXIF orientation, so a turned photo is
        // written again: the stored pixels are then upright and a crop refers to what is seen.
        val turned = ext == "jpg" && exifOrientation(raw) !in listOf(ExifInterface.ORIENTATION_NORMAL, ExifInterface.ORIENTATION_UNDEFINED)
        // Keep the file itself when nothing has to change, apart from its location data.
        if (!heic && !shrunk && !turned && ext in listOf("jpg", "png", "webp", "gif")) {
            val bytes = if (ext == "jpg" && stripLocation) withoutLocation(context, raw) else raw
            return Prepared(bytes, ext, decoded.width, decoded.height)
        }
        val out = ByteArrayOutputStream()
        val png = ext == "png" || (ext == "webp" && decoded.hasAlpha())
        if (png) bitmap.compress(Bitmap.CompressFormat.PNG, 100, out) else bitmap.compress(Bitmap.CompressFormat.JPEG, JPEG_QUALITY, out)
        bitmap.recycle()
        // Re-encoding writes no EXIF at all, so the location is gone too.
        return Prepared(out.toByteArray(), if (png) "png" else "jpg", decoded.width, decoded.height)
    }

    private fun exifOrientation(jpeg: ByteArray): Int = runCatching {
        ExifInterface(java.io.ByteArrayInputStream(jpeg)).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
    }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)

    /** Removes the GPS tags from a JPEG and keeps everything else (Q-PAG-7). */
    private fun withoutLocation(context: Context, jpeg: ByteArray): ByteArray {
        val tmp = File.createTempFile("img", ".jpg", context.cacheDir)
        return try {
            tmp.writeBytes(jpeg)
            val exif = ExifInterface(tmp.absolutePath)
            for (tag in GPS_TAGS) exif.setAttribute(tag, null)
            exif.saveAttributes()
            tmp.readBytes()
        } catch (e: Exception) {
            jpeg
        } finally {
            tmp.delete()
        }
    }

    /** A file in the shared export folder for the camera app to write into. */
    fun cameraFile(context: Context): File =
        File(context.cacheDir, "export").apply { mkdirs() }.let { File(it, "camera-${System.currentTimeMillis()}.jpg") }

    const val JPEG_QUALITY = 90

    private val GPS_TAGS = listOf(
        ExifInterface.TAG_GPS_LATITUDE, ExifInterface.TAG_GPS_LATITUDE_REF, ExifInterface.TAG_GPS_LONGITUDE,
        ExifInterface.TAG_GPS_LONGITUDE_REF, ExifInterface.TAG_GPS_ALTITUDE, ExifInterface.TAG_GPS_ALTITUDE_REF,
        ExifInterface.TAG_GPS_TIMESTAMP, ExifInterface.TAG_GPS_DATESTAMP, ExifInterface.TAG_GPS_PROCESSING_METHOD,
        ExifInterface.TAG_GPS_AREA_INFORMATION, ExifInterface.TAG_GPS_DEST_LATITUDE, ExifInterface.TAG_GPS_DEST_LONGITUDE,
        ExifInterface.TAG_GPS_IMG_DIRECTION, ExifInterface.TAG_GPS_SPEED,
    )
}
