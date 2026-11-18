// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.math

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.StrokeView
import kotlin.math.ceil
import kotlin.math.min

/**
 * The handwriting a formula is read from, as the math sheet shows it (Formula T3, #171): the
 * strokes' outlines filled in the theme's ink color on the sheet's color, drawn as paths at the
 * screen's density, so they are sharp and never white blobs on a dark sheet.
 */
object MathHandwriting {
    /** The tallest the preview gets, in dp. */
    const val MAX_HEIGHT = 96f

    /**
     * The size (dp) of the preview of strokes within [bounds], at most [maxWidth] wide and
     * [MAX_HEIGHT] tall, keeping their proportions, with a margin of 4 dp; null for no strokes.
     */
    fun size(bounds: InkRect?, maxWidth: Float): Pair<Float, Float>? {
        if (bounds == null || bounds.width <= 0f || bounds.height <= 0f) return null
        val fit = min(min((maxWidth - 8f) / bounds.width, (MAX_HEIGHT - 8f) / bounds.height), 1.5f)
        return ceil(bounds.width * fit + 8f) to ceil(bounds.height * fit + 8f)
    }

    /** The bounds of all [strokes]; null for none. */
    fun bounds(strokes: List<StrokeView>): InkRect? = strokes.map { it.bbox }.reduceOrNull { a, b -> a.union(b) }

    /**
     * Draws [strokes] fitted into [w] × [h] px of [canvas] less a [margin] (px), centred: their
     * outlines filled with [ink] (ARGB) on [background] (ARGB; null leaves it clear, so the
     * sheet shows through).
     */
    fun draw(canvas: Canvas, strokes: List<StrokeView>, w: Float, h: Float, margin: Float, ink: Int, background: Int?) {
        val b = bounds(strokes) ?: return
        if (background != null) canvas.drawColor(background)
        val fit = min((w - 2 * margin) / b.width.coerceAtLeast(1f), (h - 2 * margin) / b.height.coerceAtLeast(1f))
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = ink; style = Paint.Style.FILL }
        canvas.save()
        canvas.translate((w - b.width * fit) / 2f, (h - b.height * fit) / 2f)
        canvas.scale(fit, fit)
        canvas.translate(-b.x, -b.y)
        for (s in strokes) {
            val o = s.outline
            if (o.size < 6) continue
            val path = Path().apply {
                fillType = Path.FillType.WINDING
                moveTo(o[0], o[1])
                var i = 2
                while (i + 1 < o.size) { lineTo(o[i], o[i + 1]); i += 2 }
                close()
            }
            canvas.drawPath(path, paint)
        }
        canvas.restore()
    }
}
