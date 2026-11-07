// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.canvas.Overlay
import org.inkstead.app.canvas.OverlayItem

/** Search marks are yellow with a darker edge, as on the other platforms. */
private const val MARK_FILL = 0x59FFD60A
private const val MARK_EDGE = 0xCCE0B800.toInt()

/** The find bar's current match: a darker yellow ringed in the accent (flow 5, Main). */
private const val CURRENT_FILL = 0x99FFD84D.toInt()
private const val CURRENT_EDGE = 0xFF00687A.toInt()

/** The matched words of the last handwriting hit on [pageId], as boxes over the ink. */
fun searchMarksOverlay(pageId: String): Overlay {
    val boxes = SearchMarks.on(pageId)
    if (boxes.isEmpty()) return Overlay.Empty
    val current = SearchMarks.current
    return Overlay(
        boxes.map { b ->
            val on = b == current
            val pad = if (on) 3f else 2f
            val x0 = b.x - pad
            val y0 = b.y - pad
            val x1 = b.x + b.width + pad
            val y1 = b.y + b.height + pad
            OverlayItem.Line(
                floatArrayOf(x0, y0, x1, y0, x1, y1, x0, y1),
                if (on) CURRENT_EDGE else MARK_EDGE,
                widthPx = if (on) 2.5f else 1.5f,
                closed = true,
                fillArgb = if (on) CURRENT_FILL else MARK_FILL,
            )
        },
    )
}
