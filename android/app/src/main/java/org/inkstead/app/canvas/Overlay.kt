// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

/**
 * What the canvas tools draw on top of the page while the pen is down or hovering: a shape being
 * held or dragged, a ruled line, mirrored wet ink, straight tape, the laser, the hover tip and
 * snap guides. Everything is in page pt unless the name says px; colors are ARGB. The renderer
 * turns it into Android drawing calls; the tools build it without any Android code.
 */
sealed class OverlayItem {
    /** A polyline or polygon; [widthPx] wins over [widthPt] when it is above zero. */
    class Line(
        val xy: FloatArray,
        val argb: Int,
        val widthPt: Float = 0f,
        val widthPx: Float = 0f,
        val dashed: Boolean = false,
        val closed: Boolean = false,
        val fillArgb: Int = 0,
    ) : OverlayItem()

    /** A filled ink outline, like a committed stroke (wet ink, mirror images). */
    class Fill(val outline: FloatArray, val argb: Int) : OverlayItem()

    /** A dot with a fixed size on screen; [glow] adds the laser's soft halo. */
    class Dot(val x: Float, val y: Float, val radiusPx: Float, val argb: Int, val glow: Boolean = false, val ring: Boolean = false) : OverlayItem()

    /** A short label in a pill, placed at a page point (lengths, angles, spacing). */
    class Label(val x: Float, val y: Float, val text: String) : OverlayItem()

    /** A straight band of tape from one point to another, with its pattern. */
    class Band(val x1: Float, val y1: Float, val x2: Float, val y2: Float, val widthPt: Float, val argb: Int, val pattern: String) : OverlayItem()
}

/** [hidesInk]: the overlay stands in for the wet stroke (a held shape, a ruled line). */
class Overlay(val items: List<OverlayItem>, val hidesInk: Boolean = false) {
    val isEmpty: Boolean get() = items.isEmpty()

    operator fun plus(other: Overlay?): Overlay =
        if (other == null || other.isEmpty) this else Overlay(items + other.items, hidesInk || other.hidesInk)

    companion object {
        val Empty = Overlay(emptyList())
    }
}
