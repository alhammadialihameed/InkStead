// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import android.os.Build
import android.view.HapticFeedbackConstants
import android.view.MotionEvent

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

/** How the laser shows on the page (PEN-23). */
object LaserLook {
    /** Relative luminance under a half: a dark page. */
    fun isDark(argb: Int): Boolean {
        val r = (argb shr 16 and 0xFF) / 255f
        val g = (argb shr 8 and 0xFF) / 255f
        val b = (argb and 0xFF) / 255f
        return 0.2126f * r + 0.7152f * g + 0.0722f * b < 0.5f
    }

    /** On a dark page the laser is a lighter tint of its color, halfway to white (Laser T7). */
    fun tint(argb: Int, darkPage: Boolean): Int {
        if (!darkPage) return argb
        fun half(shift: Int): Int {
            val c = argb shr shift and 0xFF
            return (c + (255 - c) / 2) shl shift
        }
        return (argb and 0xFF000000.toInt()) or half(16) or half(8) or half(0)
    }
}

/**
 * The hover preview of PEN-06: a circle exactly as wide as the line will be at the current zoom,
 * in view pixels.
 */
object HoverPreview {
    fun radiusPx(widthPt: Float, scale: Float): Float = maxOf(1f, widthPt * scale / 2f)

    /** Below this radius (dp) the tip would vanish under the pen; it shows as a ring this size. */
    const val MIN_RADIUS_DP = 1.5f

    /**
     * The tip at ([x], [y]) page pt for a pen [widthPt] wide, as the overlay draws it (Pen T6). A
     * dot's radius is in dp, so on screen it is [widthPt] × [scale] px across: the line's own width
     * at this zoom. A tip under 6 px is a ring, so it still shows.
     */
    fun dot(x: Float, y: Float, widthPt: Float, argb: Int, scale: Float, density: Float): OverlayItem.Dot {
        val r = radiusPx(widthPt, scale) / density
        return OverlayItem.Dot(x, y, maxOf(r, MIN_RADIUS_DP), argb, ring = widthPt * scale < 6f)
    }

    /**
     * The eraser's circle at ([x], [y]) page pt for an eraser [sizePt] across, before it touches
     * (Eraser T5). Its size is at paper scale: [sizePt] × [scale] px across on screen, so it
     * doubles at 200 %.
     */
    fun eraserRing(x: Float, y: Float, sizePt: Float, argb: Int, scale: Float, density: Float): OverlayItem.Dot =
        OverlayItem.Dot(x, y, maxOf(sizePt * scale / 2f / density, MIN_RADIUS_DP), argb, ring = true)
}

/**
 * A pointer the system takes back (Pen T4): `ACTION_CANCEL`, or a lift with `FLAG_CANCELED`
 * (Android 13 and later), which is the system's palm rejection. The stroke that pointer started is
 * dropped and the page drawn again, rather than kept.
 */
object CancelledPointer {
    fun isCancelled(actionMasked: Int, flags: Int, sdk: Int): Boolean = when (actionMasked) {
        MotionEvent.ACTION_CANCEL -> true
        MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP ->
            sdk >= Build.VERSION_CODES.TIRAMISU && (flags and MotionEvent.FLAG_CANCELED) != 0
        else -> false
    }
}

/**
 * The haptic when a held stroke snaps into a shape (Shapes T1): the system's confirm constant
 * (Android 11) or gesture threshold (Android 14), which the person's vibration setting can turn off;
 * a clock tick before.
 */
object ShapeSnapHaptic {
    fun constant(sdk: Int): Int = when {
        sdk >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE -> HapticFeedbackConstants.GESTURE_THRESHOLD_ACTIVATE
        sdk >= Build.VERSION_CODES.R -> HapticFeedbackConstants.CONFIRM
        else -> HapticFeedbackConstants.CLOCK_TICK
    }
}

/**
 * The haptic for each 5 % step of a pie's angle handle (PEN-33): the system's segment tick for
 * discrete steps (Android 14), kept subtle; a clock tick before.
 */
object SegmentHaptic {
    fun constant(sdk: Int): Int =
        if (sdk >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) HapticFeedbackConstants.SEGMENT_TICK else HapticFeedbackConstants.CLOCK_TICK
}
