// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * Maps page points to view pixels: `screen = page * scale + offset`. Immutable; every gesture
 * returns a new value.
 */
data class ViewTransform(val scale: Float, val offsetX: Float, val offsetY: Float) {

    fun toScreenX(x: Float) = x * scale + offsetX
    fun toScreenY(y: Float) = y * scale + offsetY
    fun toPageX(sx: Float) = (sx - offsetX) / scale
    fun toPageY(sy: Float) = (sy - offsetY) / scale

    val pageToScreen: Affine get() = Affine(a = scale, d = scale, tx = offsetX, ty = offsetY)

    fun pan(dx: Float, dy: Float) = copy(offsetX = offsetX + dx, offsetY = offsetY + dy)

    /** Zooms by [factor] around the view point ([fx], [fy]), kept within [minScale]..[maxScale]. */
    fun zoom(factor: Float, fx: Float, fy: Float, minScale: Float, maxScale: Float): ViewTransform {
        val newScale = (scale * factor).coerceIn(minScale, maxScale)
        val f = newScale / scale
        return ViewTransform(newScale, fx - (fx - offsetX) * f, fy - (fy - offsetY) * f)
    }

    /**
     * Stops scrolling once a page edge is [top], [side] or [bottom] px inside the view. The page
     * is centred horizontally while it is narrower than the view, and sits at [top] while it is
     * shorter.
     */
    fun clamp(viewW: Float, viewH: Float, pageW: Float, pageH: Float, side: Float, top: Float, bottom: Float): ViewTransform {
        val w = pageW * scale
        val h = pageH * scale
        val x = if (w + 2 * side <= viewW) (viewW - w) / 2 else offsetX.coerceIn(viewW - w - side, side)
        val y = offsetY.coerceIn(minOf(top, viewH - h - bottom), top)
        return ViewTransform(scale, x, y)
    }

    companion object {
        /** The page at full view width minus [margin] on each side, top aligned. */
        fun fitWidth(viewW: Float, pageW: Float, margin: Float, top: Float): ViewTransform {
            val scale = maxOf(0.05f, (viewW - 2 * margin) / pageW)
            return ViewTransform(scale, (viewW - pageW * scale) / 2, top)
        }

        /** The whole page visible, centred. */
        fun fitPage(viewW: Float, viewH: Float, pageW: Float, pageH: Float, margin: Float, top: Float, bottom: Float): ViewTransform {
            val scale = maxOf(0.05f, minOf((viewW - 2 * margin) / pageW, (viewH - top - bottom) / pageH))
            return ViewTransform(scale, (viewW - pageW * scale) / 2, top + (viewH - top - bottom - pageH * scale) / 2)
        }
    }
}
