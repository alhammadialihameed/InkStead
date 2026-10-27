// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.ViewTransform

/**
 * The zoom window of PEN-26: a [frame] on the page, shown magnified in a writing area. Strokes in
 * the area land in the frame at page scale, because the area is just a second view of the page
 * with a fixed transform. When the pen nears the end of the area the frame moves on, and at the
 * end of a line it goes to the start of the next one.
 */
data class ZoomWindow(
    val frame: InkRect,
    val pageWidth: Float,
    val pageHeight: Float,
    val rtl: Boolean = false,
    val margin: Float = PenDefaults.mm(15f),
) {
    /** The page-to-area transform for an area of [areaW] by [areaH] pixels. */
    fun transform(areaW: Float, areaH: Float): ViewTransform {
        val scale = minOf(areaW / frame.width, areaH / frame.height)
        return ViewTransform(scale, -frame.x * scale, -frame.y * scale)
    }

    /**
     * True when a pen at page x [penX] has reached the trailing quarter of the frame (left quarter
     * in right-to-left writing), so the frame should advance after this stroke.
     */
    fun nearEnd(penX: Float): Boolean =
        if (rtl) penX < frame.x + frame.width * 0.25f else penX > frame.x + frame.width * 0.75f

    /** Moves on by half a frame; at the page edge it goes to the next line. */
    fun advance(): ZoomWindow {
        val step = frame.width * 0.5f
        return if (rtl) {
            if (frame.x - step < margin) newLine() else copy(frame = frame.copy(x = frame.x - step))
        } else {
            if (frame.right + step > pageWidth - margin) newLine() else copy(frame = frame.copy(x = frame.x + step))
        }
    }

    /** The start of the next line, one frame height down; stays on the last line at the bottom. */
    fun newLine(): ZoomWindow {
        val x = if (rtl) pageWidth - margin - frame.width else margin
        val y = minOf(frame.y + frame.height, pageHeight - frame.height)
        return copy(frame = frame.copy(x = x, y = y))
    }

    /** True when the frame sits on the last line of the page (the app then offers a new page). */
    val onLastLine: Boolean get() = frame.bottom >= pageHeight - 0.5f

    fun moveTo(x: Float, y: Float): ZoomWindow = copy(
        frame = frame.copy(x = x.coerceIn(0f, pageWidth - frame.width), y = y.coerceIn(0f, pageHeight - frame.height)),
    )

    /** Resizes from the corner, keeping the area's aspect ratio. */
    fun resize(width: Float, aspect: Float): ZoomWindow {
        val w = width.coerceIn(PenDefaults.mm(20f), pageWidth)
        return copy(frame = frame.copy(width = w, height = w / aspect))
    }

    companion object {
        /**
         * A frame for an area of [areaW] by [areaH] pixels at [magnification] times the page view
         * scale [viewScale], starting at the top margin.
         */
        fun start(pageWidth: Float, pageHeight: Float, areaW: Float, areaH: Float, viewScale: Float, magnification: Float, rtl: Boolean): ZoomWindow {
            val scale = viewScale * magnification
            val w = (areaW / scale).coerceAtMost(pageWidth)
            val h = (areaH / scale).coerceAtMost(pageHeight)
            val margin = PenDefaults.mm(15f)
            val x = if (rtl) pageWidth - margin - w else margin
            return ZoomWindow(InkRect(x.coerceAtLeast(0f), margin, w, h), pageWidth, pageHeight, rtl)
        }
    }
}
