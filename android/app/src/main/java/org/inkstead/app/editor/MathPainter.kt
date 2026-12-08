// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextPaint
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.InkColor
import org.inkstead.app.math.GraphPlot
import org.inkstead.app.math.MathPrefs
import org.inkstead.app.math.SearchMathBridge
import org.inkstead.app.math.tickText

/**
 * Formula and graph objects on the page (AUD-18, AUD-19). The canvas API hands them over as
 * objects of an unknown kind; their `type` says which. Formulas are drawn as the core's display
 * text, always left to right; graphs from the core's samples. The graph sheet draws with the
 * same rules, so a graph looks the same in both.
 */
object MathPainter {
    private val plots = object : LinkedHashMap<String, GraphPlot>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, GraphPlot>?): Boolean = size > 48
    }
    private val texts = object : LinkedHashMap<String, String>(64, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, String>?): Boolean = size > 256
    }

    /** Draws [o] when it is a formula or a graph; false for other unknown objects. */
    fun draw(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>, scale: Float): Boolean {
        if (SearchMathBridge.math == null) return false
        return when (m["type"]) {
            "math" -> { drawFormula(canvas, o, m["latex"] as? String ?: "", m["color"] as? String); true }
            "graph" -> { drawGraph(canvas, o, m, scale); true }
            else -> false
        }
    }

    private fun displayText(latex: String): String {
        synchronized(texts) { texts[latex]?.let { return it } }
        val text = runCatching { SearchMathBridge.math?.displayText(latex, MathPrefs.settings) }.getOrNull() ?: latex
        synchronized(texts) { texts[latex] = text }
        return text
    }

    private fun drawFormula(canvas: Canvas, o: CanvasObject, latex: String, colorHex: String? = null) {
        val w = if (o.w > 0f) o.w else 160f
        val h = if (o.h > 0f) o.h else 40f
        val paint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.SERIF
            textSize = (h * 0.6f).coerceIn(12f, 32f)
            color = if (!colorHex.isNullOrBlank()) {
                runCatching { InkColor.toArgb(colorHex) }.getOrDefault(0xFF1A1A1A.toInt())
            } else {
                0xFF1A1A1A.toInt()
            }
        }
        val text = displayText(latex).ifEmpty { latex }
        // Formulas read left to right in every language (AUD-18); a long one is cut off.
        val shown = android.text.TextUtils.ellipsize(text, paint, w, android.text.TextUtils.TruncateAt.END).toString()
        val baseline = o.y + h / 2 - (paint.descent() + paint.ascent()) / 2
        canvas.drawText(shown, o.x, baseline, paint)
    }

    private fun plotFor(json: String, w: Float, h: Float): GraphPlot? {
        val math = SearchMathBridge.math ?: return null
        val settings = MathPrefs.settings
        val key = "${w.toInt()}x${h.toInt()}|${settings.degrees}|$json"
        synchronized(plots) { plots[key]?.let { return it } }
        val plot = runCatching { math.plot(json, w.toInt(), h.toInt(), settings) }.getOrNull() ?: return null
        synchronized(plots) { plots[key] = plot }
        return plot
    }

    private fun drawGraph(canvas: Canvas, o: CanvasObject, m: Map<String, Any?>, scale: Float) {
        if (o.w <= 4f || o.h <= 4f) return
        val plot = plotFor(o.json, o.w, o.h) ?: return
        val grid = (m["view"] as? Map<*, *>)?.get("grid") as? Boolean ?: true
        canvas.save()
        canvas.translate(o.x, o.y)
        GraphDrawing.draw(canvas, plot, o.w, o.h, GraphDrawing.Style(showGrid = grid, background = 0xE6FFFFFF.toInt(), hairline = 1f / scale), MathPrefs.settings.separator)
        val border = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1f / scale
            color = 0xFFCCCCCC.toInt()
        }
        canvas.drawRect(0f, 0f, o.w, o.h, border)
        canvas.restore()
    }
}

/** Draws a sampled graph into a box at the origin, [w] by [h]. Shared by the page and the sheet. */
object GraphDrawing {
    class Style(
        val showGrid: Boolean = true,
        val background: Int? = null,
        val grid: Int = 0xFFE0E0E0.toInt(),
        val axis: Int = 0xFF737373.toInt(),
        val label: Int = 0xFF666666.toInt(),
        val lineWidth: Float = 2f,
        val textSize: Float = 9f,
        /** The width of a one-pixel line. */
        val hairline: Float = 0.5f,
    )

    fun draw(canvas: Canvas, plot: GraphPlot, w: Float, h: Float, look: Style, separator: String) {
        canvas.save()
        canvas.clipRect(0f, 0f, w, h)
        look.background?.let { bg -> canvas.drawRect(RectF(0f, 0f, w, h), Paint().apply { color = bg }) }
        val line = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.style = Paint.Style.STROKE }
        val ax = plot.viewX(0.0, w).coerceIn(0f, w)
        val ay = plot.viewY(0.0, h).coerceIn(0f, h)
        if (look.showGrid) {
            line.color = look.grid
            line.strokeWidth = look.hairline
            for (x in plot.xTicks) plot.viewX(x, w).let { canvas.drawLine(it, 0f, it, h, line) }
            for (y in plot.yTicks) plot.viewY(y, h).let { canvas.drawLine(0f, it, w, it, line) }
        }
        line.color = look.axis
        line.strokeWidth = look.hairline * 2
        canvas.drawLine(0f, ay, w, ay, line)
        canvas.drawLine(ax, 0f, ax, h, line)

        val text = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            color = look.label
            textSize = look.textSize
        }
        for (x in plot.xTicks) {
            if (kotlin.math.abs(x) < 1e-12) continue
            val label = tickText(x, separator)
            val tw = text.measureText(label)
            val below = ay + 2 + look.textSize <= h
            canvas.drawText(label, plot.viewX(x, w) - tw / 2, if (below) ay + 2 + look.textSize else ay - 3, text)
        }
        for (y in plot.yTicks) {
            if (kotlin.math.abs(y) < 1e-12) continue
            val label = tickText(y, separator)
            val tw = text.measureText(label)
            val right = ax + 3 + tw <= w
            canvas.drawText(label, if (right) ax + 3 else ax - 3 - tw, plot.viewY(y, h) + look.textSize / 3, text)
        }

        line.strokeWidth = look.lineWidth
        line.strokeCap = Paint.Cap.ROUND
        line.strokeJoin = Paint.Join.ROUND
        val dot = Paint(Paint.ANTI_ALIAS_FLAG)
        for (curve in plot.curves) {
            val color = runCatching { InkColor.toArgb(curve.color) }.getOrDefault(0xFF1F6FEB.toInt())
            line.color = color
            dot.color = color
            line.pathEffect = when (curve.style) {
                "dashed" -> DashPathEffect(floatArrayOf(6f, 4f), 0f)
                "dotted" -> DashPathEffect(floatArrayOf(1f, 4f), 0f)
                else -> null
            }
            for (segment in curve.segments) {
                if (segment.size < 4) continue
                val path = Path()
                path.moveTo(plot.viewX(segment[0], w), plot.viewY(segment[1], h))
                var i = 2
                while (i + 1 < segment.size) {
                    path.lineTo(plot.viewX(segment[i], w), plot.viewY(segment[i + 1], h))
                    i += 2
                }
                canvas.drawPath(path, line)
            }
            var i = 0
            while (i + 1 < curve.points.size) {
                canvas.drawCircle(plot.viewX(curve.points[i], w), plot.viewY(curve.points[i + 1], h), 3f, dot)
                i += 2
            }
        }
        line.pathEffect = null
        canvas.restore()
    }
}
