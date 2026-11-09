// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas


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
