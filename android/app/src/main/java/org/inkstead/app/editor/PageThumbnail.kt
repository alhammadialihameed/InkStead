// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.BitmapFactory
import android.util.LruCache
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.asAndroidPath
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.SvgPreview
import org.inkstead.app.ink.Templates
import java.io.File
import kotlin.math.roundToInt

/** A thumbnail ready to draw: the parsed SVG preview turned into Compose paths, and its pictures decoded small. */
class Thumbnail(
    val image: SvgPreview.Image,
    val paths: List<Pair<Path, SvgPreview.Shape>>,
    val pictures: List<Pair<SvgPreview.Picture, ImageBitmap>> = emptyList(),
)

/**
 * Parses an SVG preview; null when there is none or it cannot be read. [assetFile] finds the file
 * of a picture (`assets/…`), so a scanned page shows its scan; without it pictures are left out.
 * Decodes pictures: not on the main thread.
 */
fun loadThumbnail(svg: String, assetFile: ((String) -> File?)? = null): Thumbnail? {
    val image = SvgPreview.parse(svg) ?: return null
    val paths = image.shapes.mapNotNull { shape ->
        runCatching {
            val path = PathParser().parsePathString(shape.pathData).toPath()
            // A turned page's ink is in a turned group (#393).
            shape.transform?.let { path.asAndroidPath().transform(it.toMatrix()) }
            path to shape
        }.getOrNull()
    }
    val pictures = if (assetFile == null) {
        emptyList()
    } else {
        image.pictures.mapNotNull { p -> assetFile(p.href)?.let { ThumbnailPictures.load(it) }?.let { p to it } }
    }
    return Thumbnail(image, paths, pictures)
}

/** Pictures decoded small for thumbnails, kept while their file is unchanged. */
object ThumbnailPictures {
    /** Long side in px: sharp enough for the pages panel and the strip. */
    private const val LONG_SIDE = 480
    private val cache = object : LruCache<String, ImageBitmap>(24 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ImageBitmap): Int = value.width * value.height * 4
    }

    fun load(file: File): ImageBitmap? {
        if (!file.isFile) return null
        val key = "${file.path}\u0000${file.lastModified()}"
        cache.get(key)?.let { return it }
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.path, bounds)
        if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= LONG_SIDE) sample *= 2
        val bitmap = BitmapFactory.decodeFile(file.path, BitmapFactory.Options().apply { inSampleSize = sample }) ?: return null
        return bitmap.asImageBitmap().also { cache.put(key, it) }
    }
}

/**
 * One page in the overview. Draws the saved SVG preview (PEN-16) when there is one; a page that
 * has never been saved shows its paper only. [loadSvg] runs off the main thread and is called
 * again when [version] changes.
 */
@Composable
fun PageThumbnail(
    page: PageSummary,
    version: Int,
    loadSvg: (String) -> String,
    modifier: Modifier = Modifier,
    assetFile: ((String) -> File?)? = null,
    /** The page's paper color (`#RRGGBBAA`), empty for the theme's page. */
    paperColor: String = "",
) {
    val ink = LocalInkColors.current
    val look = org.inkstead.app.editor.CanvasColors(0, ink.page.toArgb(), 0, ink.templateLine.toArgb(), 0, 0, 0).onPaper(paperColor)
    // A turn (PAG-28) does not save the page again, so it asks for the turned preview itself.
    val thumb by produceState<Thumbnail?>(initialValue = null, page.id, version, page.rotation) {
        value = withContext(Dispatchers.IO) { runCatching { loadThumbnail(loadSvg(page.id), assetFile) }.getOrNull() }
    }
    val pattern = Templates.pattern(page.template, page.width, page.height)
    Canvas(modifier) {
        drawRect(Color(look.page))
        val k = size.width / page.width
        val t = thumb
        if (t != null) {
            val img = t.image
            val sx = size.width / img.viewWidth
            val sy = size.height / img.viewHeight
            clipRect {
                withTransform({
                    scale(sx, sy, pivot = Offset.Zero)
                    translate(-img.viewX, -img.viewY)
                }) {
                    // Ink is filled; template lines are stroked. Without any stroked shape the preview has
                    // no template, so draw the paper pattern under the ink.
                    if (img.shapes.none { it.stroke != null }) drawPattern(pattern, Color(look.templateLine), 1f / sx)
                    drawThumbnail(t)
                }
            }
        } else if (page.rotation == 0) {
            withTransform({ scale(k, k, pivot = Offset.Zero) }) { drawPattern(pattern, Color(look.templateLine), 1f / k) }
        }
    }
}

/**
 * The preview's shapes and pictures in the order the SVG has them: the paper, then a scan saved as
 * pages, then the ink written on it.
 */
internal fun DrawScope.drawThumbnail(t: Thumbnail) {
    t.paths.forEachIndexed { i, (path, shape) ->
        for ((p, bitmap) in t.pictures) if (p.after == i) drawPicture(p, bitmap)
        shape.fill?.let { drawPath(path, Color(it), style = Fill) }
        shape.stroke?.let { drawPath(path, Color(it), style = Stroke(width = shape.strokeWidth)) }
    }
    for ((p, bitmap) in t.pictures) if (p.after >= t.paths.size) drawPicture(p, bitmap)
}

/** The preview's transform as an Android matrix. */
internal fun SvgPreview.Transform.toMatrix(): android.graphics.Matrix =
    android.graphics.Matrix().apply { setValues(floatArrayOf(a, c, e, b, d, f, 0f, 0f, 1f)) }

/** A picture fitted into its box and centred, as the preview's "xMidYMid meet" asks; turned with its group. */
internal fun DrawScope.drawPicture(p: SvgPreview.Picture, bitmap: ImageBitmap) {
    val t = p.transform ?: return drawFitted(p, bitmap)
    val m = androidx.compose.ui.graphics.Matrix(floatArrayOf(t.a, t.b, 0f, 0f, t.c, t.d, 0f, 0f, 0f, 0f, 1f, 0f, t.e, t.f, 0f, 1f))
    withTransform({ transform(m) }) { drawFitted(p, bitmap) }
}

private fun DrawScope.drawFitted(p: SvgPreview.Picture, bitmap: ImageBitmap) {
    val k = minOf(p.width / bitmap.width, p.height / bitmap.height)
    val w = bitmap.width * k
    val h = bitmap.height * k
    drawImage(
        bitmap,
        dstOffset = IntOffset((p.x + (p.width - w) / 2).roundToInt(), (p.y + (p.height - h) / 2).roundToInt()),
        dstSize = IntSize(w.roundToInt().coerceAtLeast(1), h.roundToInt().coerceAtLeast(1)),
        filterQuality = FilterQuality.Medium,
    )
}

private fun DrawScope.drawPattern(pattern: Templates.Pattern, color: Color, hairline: Float) {
    for (l in pattern.lines) {
        drawLine(color, Offset(l.x1, l.y1), Offset(l.x2, l.y2), strokeWidth = maxOf(Templates.LINE_WIDTH, hairline))
    }
    for ((x, y) in pattern.dots) drawCircle(color, radius = maxOf(pattern.dotRadius, hairline), center = Offset(x, y))
}
