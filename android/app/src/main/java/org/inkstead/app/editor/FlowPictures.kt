// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.os.Handler
import android.os.Looper
import android.util.LruCache
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.vector.PathParser
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.SvgPreview
import org.inkstead.app.ink.Templates
import java.util.concurrent.Executors

/** A page around the live one in the page flow (PAG-09): its place (live page coordinates), picture and paper. */
class FlowPicture(val rect: InkRect, val bitmap: Bitmap?, val paper: Int)

/**
 * Pictures of the pages around the live one, from their saved SVG preview (PEN-16), drawn off the
 * main thread and kept while the page is unchanged. [onReady] runs on the main thread when one
 * arrives, so the page can be drawn again.
 */
class FlowPictures(private val loadSvg: (String) -> String, private val onReady: () -> Unit) {
    private val cache = object : LruCache<String, Bitmap>(64 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap): Int = value.byteCount
    }
    private val pending = HashSet<String>()
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "flow-pictures").apply { isDaemon = true } }
    private val main = Handler(Looper.getMainLooper())

    /**
     * The picture of [page] as saved [version] times, or null while it is drawn; [paper] and
     * [line] are its colors.
     */
    fun get(page: PageSummary, version: Int, paper: Int, line: Int, rtl: Boolean): Bitmap? {
        val key = "${page.id}:$version:${page.width}x${page.height}:$paper:$rtl"
        cache.get(key)?.let { return it }
        if (pending.add(key)) {
            executor.execute {
                val bitmap = runCatching { render(page, loadSvg(page.id), paper, line, rtl) }.getOrNull()
                main.post {
                    pending.remove(key)
                    if (bitmap != null) {
                        cache.put(key, bitmap)
                        onReady()
                    }
                }
            }
        }
        return null
    }

    fun shutdown() = executor.shutdownNow()

    companion object {
        /** Wide enough to read on a tablet at page width; the page around it is mostly glimpsed. */
        private const val WIDTH_PX = 1000

        /** At most this many pixels a picture (an endless page gets narrower instead of huge). */
        private const val MAX_PIXELS = 1_600_000

        /** The page's paper, template and ink, as its thumbnail draws them. */
        fun render(page: PageSummary, svg: String, paper: Int, line: Int, rtl: Boolean): Bitmap {
            val aspect = page.height / page.width
            val w = minOf(WIDTH_PX.toFloat(), kotlin.math.sqrt(MAX_PIXELS / aspect)).toInt().coerceAtLeast(1)
            val h = (w * aspect).toInt().coerceAtLeast(1)
            val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            canvas.drawColor(paper)
            val k = w / page.width
            val image = SvgPreview.parse(svg)
            val fill = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
            val stroke = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.STROKE }
            if (image == null || image.shapes.none { it.stroke != null }) {
                // No template in the preview: the paper pattern under the ink, as the thumbnail does.
                val pattern = Templates.pattern(page.template, page.width, page.height, rtl)
                canvas.save()
                canvas.scale(k, k)
                stroke.color = line
                stroke.strokeWidth = maxOf(Templates.LINE_WIDTH, 1f / k)
                for (l in pattern.lines) canvas.drawLine(l.x1, l.y1, l.x2, l.y2, stroke)
                fill.color = line
                for ((x, y) in pattern.dots) canvas.drawCircle(x, y, maxOf(pattern.dotRadius, 1f / k), fill)
                canvas.restore()
            }
            if (image != null) {
                canvas.save()
                canvas.scale(w / image.viewWidth, h / image.viewHeight)
                canvas.translate(-image.viewX, -image.viewY)
                for (shape in image.shapes) {
                    val path = runCatching { PathParser().parsePathString(shape.pathData).toPath().asAndroidPath() }.getOrNull() ?: continue
                    shape.transform?.let { path.transform(it.toMatrix()) }
                    shape.fill?.let { fill.color = it; canvas.drawPath(path, fill) }
                    shape.stroke?.let {
                        stroke.color = it
                        stroke.strokeWidth = shape.strokeWidth
                        canvas.drawPath(path, stroke)
                    }
                }
                canvas.restore()
            }
            return bitmap
        }
    }
}
