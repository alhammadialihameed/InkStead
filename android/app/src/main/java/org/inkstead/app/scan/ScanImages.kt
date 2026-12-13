// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Matrix
import android.graphics.Paint
import android.media.ExifInterface
import android.net.Uri
import org.inkstead.core.ScanBoundary
import org.inkstead.core.scanBoundary
import org.inkstead.core.scanColour
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream

/**
 * The pictures of a scan: photos come in upright and not too large, and each page is straightened
 * from its crop, turned and filtered for the review and for saving. Off the main thread.
 */
object ScanImages {
    /** Photos are kept at most this long on the long side (about 300 dpi on a letter page). */
    const val PHOTO_MAX = 3000

    /** Saved pages: about 200 dpi on a letter page. */
    const val SAVE_MAX = 2200

    /** The big page in the review. */
    const val PREVIEW_MAX = 1400

    /** A page in the strip. */
    const val THUMB_MAX = 240

    /**
     * Copies a photo (a camera file, a scanner's page or a picked image) into [dir] as page [id]:
     * turned upright from its EXIF orientation and no longer than [PHOTO_MAX]. Null when it is not
     * a picture, or when its copy couldn't be written.
     */
    fun importPhoto(context: Context, uri: Uri, dir: File, id: Long): ScanPage? {
        fun open(): InputStream? = runCatching { context.contentResolver.openInputStream(uri) }.getOrNull()
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        // With inJustDecodeBounds the decoder returns null and only fills in the size.
        (open() ?: return null).use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val options = decodeOptions(bounds, PHOTO_MAX)
        val raw = open()?.use { BitmapFactory.decodeStream(it, null, options) } ?: return null
        raw.density = Bitmap.DENSITY_NONE
        val degrees = open()?.use { orientation(it) } ?: 0
        val upright = scaleAndTurn(raw, PHOTO_MAX, degrees)
        dir.mkdirs()
        val file = File(dir, "p$id.jpg")
        // A picture that wasn't written is never a page, so it never replaces one in a retake.
        val written = writeScanPagePhoto(file) { upright.compress(Bitmap.CompressFormat.JPEG, 92, it) }
        if (!written) {
            upright.recycle()
            return null
        }
        val page = ScanPage(id = id, file = file.path, photoWidth = upright.width, photoHeight = upright.height)
        upright.recycle()
        return page
    }

    /** The page as it will be saved: straightened from its crop, turned and filtered, at most [maxSide] long. */
    fun render(page: ScanPage, maxSide: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(page.file, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        // A tight crop needs enough source pixels to fill the target, but a thumbnail must
        // never request a full camera frame merely because the crop is tiny.
        val (w, h) = CropMath.outputSize(page.quad, bounds.outWidth, bounds.outHeight)
        val longSide = maxOf(bounds.outWidth, bounds.outHeight)
        val target = (maxSide.toLong() * longSide / maxOf(w, h)).coerceIn(1L, maxSide * 2L).toInt()
        val photo = BitmapFactory.decodeFile(page.file, decodeOptions(bounds, target)) ?: return null
        photo.density = Bitmap.DENSITY_NONE
        val straight = straighten(photo, page.quad, maxSide)
        if (straight !== photo) photo.recycle()
        val turned = turn(straight, page.rotation)
        if (turned !== straight) straight.recycle()
        return filter(turned, page.filter, page.whiteboard)
    }

    /** The whole photo, upright, for the crop editor. */
    fun photo(page: ScanPage, maxSide: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(page.file, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        val raw = BitmapFactory.decodeFile(page.file, decodeOptions(bounds, maxSide)) ?: return null
        raw.density = Bitmap.DENSITY_NONE
        return scaleAndTurn(raw, maxSide, 0)
    }

    /** Straightens the [quad] of [photo] into a rectangle no longer than [maxSide] (perspective correction). */
    fun straighten(photo: Bitmap, quad: ScanQuad, maxSide: Int): Bitmap {
        if (quad.isWhole && maxOf(photo.width, photo.height) <= maxSide) return photo
        val (w0, h0) = CropMath.outputSize(quad, photo.width, photo.height)
        val (w, h) = CropMath.fit(w0, h0, maxSide)
        val out = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val m = Matrix()
        m.setPolyToPoly(CropMath.sourcePoints(quad, photo.width, photo.height), 0, CropMath.targetPoints(w, h), 0, 4)
        Canvas(out).drawBitmap(photo, m, Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
        return out
    }

    fun turn(bitmap: Bitmap, degrees: Int): Bitmap {
        if (degrees % 360 == 0) return bitmap
        val m = Matrix().apply { postRotate(degrees.toFloat()) }
        return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, m, true)
    }

    internal fun boundary(page: ScanPage, book: Boolean): ScanBoundary? {
        val small = photo(page, 320) ?: return null
        return try {
            scanBoundary(grayPixels(small), small.width.toUInt(), small.height.toUInt(), book)
        } finally {
            small.recycle()
        }
    }

    /** Applies [filter]; Original returns [bitmap] itself. */
    fun filter(bitmap: Bitmap, filter: ScanFilter, whiteboard: Boolean = false): Bitmap = when (filter) {
        ScanFilter.Original -> bitmap
        ScanFilter.Colour -> {
            // Bound the transient copies across UniFFI, even for a full saved page.
            val w = bitmap.width
            val out = Bitmap.createBitmap(w, bitmap.height, Bitmap.Config.ARGB_8888)
            val pixels = IntArray(w * minOf(64, bitmap.height))
            for (y in 0 until bitmap.height step 64) {
                val rows = minOf(64, bitmap.height - y)
                bitmap.getPixels(pixels, 0, w, 0, y, w, rows)
                val bytes = ByteBuffer.allocate(4 * w * rows).order(ByteOrder.LITTLE_ENDIAN)
                bytes.asIntBuffer().put(pixels, 0, w * rows)
                ByteBuffer.wrap(scanColour(bytes.array(), whiteboard)).order(ByteOrder.LITTLE_ENDIAN)
                    .asIntBuffer().get(pixels, 0, w * rows)
                out.setPixels(pixels, 0, w, 0, y, w, rows)
            }
            bitmap.recycle()
            out
        }
        ScanFilter.Greyscale -> {
            val out = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
            val paint = Paint().apply { colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(0f) }) }
            Canvas(out).drawBitmap(bitmap, 0f, 0f, paint)
            bitmap.recycle()
            out
        }
        ScanFilter.BlackAndWhite -> {
            val w = bitmap.width
            val h = bitmap.height
            val px = IntArray(w * h)
            bitmap.getPixels(px, 0, w, 0, 0, w, h)
            bitmap.recycle()
            for (i in px.indices) px[i] = luma(px[i])
            val bw = ScanThreshold.adaptive(px, w, h)
            for (i in px.indices) px[i] = if (bw[i]) BLACK else WHITE
            Bitmap.createBitmap(px, w, h, Bitmap.Config.ARGB_8888)
        }
    }

    /** The page as an 8-bit grey picture, row by row, for text recognition. */
    fun grayPixels(bitmap: Bitmap): ByteArray {
        val w = bitmap.width
        val h = bitmap.height
        val row = IntArray(w)
        val out = ByteArray(w * h)
        for (y in 0 until h) {
            bitmap.getPixels(row, 0, w, 0, y, w, 1)
            for (x in row.indices) out[y * w + x] = luma(row[x]).toByte()
        }
        return out
    }

    fun jpeg(bitmap: Bitmap, quality: Int = 85): ByteArray =
        java.io.ByteArrayOutputStream().also { check(bitmap.compress(Bitmap.CompressFormat.JPEG, quality, it)) }.toByteArray()

    private fun luma(c: Int): Int = ((c shr 16 and 0xFF) * 299 + (c shr 8 and 0xFF) * 587 + (c and 0xFF) * 114) / 1000

    private const val BLACK = 0xFF000000.toInt()
    private const val WHITE = 0xFFFFFFFF.toInt()

    private fun orientation(stream: InputStream): Int = when (
        runCatching { ExifInterface(stream).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL) }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
    ) {
        ExifInterface.ORIENTATION_ROTATE_90 -> 90
        ExifInterface.ORIENTATION_ROTATE_180 -> 180
        ExifInterface.ORIENTATION_ROTATE_270 -> 270
        else -> 0
    }

    private fun decodeOptions(bounds: BitmapFactory.Options, maxSide: Int): BitmapFactory.Options =
        BitmapFactory.Options().apply {
            require(maxSide > 0)
            val side = maxOf(bounds.outWidth, bounds.outHeight)
            inSampleSize = 1
            while (side / inSampleSize / 2 >= maxSide) inSampleSize *= 2
            // Let the decoder do the last fractional scale instead of retaining a second,
            // sometimes almost four times larger, source bitmap for the view.
            inDensity = side / inSampleSize
            inTargetDensity = minOf(inDensity, maxSide)
            inScaled = true
        }

    private fun scaleAndTurn(raw: Bitmap, maxSide: Int, degrees: Int): Bitmap {
        val (w, h) = CropMath.fit(raw.width, raw.height, maxSide)
        if (w == raw.width && h == raw.height && degrees == 0) return raw
        val m = Matrix().apply {
            postScale(w.toFloat() / raw.width, h.toFloat() / raw.height)
            postRotate(degrees.toFloat())
        }
        val out = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, true)
        if (out !== raw) raw.recycle()
        return out
    }
}

/**
 * Black and white that copes with uneven light: a pixel is ink when it is clearly darker than the
 * paper around it (the mean of a window about a sixteenth of the page wide).
 */
object ScanThreshold {
    /** How much darker than its surroundings a pixel must be to count as ink. */
    const val DARKER = 0.88f

    /** [gray] is 0 to 255 per pixel, row by row; true means black. */
    fun adaptive(gray: IntArray, w: Int, h: Int): BooleanArray {
        // A rolling sum of columns gives the same clipped mean without a second full-page LongArray.
        val r = maxOf(4, maxOf(w, h) / 32)
        val columns = IntArray(w)
        val out = BooleanArray(w * h)
        var top = 0
        var bottom = 0
        for (y in 0 until h) {
            while (top < y - r) {
                for (x in columns.indices) columns[x] -= gray[top * w + x]
                top++
            }
            while (bottom < minOf(h, y + r + 1)) {
                for (x in columns.indices) columns[x] += gray[bottom * w + x]
                bottom++
            }
            var sum = 0L
            var left = 0
            var right = 0
            for (x in 0 until w) {
                while (left < x - r) sum -= columns[left++]
                while (right < minOf(w, x + r + 1)) sum += columns[right++]
                val mean = sum.toFloat() / ((right - left) * (bottom - top))
                out[y * w + x] = gray[y * w + x] < mean * DARKER
            }
        }
        return out
    }
}

/** A successful encoder must also leave bytes before its output can be used as a page. */
internal fun writeScanPagePhoto(file: File, encode: (OutputStream) -> Boolean): Boolean =
    runCatching { FileOutputStream(file).use(encode) }.getOrDefault(false) && file.length() > 0L

internal fun ScanBoundary.quad() = ScanQuad(corners.chunked(2).map { ScanPoint(it[0], it[1]) })
