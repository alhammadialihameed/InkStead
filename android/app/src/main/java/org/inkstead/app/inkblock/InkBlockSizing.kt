// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.inkblock

/**
 * Size rules for a handwriting block (MD-18): it starts 200 pt tall, grows downward when the pen
 * writes near the bottom edge, and the handle at the bottom resizes it (never below the ink).
 */
object InkBlockSizing {
    const val DEFAULT_HEIGHT = 200f

    /** The width of a new block in pt; it scales to the note's column. */
    const val DEFAULT_WIDTH = 600f
    const val MIN_HEIGHT = 80f

    /** Writing within this distance of the bottom edge grows the block. */
    const val GROW_EDGE = 40f
    const val GROW_STEP = 160f

    /** The SVG is written this long after the last stroke. */
    const val SAVE_DELAY_MS = 1000L

    /** The new height after a stroke whose lowest point is [inkBottom]; the same when no growth is needed. */
    fun afterStroke(height: Float, inkBottom: Float): Float =
        if (inkBottom > height - GROW_EDGE) maxOf(height + GROW_STEP, inkBottom + GROW_EDGE) else height

    /** The height while the handle is dragged by [dy]; it never cuts off ink below [inkBottom]. */
    fun resized(height: Float, dy: Float, inkBottom: Float): Float =
        maxOf(height + dy, MIN_HEIGHT, inkBottom + 8f)

    /** A block scales to a narrower column and keeps its aspect ratio (MD-18 edge case). */
    fun displayScale(blockWidth: Float, columnWidth: Float): Float =
        if (blockWidth <= 0f) 1f else minOf(1f, columnWidth / blockWidth)
}
