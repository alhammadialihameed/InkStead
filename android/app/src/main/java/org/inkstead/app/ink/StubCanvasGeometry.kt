// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Shape geometry for the stub core: a rough stand-in for the core's recognizer, good enough to
 * try the shape tools without the native library. Outlines are centre lines (`x0, y0, ...`),
 * closed shapes end where they start.
 */
object StubCanvasGeometry : CanvasGeometry {

    /** The 24 shapes of the shape panel (PEN-19), in panel order. */
    val panelKinds = listOf(
        "line", "arrow", "doubleArrow", "curvedArrow", "rectangle", "roundedRectangle", "square", "circle",
        "ellipse", "triangle", "rightTriangle", "diamond", "parallelogram", "trapezoid", "pentagon", "hexagon",
        "octagon", "star", "heart", "cloud", "speechBubble", "cylinder", "cube", "axes",
    )

    override fun recognizeShape(style: PenStyle, points: List<InkPoint>, always: Boolean): ShapeFit? {
        if (points.size < 2) return null
        val xs = points.map { it.x }
        val ys = points.map { it.y }
        val box = InkRect(xs.min(), ys.min(), xs.max() - xs.min(), ys.max() - ys.min())
        // Small strokes are handwriting ("o"), not shapes (PEN-18), unless the shape tool asks.
        if (!always && max(box.width, box.height) < PenDefaults.mm(8f)) return null
        val first = points.first()
        val last = points.last()
        val chord = hypot(last.x - first.x, last.y - first.y)
        val length = StrokeInput.length(points)
        if (length <= 0f) return null
        // Nearly straight: a line. The highlighter only gets lines.
        val deviation = points.maxOf { Geometry.distanceToSegment(it.x, it.y, first.x, first.y, last.x, last.y) }
        if (chord > 0f && deviation < 0.06f * chord + 1f) {
            val (ex, ey) = snapEnd(first.x, first.y, last.x, last.y)
            return line(first.x, first.y, ex, ey, if (style.heads != "none") "arrow" else "line", style.heads)
        }
        if (style.tool == PenTool.Highlighter) return null
        val closed = chord < 0.2f * length
        if (!closed) return if (always) null else null
        // Closed: a circle or ellipse when points keep their distance to the centre, otherwise
        // a rectangle when they hug the box.
        val cx = box.x + box.width / 2
        val cy = box.y + box.height / 2
        val rx = box.width / 2
        val ry = box.height / 2
        if (rx <= 0f || ry <= 0f) return null
        val ellipseError = points.map { abs(hypot((it.x - cx) / rx, (it.y - cy) / ry) - 1f) }.average()
        val boxError = points.map { p ->
            min(min(abs(p.x - box.x), abs(p.x - box.right)), min(abs(p.y - box.y), abs(p.y - box.bottom))) / max(rx, ry)
        }.average()
        return if (ellipseError <= boxError) {
            if (abs(rx - ry) < 0.1f * max(rx, ry)) {
                val r = (rx + ry) / 2
                panelShape("circle", InkRect(cx - r, cy - r, 2 * r, 2 * r))
            } else {
                panelShape("ellipse", box)
            }
        } else {
            panelShape("rectangle", box)
        }
    }

    /** Lines snap to 0, 45 and 90 degrees within 5 (PEN-18). */
    private fun snapEnd(x0: Float, y0: Float, x1: Float, y1: Float): Pair<Float, Float> {
        val angle = atan2(y1 - y0, x1 - x0) * 180f / PI.toFloat()
        val snapped = (angle / 45f).roundToInt() * 45f
        if (abs(angle - snapped) > 5f) return x1 to y1
        val len = hypot(x1 - x0, y1 - y0)
        val rad = snapped * PI.toFloat() / 180f
        return (x0 + len * cos(rad)) to (y0 + len * sin(rad))
    }

    private fun line(x0: Float, y0: Float, x1: Float, y1: Float, type: String, heads: String): ShapeFit {
        val params = Json.write(linkedMapOf("type" to type, "points" to listOf(listOf(x0, y0), listOf(x1, y1)), "heads" to heads))
        return ShapeFit(type, params, floatArrayOf(x0, y0, x1, y1))
    }

    override fun adjustShape(fit: ShapeFit, x: Float, y: Float): ShapeFit {
        val o = fit.outline
        if (o.size < 4) return fit
        return when (fit.kind) {
            "line", "arrow", "doubleArrow" -> {
                val heads = Json.obj(fit.params)["heads"] as? String ?: "none"
                line(o[0], o[1], x, y, fit.kind, heads)
            }
            else -> {
                // Size: the far corner follows the pen, the near one stays.
                val box = Geometry.boundsOf(o) ?: return fit
                val rect = InkRect(min(box.x, x), min(box.y, y), abs(x - box.x), abs(y - box.y))
                if (rect.width < 1f || rect.height < 1f) fit else panelShape(fit.kind, rect)
            }
        }
    }

    override fun panelShape(kind: String, rect: InkRect): ShapeFit {
        val l = rect.x
        val t = rect.y
        val r = rect.right
        val b = rect.bottom
        val w = rect.width
        val h = rect.height
        val cx = l + w / 2
        val cy = t + h / 2
        val pts: List<Float> = when (kind) {
            "line" -> listOf(l, t, r, b)
            "arrow", "doubleArrow" -> listOf(l, cy, r, cy)
            "curvedArrow" -> arc(cx, b, w / 2, h, PI.toFloat(), 2 * PI.toFloat(), open = true)
            "rectangle", "square", "roundedRectangle" -> listOf(l, t, r, t, r, b, l, b, l, t)
            "circle", "ellipse" -> arc(cx, cy, w / 2, h / 2, 0f, 2 * PI.toFloat(), open = false)
            "triangle" -> listOf(cx, t, r, b, l, b, cx, t)
            "rightTriangle" -> listOf(l, t, r, b, l, b, l, t)
            "diamond" -> listOf(cx, t, r, cy, cx, b, l, cy, cx, t)
            "parallelogram" -> listOf(l + w * 0.25f, t, r, t, r - w * 0.25f, b, l, b, l + w * 0.25f, t)
            "trapezoid" -> listOf(l + w * 0.2f, t, r - w * 0.2f, t, r, b, l, b, l + w * 0.2f, t)
            "pentagon" -> polygon(cx, cy, w / 2, h / 2, 5, 0f)
            "hexagon" -> polygon(cx, cy, w / 2, h / 2, 6, PI.toFloat() / 6)
            "octagon" -> polygon(cx, cy, w / 2, h / 2, 8, PI.toFloat() / 8)
            "star" -> star(cx, cy, w / 2, h / 2, 5)
            "heart" -> heart(cx, cy, w / 2, h / 2)
            "cloud" -> cloud(cx, cy, w / 2, h / 2)
            "speechBubble" -> listOf(l, t, r, t, r, t + h * 0.75f, l + w * 0.35f, t + h * 0.75f, l + w * 0.2f, b, l + w * 0.22f, t + h * 0.75f, l, t + h * 0.75f, l, t)
            "cylinder" -> arc(cx, t + h * 0.1f, w / 2, h * 0.1f, 0f, 2 * PI.toFloat(), open = false) +
                listOf(l, t + h * 0.1f, l, b - h * 0.1f) + arc(cx, b - h * 0.1f, w / 2, h * 0.1f, PI.toFloat(), 0f, open = true) +
                listOf(r, b - h * 0.1f, r, t + h * 0.1f)
            "cube" -> {
                val d = min(w, h) * 0.25f
                listOf(l, t + d, r - d, t + d, r - d, b, l, b, l, t + d, l + d, t, r, t, r, b - d, r - d, b, r - d, t + d, r, t)
            }
            "axes" -> listOf(l, cy, r, cy, cx, cy, cx, t, cx, b)
            else -> listOf(l, t, r, t, r, b, l, b, l, t)
        }
        val params = Json.write(linkedMapOf("type" to kind, "rect" to listOf(l, t, w, h)))
        return ShapeFit(kind, params, pts.toFloatArray())
    }

    private fun arc(cx: Float, cy: Float, rx: Float, ry: Float, from: Float, to: Float, open: Boolean): List<Float> {
        val n = 48
        val out = ArrayList<Float>((n + 1) * 2)
        for (i in 0..n) {
            val a = from + (to - from) * i / n
            out += cx + rx * cos(a); out += cy + ry * sin(a)
        }
        if (!open) { out[out.size - 2] = out[0]; out[out.size - 1] = out[1] }
        return out
    }

    private fun polygon(cx: Float, cy: Float, rx: Float, ry: Float, n: Int, offset: Float): List<Float> {
        val out = ArrayList<Float>()
        for (i in 0..n) {
            val a = -PI.toFloat() / 2 + offset + 2 * PI.toFloat() * (i % n) / n
            out += cx + rx * cos(a); out += cy + ry * sin(a)
        }
        return out
    }

    private fun star(cx: Float, cy: Float, rx: Float, ry: Float, points: Int): List<Float> {
        val out = ArrayList<Float>()
        val n = points * 2
        for (i in 0..n) {
            val a = -PI.toFloat() / 2 + 2 * PI.toFloat() * (i % n) / n
            val k = if (i % 2 == 0) 1f else 0.42f
            out += cx + rx * k * cos(a); out += cy + ry * k * sin(a)
        }
        return out
    }

    private fun heart(cx: Float, cy: Float, rx: Float, ry: Float): List<Float> {
        val out = ArrayList<Float>()
        val n = 64
        for (i in 0..n) {
            val t = 2 * PI.toFloat() * (i % n) / n
            val x = 16 * sin(t) * sin(t) * sin(t)
            val y = 13 * cos(t) - 5 * cos(2 * t) - 2 * cos(3 * t) - cos(4 * t)
            out += cx + rx * x / 16f; out += cy - ry * y / 16f
        }
        return out
    }

    private fun cloud(cx: Float, cy: Float, rx: Float, ry: Float): List<Float> {
        val out = ArrayList<Float>()
        val n = 96
        for (i in 0..n) {
            val t = 2 * PI.toFloat() * (i % n) / n
            val k = 0.85f + 0.15f * abs(sin(4 * t))
            out += cx + rx * k * cos(t); out += cy + ry * k * sin(t)
        }
        return out
    }

    override fun snapRulerAngle(deg: Float): Float {
        val snapped = (deg / 15f).roundToInt() * 15f
        return if (abs(deg - snapped) <= 1.5f) snapped else deg
    }

    /** Centre-line points of a fit, as pen samples for a stroke. */
    fun samples(fit: ShapeFit): List<InkPoint> {
        val o = fit.outline
        return (0 until o.size / 2).map { i -> InkPoint(o[2 * i], o[2 * i + 1], 0.5f, Float.NaN, Float.NaN, i) }
    }

    /** Shoelace area of a closed polyline. */
    fun area(xy: FloatArray): Float {
        var sum = 0.0
        val n = xy.size / 2
        for (i in 0 until n) {
            val j = (i + 1) % n
            sum += xy[2 * i].toDouble() * xy[2 * j + 1] - xy[2 * j].toDouble() * xy[2 * i + 1]
        }
        return abs(sum / 2).toFloat()
    }

    fun length(xy: FloatArray): Float {
        var sum = 0f
        for (i in 1 until xy.size / 2) sum += hypot(xy[2 * i] - xy[2 * i - 2], xy[2 * i + 1] - xy[2 * i - 1])
        return sum
    }

    internal fun sqr(v: Float) = v * v

    internal fun dist(ax: Float, ay: Float, bx: Float, by: Float) = sqrt(sqr(ax - bx) + sqr(ay - by))
}
