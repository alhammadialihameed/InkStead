// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.document

import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.roundToInt

/**
 * Which parts of a PDF page to render (DOC-14): the page is cut into tiles of [TILE_PX] pixels
 * at a scale level, and only tiles that cross the visible area are asked for. Scale levels are
 * powers of √2 so zooming does not re-render on every small step, and a level is never sharper
 * than the screen needs.
 */
object TileGrid {
    const val TILE_PX = 512

    /** Highest pixels per point: 800 % zoom on a 2.5x screen is about 20 (DOC-01 zoom range). */
    const val MAX_SCALE = 20f

    data class Tile(val page: Int, val level: Int, val col: Int, val row: Int) {
        /** Pixels per point of this tile. */
        val scale: Float get() = scaleOf(level)

        /** The tile's area on the page, in points (the last row and column may stick out). */
        val rect: DocRect
            get() {
                val side = TILE_PX / scale
                return DocRect(col * side, row * side, side, side)
            }
    }

    fun scaleOf(level: Int): Float = 2f.pow(level / 2f)

    /** The smallest level whose scale is at least [pixelsPerPoint]. */
    fun levelFor(pixelsPerPoint: Float): Int {
        val s = pixelsPerPoint.coerceIn(0.05f, MAX_SCALE)
        return ceil(ln(s.toDouble()) / ln(2.0) * 2 - 1e-6).toInt()
    }

    /**
     * Tiles at [level] that cross [visible] (in page points) on a page of [pageWidth] by
     * [pageHeight] points, row by row from the top.
     */
    fun visibleTiles(page: Int, level: Int, pageWidth: Float, pageHeight: Float, visible: DocRect): List<Tile> {
        val side = TILE_PX / scaleOf(level)
        val left = maxOf(0f, visible.x)
        val top = maxOf(0f, visible.y)
        val right = minOf(pageWidth, visible.right)
        val bottom = minOf(pageHeight, visible.bottom)
        if (right <= left || bottom <= top) return emptyList()
        val c0 = floor(left / side).toInt()
        val c1 = ceil(right / side).toInt() - 1
        val r0 = floor(top / side).toInt()
        val r1 = ceil(bottom / side).toInt() - 1
        val out = ArrayList<Tile>((c1 - c0 + 1) * (r1 - r0 + 1))
        for (r in r0..r1) for (c in c0..c1) out += Tile(page, level, c, r)
        return out
    }

    /** The part of a tile that lies on the page, in points; render exactly this. */
    fun clipped(tile: Tile, pageWidth: Float, pageHeight: Float): DocRect {
        val r = tile.rect
        return DocRect(r.x, r.y, minOf(r.width, pageWidth - r.x), minOf(r.height, pageHeight - r.y))
    }

    /** A scale for a whole-page preview of about [targetPx] pixels on the long side. */
    fun previewScale(pageWidth: Float, pageHeight: Float, targetPx: Int): Float =
        (targetPx / maxOf(pageWidth, pageHeight, 1f)).coerceIn(0.05f, 4f)

    /** Bytes a tile takes as an ARGB bitmap. */
    fun tileBytes(widthPx: Int, heightPx: Int): Long = widthPx.toLong() * heightPx * 4

    /**
     * The tile cache budget (DOC-14): a quarter of the memory available, at most 512 MB and at
     * least 32 MB.
     */
    fun cacheBudget(availableBytes: Long): Long =
        (availableBytes / 4).coerceIn(32L shl 20, 512L shl 20)

    /** Pixel size of a rendered area. */
    fun pixels(points: Float, scale: Float): Int = maxOf(1, (points * scale).roundToInt())
}

/**
 * A least-recently-used cache with a byte budget. Not thread-safe by itself; the tile loader
 * guards it.
 */
class SizedLru<K, V>(private var budget: Long, private val sizeOf: (V) -> Long) {
    private val map = LinkedHashMap<K, V>(64, 0.75f, true)
    var size: Long = 0
        private set

    operator fun get(key: K): V? = map[key]

    fun containsKey(key: K): Boolean = map.containsKey(key)

    fun put(key: K, value: V) {
        map.put(key, value)?.let { size -= sizeOf(it) }
        size += sizeOf(value)
        trim()
    }

    fun remove(key: K): V? = map.remove(key)?.also { size -= sizeOf(it) }

    /** Halves the budget, for a low-memory warning (DOC-14). */
    fun shrink() {
        budget = maxOf(1L, budget / 2)
        trim()
    }

    fun clear() {
        map.clear()
        size = 0
    }

    fun keys(): Set<K> = map.keys.toSet()

    private fun trim() {
        val it = map.entries.iterator()
        while (size > budget && it.hasNext()) {
            val e = it.next()
            size -= sizeOf(e.value)
            it.remove()
        }
    }
}
