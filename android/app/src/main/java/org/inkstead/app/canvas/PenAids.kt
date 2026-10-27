// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.PenDefaults
import kotlin.math.hypot

/**
 * Hold to snap (PEN-18): the pen counts as held when it stayed within [stillPt] (1 mm) for
 * [delayMs]. Fires once per hold; moving on starts a new wait.
 */
class HoldDetector(var delayMs: Int = 400, private val stillPt: Float = PenDefaults.mm(1f)) {
    private var ax = Float.NaN
    private var ay = Float.NaN
    private var at = 0L
    private var fired = false

    fun reset() {
        ax = Float.NaN
        ay = Float.NaN
        fired = false
    }

    fun sample(x: Float, y: Float, tMs: Long) {
        if (ax.isNaN() || hypot(x - ax, y - ay) > stillPt) {
            ax = x
            ay = y
            at = tMs
            fired = false
        }
    }

    /** True once when the pen has been still long enough at [nowMs]. */
    fun held(nowMs: Long): Boolean {
        if (fired || ax.isNaN() || nowMs - at < delayMs) return false
        fired = true
        return true
    }
}

/**
 * The laser pointer's trail (PEN-23): points fade out over [fadeMs]. In dot mode only the newest
 * point shows. Nothing of it is ever stored.
 */
class LaserTrail(var fadeMs: Int = 1500, var trail: Boolean = true) {
    class Point(val x: Float, val y: Float, val tMs: Long)

    private val points = ArrayList<Point>()

    fun add(x: Float, y: Float, tMs: Long) {
        points += Point(x, y, tMs)
    }

    /** Breaks the trail between two touches. */
    fun lift(tMs: Long) {
        points += Point(Float.NaN, Float.NaN, tMs)
    }

    fun clear() = points.clear()

    /** Visible points with their opacity at [nowMs]; NaN points separate strokes. */
    fun visible(nowMs: Long): List<Pair<Point, Float>> {
        points.removeAll { nowMs - it.tMs > fadeMs }
        if (!trail) return points.lastOrNull { !it.x.isNaN() }?.let { listOf(it to 1f) }.orEmpty()
        return points.map { it to (1f - (nowMs - it.tMs).toFloat() / fadeMs).coerceIn(0f, 1f) }
    }

    fun isEmpty(nowMs: Long): Boolean = visible(nowMs).none { !it.first.x.isNaN() }
}

/**
 * The hover preview of PEN-06: a circle exactly as wide as the line will be at the current zoom,
 * in view pixels.
 */
object HoverPreview {
    fun radiusPx(widthPt: Float, scale: Float): Float = maxOf(1f, widthPt * scale / 2f)
}
