// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.InkRect
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * The lasso selection's handles and where a dragged selection lands (PEN-13, docs/spec/tools/lasso.md
 * T3 and T4), kept apart from the ink surface so they can be tested.
 */
object SelectionDrag {
    /** The rotation handle snaps every 15°. */
    const val ROTATION_STEP = (Math.PI / 12).toFloat()

    /** The turn for the rotation handle dragged [raw] radians: on the nearest 15° step, or free with a second finger or snapping off. */
    fun rotation(raw: Float, free: Boolean): Float = if (free) raw else step(raw) * ROTATION_STEP

    /** The 15° step a turn of [raw] radians is on; a new step gives a tick. */
    fun step(raw: Float): Int = (raw / ROTATION_STEP).roundToInt()

    /**
     * A corner handle scales evenly around the opposite corner ([ax], [ay]), so the selection keeps
     * its proportions: the scale is how far the handle is from it now against [startDist].
     */
    fun cornerScale(ax: Float, ay: Float, startDist: Float, x: Float, y: Float): Affine {
        val k = (hypot(x - ax, y - ay) / max(1f, startDist)).coerceIn(0.05f, 20f)
        return Affine.scale(k, k, ax, ay)
    }

    /**
     * Where a selection dragged on the live page lands in the page flow (T4): when the middle of
     * [bounds] moved by [m] is over another page's slot, that page and the move in its own points;
     * null when it stays on the live page. [slots] are the pages' places in the flow.
     */
    fun dropPage(bounds: InkRect, m: Affine, live: Int, slots: List<InkRect>): Pair<Int, Affine>? {
        if (live !in slots.indices) return null
        val origin = slots[live]
        val cx = bounds.x + bounds.width / 2
        val cy = bounds.y + bounds.height / 2
        val fx = m.mapX(cx, cy) + origin.x
        val fy = m.mapY(cx, cy) + origin.y
        fun inside(r: InkRect) = fx >= r.x && fx <= r.right && fy >= r.y && fy <= r.bottom
        if (inside(origin)) return null
        val k = slots.indexOfFirst { inside(it) }
        if (k < 0 || k == live) return null
        return k to Affine.translate(origin.x - slots[k].x, origin.y - slots[k].y).after(m)
    }
}
