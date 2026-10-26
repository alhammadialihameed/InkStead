// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Fill
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.withTransform
import androidx.compose.ui.graphics.vector.PathParser
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.inkstead.app.design.LocalInkColors
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.SvgPreview
import org.inkstead.app.ink.Templates

/** A thumbnail ready to draw: the parsed SVG preview turned into Compose paths. */
class Thumbnail(val image: SvgPreview.Image, val paths: List<Pair<Path, SvgPreview.Shape>>)

/** Parses an SVG preview; null when there is none or it cannot be read. */
fun loadThumbnail(svg: String): Thumbnail? {
    val image = SvgPreview.parse(svg) ?: return null
    val paths = image.shapes.mapNotNull { shape ->
        runCatching { PathParser().parsePathString(shape.pathData).toPath() to shape }.getOrNull()
    }
    return Thumbnail(image, paths)
}

/**
 * One page in the overview. Draws the saved SVG preview (PEN-16) when there is one; a page that
 * has never been saved shows its paper only. [loadSvg] runs off the main thread and is called
 * again when [version] changes.
 */
@Composable
fun PageThumbnail(page: PageSummary, version: Int, loadSvg: (String) -> String, modifier: Modifier = Modifier) {
    val ink = LocalInkColors.current
    val thumb by produceState<Thumbnail?>(initialValue = null, page.id, version) {
        value = withContext(Dispatchers.IO) { runCatching { loadThumbnail(loadSvg(page.id)) }.getOrNull() }
    }
    val pattern = Templates.pattern(page.template, page.width, page.height)
    Canvas(modifier) {
        drawRect(ink.page)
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
                    if (img.shapes.none { it.stroke != null }) drawPattern(pattern, ink.templateLine, 1f / sx)
                    for ((path, shape) in t.paths) {
                        shape.fill?.let { drawPath(path, Color(it), style = Fill) }
                        shape.stroke?.let { drawPath(path, Color(it), style = Stroke(width = shape.strokeWidth)) }
                    }
                }
            }
        } else {
            withTransform({ scale(k, k, pivot = Offset.Zero) }) { drawPattern(pattern, ink.templateLine, 1f / k) }
        }
    }
}

private fun DrawScope.drawPattern(pattern: Templates.Pattern, color: Color, hairline: Float) {
    for (l in pattern.lines) {
        drawLine(color, Offset(l.x1, l.y1), Offset(l.x2, l.y2), strokeWidth = maxOf(Templates.LINE_WIDTH, hairline))
    }
    for ((x, y) in pattern.dots) drawCircle(color, radius = maxOf(pattern.dotRadius, hairline), center = Offset(x, y))
}
