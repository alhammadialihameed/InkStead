// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import kotlin.math.cos
import kotlin.math.sin

/**
 * Mirror transforms for an axis (PEN-29): one image for vertical or horizontal, three for both.
 * The core mirrors the stored strokes; the editor uses the same transforms for the wet preview,
 * so both halves appear at once.
 */
object MirrorMath {
    fun images(axis: MirrorAxis): List<Affine> {
        val vertical = reflect(axis.x, axis.y, axis.angleDeg + 90f)
        val horizontal = reflect(axis.x, axis.y, axis.angleDeg)
        return when (axis.kind) {
            "horizontal" -> listOf(horizontal)
            "both" -> listOf(vertical, horizontal, vertical.after(horizontal))
            else -> listOf(vertical)
        }
    }

    /** Reflection across the line through ([x], [y]) at [deg] degrees. */
    fun reflect(x: Float, y: Float, deg: Float): Affine {
        val t = Math.toRadians(2.0 * deg)
        val c = cos(t).toFloat()
        val s = sin(t).toFloat()
        // Translate to the origin, reflect, translate back.
        return Affine(a = c, b = s, c = s, d = -c, tx = x - c * x - s * y, ty = y - s * x + c * y)
    }
}
