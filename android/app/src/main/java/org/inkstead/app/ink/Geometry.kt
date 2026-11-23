// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import kotlin.math.PI
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

/** Small geometry helpers shared by the stub core, the eraser preview and the lasso. */
object Geometry {

    /** Even-odd test of ([x], [y]) against a polygon given as `x0, y0, x1, y1, ...`. */
    fun pointInPolygon(x: Float, y: Float, polygon: FloatArray): Boolean {
        val n = polygon.size / 2
        if (n < 3) return false
        var inside = false
        var j = n - 1
        for (i in 0 until n) {
            val xi = polygon[2 * i]
            val yi = polygon[2 * i + 1]
            val xj = polygon[2 * j]
            val yj = polygon[2 * j + 1]
            if ((yi > y) != (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi) inside = !inside
            j = i
        }
        return inside
    }

    fun distanceToSegment(px: Float, py: Float, ax: Float, ay: Float, bx: Float, by: Float): Float {
        val dx = bx - ax
        val dy = by - ay
        val len2 = dx * dx + dy * dy
        val t = if (len2 == 0f) 0f else (((px - ax) * dx + (py - ay) * dy) / len2).coerceIn(0f, 1f)
        return hypot(px - (ax + t * dx), py - (ay + t * dy))
    }

    /** Distance from a point to the edges of a closed polygon. */
    fun distanceToPolygonEdge(px: Float, py: Float, polygon: FloatArray): Float {
        val n = polygon.size / 2
        if (n == 0) return Float.MAX_VALUE
        if (n == 1) return hypot(px - polygon[0], py - polygon[1])
        var best = Float.MAX_VALUE
        var j = n - 1
        for (i in 0 until n) {
            val d = distanceToSegment(px, py, polygon[2 * j], polygon[2 * j + 1], polygon[2 * i], polygon[2 * i + 1])
            if (d < best) best = d
            j = i
        }
        return best
    }

    /**
     * True when a circle of [radius] moved along [path] touches the filled [outline]. Used for the
     * whole-stroke eraser preview; the core makes the real decision on pen-up.
     */
    fun pathTouchesOutline(path: List<InkPoint>, radius: Float, outline: FloatArray, bbox: InkRect): Boolean {
        val box = bbox.inset(-radius)
        for (i in path.indices) {
            val p = path[i]
            // Check the segment from the previous sample too, so fast strokes do not skip over ink.
            val q = if (i > 0) path[i - 1] else p
            val steps = (hypot(p.x - q.x, p.y - q.y) / maxOf(radius, 0.5f)).toInt().coerceAtMost(64)
            for (s in 0..steps) {
                val t = if (steps == 0) 1f else s.toFloat() / steps
                val x = q.x + (p.x - q.x) * t
                val y = q.y + (p.y - q.y) * t
                if (!box.contains(x, y)) continue
                if (pointInPolygon(x, y, outline) || distanceToPolygonEdge(x, y, outline) <= radius) return true
            }
        }
        return false
    }

    fun boundsOf(xy: FloatArray): InkRect? {
        if (xy.size < 2) return null
        var l = Float.MAX_VALUE
        var t = Float.MAX_VALUE
        var r = -Float.MAX_VALUE
        var b = -Float.MAX_VALUE
        var i = 0
        while (i + 1 < xy.size) {
            l = minOf(l, xy[i]); r = maxOf(r, xy[i])
            t = minOf(t, xy[i + 1]); b = maxOf(b, xy[i + 1])
            i += 2
        }
        return InkRect(l, t, r - l, b - t)
    }

    /**
     * A simple variable-width outline: offsets each point by half its width on both sides and
     * closes the ends with round caps. The stub core uses it; the real core has its own, smoothed
     * geometry per pen.
     */
    fun simpleOutline(style: StrokeStyle, points: List<InkPoint>): FloatArray {
        if (points.isEmpty()) return FloatArray(0)
        val half = points.map { halfWidth(style, it) }
        if (points.size == 1 || points.all { it.x == points[0].x && it.y == points[0].y }) {
            return circle(points[0].x, points[0].y, half[0])
        }
        val left = ArrayList<Float>(points.size * 2)
        val right = ArrayList<Float>(points.size * 2)
        for (i in points.indices) {
            val prev = points[maxOf(0, i - 1)]
            val next = points[minOf(points.lastIndex, i + 1)]
            var dx = next.x - prev.x
            var dy = next.y - prev.y
            val len = hypot(dx, dy)
            if (len == 0f) { dx = 1f; dy = 0f } else { dx /= len; dy /= len }
            val nx = -dy * half[i]
            val ny = dx * half[i]
            left += points[i].x + nx; left += points[i].y + ny
            right += points[i].x - nx; right += points[i].y - ny
        }
        val out = ArrayList<Float>(left.size + right.size + 32)
        out += left
        cap(out, points.last(), points[points.lastIndex - 1], half.last())
        for (i in right.size / 2 - 1 downTo 0) { out += right[2 * i]; out += right[2 * i + 1] }
        cap(out, points.first(), points[1], half.first())
        return out.toFloatArray()
    }

    private fun halfWidth(style: StrokeStyle, p: InkPoint): Float {
        val pressure = if (p.pressure.isNaN() || p.pressure < 0f) 0.5f else p.pressure.coerceIn(0f, 1f)
        val factor = when (style.tool) {
            PenTool.Ballpoint -> 0.85f + 0.3f * pressure
            PenTool.Fountain -> 0.4f + 1.2f * pressure
            PenTool.Pencil -> (0.7f + 0.4f * pressure) * PencilTilt.widthFactor(p.altitude)
            PenTool.Highlighter, PenTool.Tape -> 1f
            PenTool.Calligraphy -> 0.5f + 0.6f * pressure
            PenTool.SoftPaint -> 0.8f + 0.4f * pressure
            PenTool.Brush -> 0.2f + 1.6f * pressure
            // Pressure makes the paint wetter, so wider (PEN-34 T3); the core adds wetness and tilt.
            PenTool.Watercolor -> 0.75f + 0.5f * pressure
        }
        return maxOf(0.1f, style.width * factor / 2f)
    }

    /** Half circle around [tip], on the side away from [before]. */
    private fun cap(out: MutableList<Float>, tip: InkPoint, before: InkPoint, r: Float) {
        val dir = atan2(tip.y - before.y, tip.x - before.x)
        val steps = 6
        for (s in 1 until steps) {
            val a = dir - PI.toFloat() / 2 + PI.toFloat() * s / steps
            out += tip.x + r * cos(a); out += tip.y + r * sin(a)
        }
    }

    private fun circle(cx: Float, cy: Float, r: Float): FloatArray {
        val n = 12
        return FloatArray(n * 2) { i ->
            val a = 2 * PI.toFloat() * (i / 2) / n
            if (i % 2 == 0) cx + r * cos(a) else cy + r * sin(a)
        }
    }
}

/**
 * How much wider the pencil draws when tilted (Pencil T2): the core's rule (`radius` in
 * core/crates/inkstead-core/src/ink/geometry.rs). Under 30° altitude the line widens, up to 4× with
 * the pen flat, so the side of the tip shades. An unknown altitude (a pen without tilt) is upright.
 */
object PencilTilt {
    fun widthFactor(altitudeRad: Float): Float {
        if (altitudeRad.isNaN() || altitudeRad < 0f) return 1f
        val degrees = Math.toDegrees(altitudeRad.toDouble()).toFloat()
        return if (degrees < 30f) 1f + 3f * (30f - degrees) / 30f else 1f
    }

    /** The width the hover tip shows for [tool] held at [altitudeRad] (Pencil T4). */
    fun hoverWidth(tool: PenTool?, widthPt: Float, altitudeRad: Float): Float =
        if (tool == PenTool.Pencil) widthPt * widthFactor(altitudeRad) else widthPt
}
