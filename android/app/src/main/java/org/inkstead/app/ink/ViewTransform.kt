// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * Maps page points to view pixels: `screen = shown * scale + offset`, where `shown` is the page as
 * shown: the page itself, or the page turned by [turn] (PAG-28, a turned page keeps its own
 * coordinates). Immutable; every gesture returns a new value.
 */
data class ViewTransform(val scale: Float, val offsetX: Float, val offsetY: Float, val turn: PageTurn? = null) {

    private val turned: Boolean get() = turn?.isTurned == true

    /** Only for an unturned page: the screen x of page x. Turned pages use [toScreen]. */
    fun toScreenX(x: Float) = x * scale + offsetX
    fun toScreenY(y: Float) = y * scale + offsetY
    /** Only for an unturned page: the page x of screen x. Turned pages use [toPage]. */
    fun toPageX(sx: Float) = (sx - offsetX) / scale
    fun toPageY(sy: Float) = (sy - offsetY) / scale

    /** A page point on screen, through the page's turn. */
    fun toScreen(x: Float, y: Float): Pair<Float, Float> {
        val t = turn
        if (t == null || !t.isTurned) return toScreenX(x) to toScreenY(y)
        val (vx, vy) = t.viewPoint(x, y)
        return toScreenX(vx) to toScreenY(vy)
    }

    /** A screen point on the page, back through the page's turn: where a touch lands. */
    fun toPage(sx: Float, sy: Float): Pair<Float, Float> {
        val t = turn
        if (t == null || !t.isTurned) return toPageX(sx) to toPageY(sy)
        return t.pagePoint(toPageX(sx), toPageY(sy))
    }

    /** The page rectangle that covers a screen rectangle. */
    fun toPageRect(sx: Float, sy: Float, sw: Float, sh: Float): InkRect {
        val shown = InkRect(toPageX(sx), toPageY(sy), sw / scale, sh / scale)
        return if (turned) turn!!.toPage.mapRect(shown) else shown
    }

    /** The screen rectangle that covers a page rectangle. */
    fun toScreenRect(r: InkRect): InkRect = pageToScreen.mapRect(r)

    /**
     * Where a view showing page rectangle [r] goes on a turned page (PAG-28): its own size on screen,
     * centered where the rectangle's center is, and the clockwise turn (0, 90, 180, 270) to give it.
     * [toScreenRect] would give the turned box, whose sides are swapped at a quarter turn.
     */
    fun toScreenFrame(r: InkRect): Pair<InkRect, Int> {
        val (cx, cy) = toScreen(r.x + r.width / 2f, r.y + r.height / 2f)
        val w = r.width * scale
        val h = r.height * scale
        return InkRect(cx - w / 2f, cy - h / 2f, w, h) to (if (turned) turn!!.rotation else 0)
    }

    val pageToScreen: Affine get() {
        val view = Affine(a = scale, d = scale, tx = offsetX, ty = offsetY)
        return if (turned) view.after(turn!!.toView) else view
    }

    fun pan(dx: Float, dy: Float) = copy(offsetX = offsetX + dx, offsetY = offsetY + dy)

    /** Zooms by [factor] around the view point ([fx], [fy]), kept within [minScale]..[maxScale]. */
    fun zoom(factor: Float, fx: Float, fy: Float, minScale: Float, maxScale: Float): ViewTransform {
        val newScale = (scale * factor).coerceIn(minScale, maxScale)
        val f = newScale / scale
        return copy(scale = newScale, offsetX = fx - (fx - offsetX) * f, offsetY = fy - (fy - offsetY) * f)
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
        return copy(offsetX = x, offsetY = y)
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
