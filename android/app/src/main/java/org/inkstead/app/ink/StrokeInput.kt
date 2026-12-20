// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import kotlin.math.hypot

/**
 * Collects the samples of one stroke (or eraser or lasso motion) in page coordinates. Every
 * sample is kept, including the historical ones a MotionEvent batches; only exact duplicates are
 * dropped (PEN-01).
 */
class StrokeInput {
    private val list = ArrayList<InkPoint>(256)
    private var startMs = -1L

    val points: List<InkPoint> get() = list
    val isEmpty: Boolean get() = list.isEmpty()

    /** [eventTimeMs] is the sample time from the input system. */
    fun add(x: Float, y: Float, pressure: Float, altitude: Float, azimuth: Float, eventTimeMs: Long) {
        if (startMs < 0) startMs = eventTimeMs
        val t = (eventTimeMs - startMs).coerceIn(0L, Int.MAX_VALUE.toLong()).toInt()
        val last = list.lastOrNull()
        // Compared by bits, so unknown (NaN) values count as equal.
        if (last != null && last.x == x && last.y == y && last.pressure.toBits() == pressure.toBits() &&
            last.altitude.toBits() == altitude.toBits() && last.azimuth.toBits() == azimuth.toBits()
        ) {
            return
        }
        list += InkPoint(x, y, pressure, altitude, azimuth, t)
    }

    fun clear() {
        list.clear()
        startMs = -1L
    }

    fun snapshot(): List<InkPoint> = ArrayList(list)

    /** The points as `x0, y0, x1, y1, ...`, for the lasso polygon. */
    fun toPolygon(): FloatArray {
        val out = FloatArray(list.size * 2)
        list.forEachIndexed { i, p -> out[2 * i] = p.x; out[2 * i + 1] = p.y }
        return out
    }

    /**
     * A short predicted tail (PEN-02): linear extrapolation from the recent velocity, at most
     * [aheadMs] ahead and [maxLength] pt long, halved after a sharp turn and damped when curving
     * so tight turns and reversals do not overshoot or shoot backwards. Never stored.
     */
    fun predict(aheadMs: Int = 20, maxLength: Float = PenDefaults.mm(3f)): List<InkPoint> {
        if (list.size < 3) return emptyList()
        val last = list.last()
        val prev = list[list.size - 2]
        val beforePrev = list[list.size - 3]
        val bx = last.x - prev.x
        val by = last.y - prev.y
        val lenB = hypot(bx, by)
        if (lenB < 1e-4f) return emptyList()

        // Velocity over roughly the last 16 ms, stopping before any segment that turns more than
        // 45° away from the latest motion so a reversal never averages incoming and outgoing legs.
        var i = list.size - 2
        while (i > 0 && last.tMs - list[i].tMs < 16) {
            val sx = list[i].x - list[i - 1].x
            val sy = list[i].y - list[i - 1].y
            val lenS = hypot(sx, sy)
            if (lenS > 1e-4f && (sx * bx + sy * by) / (lenS * lenB) < 0.7071f) break
            i--
        }
        val from = list[i]
        val dt = (last.tMs - from.tMs).toFloat()
        if (dt <= 0f) return emptyList()
        var vx = (last.x - from.x) / dt
        var vy = (last.y - from.y) / dt
        var length = hypot(vx, vy) * aheadMs
        if (length < 0.5f) return emptyList()
        if (length > maxLength) {
            val scale = maxLength / length
            vx *= scale; vy *= scale; length = maxLength
        }
        val ax = prev.x - beforePrev.x
        val ay = prev.y - beforePrev.y
        val lenA = hypot(ax, ay)
        val k = if (lenA > 1e-4f) {
            val cosTurn = ((ax * bx + ay * by) / (lenA * lenB)).coerceIn(-1f, 1f)
            if (cosTurn < 0f) 0.5f else 0.5f + 0.5f * cosTurn
        } else {
            1f
        }
        val steps = 2
        return (1..steps).map { s ->
            val f = k * s / steps
            last.copy(x = last.x + vx * aheadMs * f, y = last.y + vy * aheadMs * f, tMs = last.tMs + (aheadMs * f).toInt())
        }
    }

    companion object {
        /**
         * Converts Android's stylus axes to the core's angles. [tilt] is the angle from the
         * screen normal (AXIS_TILT, radians); [orientation] is the direction the pen points
         * (MotionEvent.getOrientation, radians, 0 = up, clockwise positive).
         * Returns altitude (from the screen plane, pi/2 = upright) and azimuth (from the +x axis,
         * clockwise in screen space, 0..2pi).
         */
        fun altitudeAzimuth(tilt: Float, orientation: Float): Pair<Float, Float> {
            val altitude = (Math.PI / 2 - tilt).toFloat().coerceIn(0f, (Math.PI / 2).toFloat())
            // Orientation 0 points up (-y). The azimuth is measured from +x, so subtract a quarter.
            var azimuth = (orientation - Math.PI / 2).toFloat()
            val twoPi = (2 * Math.PI).toFloat()
            azimuth = ((azimuth % twoPi) + twoPi) % twoPi
            return altitude to azimuth
        }

        /** Unknown pressure or angle, as the core expects it (core/README.md). */
        const val UNKNOWN = Float.NaN

        fun length(points: List<InkPoint>): Float {
            var sum = 0f
            for (i in 1 until points.size) sum += hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
            return sum
        }
    }
}
