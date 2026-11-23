// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * What one touch event adds to the wet ink (#190): [piece] is final and kept until the pen lifts
 * (empty when there is none), [live] is the moving end, drawn this once. [restart] drops the
 * pieces kept so far. Polygons are `x0, y0, x1, y1, ...` in pt; the pieces and the live polygon
 * overlap a little, so they are filled in one opaque color with the stroke's opacity on the group.
 */
class WetUpdate(val restart: Boolean, val piece: FloatArray, val live: FloatArray)

/** The stroke the pen is drawing, as wet ink. */
interface WetStroke {
    /** Adds the points since the last call; [predicted] points are drawn this once and not kept. */
    fun add(points: List<InkPoint>, predicted: List<InkPoint>): WetUpdate
}

/** Without the core's wet stroke: the whole outline every time, as one live polygon. */
class WholeOutlineWetStroke(
    private val style: StrokeStyle,
    private val outline: (StrokeStyle, List<InkPoint>) -> FloatArray,
) : WetStroke {
    private val points = ArrayList<InkPoint>()

    override fun add(points: List<InkPoint>, predicted: List<InkPoint>): WetUpdate {
        this.points.addAll(points)
        return WetUpdate(restart = false, piece = FloatArray(0), live = outline(style, this.points + predicted))
    }
}
