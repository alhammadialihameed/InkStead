// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.ViewTransform
import kotlin.math.ceil
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/** Where inserted images go (PAG-17 step 2), and how big they are stored. */
object ImageLayout {
    /** Long side limit for "optimized" quality. */
    const val MAX_SIDE = 4096

    /** The pixel size to store at: the long side at most [MAX_SIDE], unless [original]. */
    fun storedSize(w: Int, h: Int, original: Boolean): Pair<Int, Int> {
        if (original || max(w, h) <= MAX_SIDE) return w to h
        val k = MAX_SIDE.toFloat() / max(w, h)
        return max(1, (w * k).toInt()) to max(1, (h * k).toInt())
    }

    /**
     * Page rectangles for images of the given pixel sizes: one image fits the visible width (at
     * most 80 % of the page width), several go in a grid with a small gap, centred in [view].
     */
    fun place(sizes: List<Pair<Int, Int>>, view: InkRect, pageWidth: Float, gap: Float = 8f): List<InkRect> {
        if (sizes.isEmpty()) return emptyList()
        val maxW = min(view.width * 0.9f, pageWidth * 0.8f)
        if (sizes.size == 1) {
            val (w, h) = sizes[0]
            val scale = min(maxW / w, view.height * 0.9f / h).coerceAtMost(1f).let { if (it <= 0f) 1f else it }
            val rw = w * scale
            val rh = h * scale
            return listOf(InkRect(view.x + (view.width - rw) / 2, view.y + (view.height - rh) / 2, rw, rh))
        }
        val cols = ceil(sqrt(sizes.size.toDouble())).toInt()
        val rows = ceil(sizes.size / cols.toDouble()).toInt()
        val cellW = (maxW - gap * (cols - 1)) / cols
        val cellH = cellW * 0.75f
        val totalH = rows * cellH + (rows - 1) * gap
        val left = view.x + (view.width - maxW) / 2
        val top = view.y + max(0f, (view.height - totalH) / 2)
        return sizes.mapIndexed { i, (w, h) ->
            val scale = min(cellW / w, cellH / h)
            val rw = w * scale
            val rh = h * scale
            val cx = left + (i % cols) * (cellW + gap)
            val cy = top + (i / cols) * (cellH + gap)
            InkRect(cx + (cellW - rw) / 2, cy + (cellH - rh) / 2, rw, rh)
        }
    }

    /** Keeps at least [keep] (1 cm) of an object on a fixed page (PAG-19). */
    fun keepOnPage(r: InkRect, pageW: Float, pageH: Float, keep: Float): InkRect {
        val x = r.x.coerceIn(keep - r.width, pageW - keep)
        val y = r.y.coerceIn(keep - r.height, pageH - keep)
        return r.copy(x = x, y = y)
    }
}

/**
 * A drawn check mark over a checkbox object (LRN-01 step 10): a short stroke down to the right,
 * then a longer one up to the right, mostly inside the box.
 */
object CheckMark {
    fun isCheck(points: List<InkPoint>, box: InkRect): Boolean {
        if (points.size < 3) return false
        val grown = box.inset(-box.width * 0.5f)
        if (points.count { grown.contains(it.x, it.y) } < points.size * 0.8f) return false
        // The lowest point splits the two arms (screen y grows downwards).
        val low = points.indices.maxByOrNull { points[it].y } ?: return false
        if (low == 0 || low == points.lastIndex) return false
        val a = points.first()
        val m = points[low]
        val b = points.last()
        val down = m.y - a.y
        val up = m.y - b.y
        val firstArm = hypot(m.x - a.x, m.y - a.y)
        val secondArm = hypot(b.x - m.x, b.y - m.y)
        return m.x >= a.x - 2f && b.x > m.x && down > 0f && up > down * 0.8f && secondArm > firstArm
    }
}

/** View helpers for whiteboards (PAG-13): fit content, zoom limits and the minimap. */
object WhiteboardMath {
    /** 5 % to 1,000 % of paper size, as pixels per pt for a screen of [density] (px per dp). */
    fun scaleLimits(density: Float): ClosedFloatingPointRange<Float> {
        val oneToOne = density * 160f / 72f
        return oneToOne * 0.05f..oneToOne * 10f
    }

    /** The transform that shows all of [content] in the view with a margin; a default for empty boards. */
    fun fitContent(content: InkRect?, viewW: Float, viewH: Float, margin: Float, density: Float): ViewTransform {
        val limits = scaleLimits(density)
        if (content == null || content.width <= 0f && content.height <= 0f) {
            val s = density * 160f / 72f
            return ViewTransform(s, viewW / 2, viewH / 2)
        }
        val s = min((viewW - 2 * margin) / max(content.width, 1f), (viewH - 2 * margin) / max(content.height, 1f)).coerceIn(limits)
        return ViewTransform(s, viewW / 2 - (content.x + content.width / 2) * s, viewH / 2 - (content.y + content.height / 2) * s)
    }

    /** Keeps content within the core's ±500,000 pt range (FFI points are f32). */
    const val EXTENT = 500_000f

    /** Dot spacing that stays readable at any zoom: 20 pt, doubled until it is at least 12 px. */
    fun dotSpacing(scale: Float): Float {
        var step = 20f
        while (step * scale < 12f) step *= 2f
        while (step * scale > 96f && step > 2.5f) step /= 2f
        return step
    }
}

/**
 * The minimap of a whiteboard (PAG-13 step 4): the content and the visible part, scaled into a
 * box of [w] by [h] pixels.
 */
class MinimapGeometry(content: InkRect, val view: InkRect, val w: Float, val h: Float) {
    /** The area the minimap covers: content and view together, with a little air. */
    val world: InkRect = content.union(view).let { u -> u.inset(-max(u.width, u.height) * 0.05f) }
    val scale: Float = min(w / max(world.width, 1f), h / max(world.height, 1f))
    private val ox = (w - world.width * scale) / 2
    private val oy = (h - world.height * scale) / 2

    fun toMap(x: Float, y: Float): Pair<Float, Float> = (ox + (x - world.x) * scale) to (oy + (y - world.y) * scale)

    fun toWorld(mx: Float, my: Float): Pair<Float, Float> = (world.x + (mx - ox) / scale) to (world.y + (my - oy) / scale)

    /** The view rectangle in minimap pixels. */
    val viewRect: InkRect
        get() {
            val (x, y) = toMap(view.x, view.y)
            return InkRect(x, y, view.width * scale, view.height * scale)
        }

    /** A transform that centres the page point under a minimap tap, keeping the zoom. */
    fun centreOn(mx: Float, my: Float, t: ViewTransform, viewW: Float, viewH: Float): ViewTransform {
        val (x, y) = toWorld(mx, my)
        return ViewTransform(t.scale, viewW / 2 - x * t.scale, viewH / 2 - y * t.scale)
    }
}
