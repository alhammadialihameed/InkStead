// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.Json.bool
import org.inkstead.app.ink.Json.list
import org.inkstead.app.ink.Json.map
import org.inkstead.app.ink.Json.num
import org.inkstead.app.ink.Json.str
import kotlin.math.cos
import kotlin.math.sin

/**
 * A table object's grid (PAG-16): rows and columns by id, in page pt. In a right-to-left table
 * the first column is on the right. Rotation is handled by mapping points into the table's own
 * axes first.
 */
class TableLayout private constructor(
    val x: Float,
    val y: Float,
    val rot: Float,
    val cols: List<Pair<String, Float>>,
    val rows: List<Row>,
    val cells: Map<String, Cell>,
    val rtl: Boolean,
    val headerRow: Boolean,
    /** all, horizontal or none. */
    val borders: String,
    val banded: Boolean,
) {
    data class Row(val id: String, val h: Float, val header: Boolean)
    data class Cell(val md: String, val bg: String?)

    val width: Float get() = cols.sumOf { it.second.toDouble() }.toFloat()
    val height: Float get() = rows.sumOf { it.h.toDouble() }.toFloat()

    /** The cell key "row:col" as the `.inkj` writes it. */
    fun key(row: Int, col: Int): String = "${rows[row].id}:${cols[col].first}"

    /** A cell's rectangle in the table's own axes (origin at the table's top left, unrotated). */
    fun localRect(row: Int, col: Int): InkRect {
        val top = rows.take(row).sumOf { it.h.toDouble() }.toFloat()
        val before = cols.take(col).sumOf { it.second.toDouble() }.toFloat()
        val w = cols[col].second
        val left = if (rtl) width - before - w else before
        return InkRect(left, top, w, rows[row].h)
    }

    /** A cell's rectangle on the page when the table is not rotated (the usual case). */
    fun cellRect(row: Int, col: Int): InkRect = localRect(row, col).let { InkRect(x + it.x, y + it.y, it.width, it.height) }

    /** The cell under a page point, as (row, col), or null outside the table. */
    fun cellAt(px: Float, py: Float): Pair<Int, Int>? {
        val a = -rot * Math.PI.toFloat() / 180f
        val dx = px - x
        val dy = py - y
        val lx = dx * cos(a) - dy * sin(a)
        val ly = dx * sin(a) + dy * cos(a)
        if (lx < 0f || ly < 0f || lx > width || ly > height) return null
        var top = 0f
        val row = rows.indexOfFirst { r -> (ly < top + r.h).also { top += r.h } }.takeIf { it >= 0 } ?: return null
        for (c in cols.indices) {
            if (localRect(row, c).contains(lx, ly)) return row to c
        }
        return null
    }

    /** Tab moves to the next cell, Shift+Tab back; null past the last cell (Enter there adds a row). */
    fun next(row: Int, col: Int, back: Boolean): Pair<Int, Int>? {
        val i = row * cols.size + col + if (back) -1 else 1
        if (i < 0 || i >= rows.size * cols.size) return null
        return i / cols.size to i % cols.size
    }

    fun text(row: Int, col: Int): String = cells[key(row, col)]?.md.orEmpty()

    /** The row and column of the cell `row:col`; null when the table has no such cell. */
    fun indexOf(cell: String?): Pair<Int, Int>? {
        val parts = cell?.split(':') ?: return null
        val r = rows.indexOfFirst { it.id == parts[0] }
        val c = cols.indexOfFirst { it.first == parts.getOrNull(1) }
        return if (r < 0 || c < 0) null else r to c
    }

    companion object {
        /**
         * The cell a row or column action leaves you in (Table T2, #173), before it is kept inside
         * the table: the new row or column, the moved one, or the same place after a delete. As on
         * the iPad.
         */
        fun cellAfter(op: String, row: Int, col: Int, to: Int = 0): Pair<Int, Int> = when (op) {
            "insertRow" -> row + 1 to col
            "insertCol" -> row to col + 1
            "moveRow" -> to to col
            "moveCol" -> row to to
            else -> row to col
        }

        fun of(o: CanvasObject): TableLayout = parse(Json.obj(o.json))

        fun parse(m: Map<String, Any?>): TableLayout {
            val cols = m.list("cols").orEmpty().mapNotNull { it as? Map<*, *> }.map { c ->
                (c["id"] as? String ?: "") to ((c["w"] as? Number)?.toFloat() ?: 120f)
            }
            val rows = m.list("rows").orEmpty().mapNotNull { it as? Map<*, *> }.map { r ->
                Row(r["id"] as? String ?: "", (r["h"] as? Number)?.toFloat() ?: 28f, r["header"] as? Boolean ?: false)
            }
            @Suppress("UNCHECKED_CAST")
            val cells = m.map("cells").orEmpty().mapValues { (_, v) ->
                val cm = v as? Map<String, Any?> ?: emptyMap()
                Cell(cm.str("md").orEmpty(), cm.str("bg"))
            }
            val style = m.map("style").orEmpty()
            return TableLayout(
                x = m.num("x") ?: 0f,
                y = m.num("y") ?: 0f,
                rot = m.num("rot") ?: 0f,
                cols = cols,
                rows = rows,
                cells = cells,
                rtl = style.str("dir") == "rtl",
                headerRow = style.bool("headerRow") ?: rows.firstOrNull()?.header ?: true,
                borders = style.str("borders") ?: "all",
                banded = style.bool("banded") ?: false,
            )
        }

        /** A new table object (PAG-16 step 1): [rows] by [cols], header row on, all borders. */
        fun newJson(x: Float, y: Float, rows: Int, cols: Int, rtl: Boolean, colWidth: Float = 96f, rowHeight: Float = 28f): String {
            val r = rows.coerceIn(1, 20)
            val c = cols.coerceIn(1, 10)
            val rowList = (1..r).map { linkedMapOf("id" to "r$it", "h" to rowHeight, "header" to (it == 1)) }
            val colList = (1..c).map { linkedMapOf("id" to "c$it", "w" to colWidth) }
            return Json.write(
                linkedMapOf(
                    "type" to "table", "x" to x, "y" to y, "rot" to 0,
                    "cols" to colList, "rows" to rowList, "cells" to linkedMapOf<String, Any?>(),
                    "style" to linkedMapOf("headerRow" to true, "borders" to "all", "banded" to false, "dir" to if (rtl) "rtl" else "ltr"),
                ),
            )
        }
    }
}
