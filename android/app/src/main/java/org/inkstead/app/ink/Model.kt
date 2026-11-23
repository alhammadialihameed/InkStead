// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/*
 * The app's own copy of the ink types in the core API (inkstead-ffi). The editor only uses these,
 * so that it compiles and runs with or without the generated bindings. NativeCore maps them to
 * and from the UniFFI types one to one. Units: points (1/72 inch) and radians.
 *
 * This package has no Android imports, so its logic is tested on the JVM.
 */

enum class PenTool {
    Ballpoint, Fountain, Pencil, Highlighter,

    /** M4 (PEN-28, PEN-22): older cores draw these as ballpoint. */
    Calligraphy, SoftPaint, Brush, Tape,

    /** M12 (PEN-34): the watercolor brush. */
    Watercolor,
}

/** One pen sample in page coordinates. [tMs] counts from the first sample of the stroke. */
data class InkPoint(
    val x: Float,
    val y: Float,
    val pressure: Float,
    val altitude: Float,
    val azimuth: Float,
    val tMs: Int,
)

/** [color] is "#RRGGBBAA". [width] is the base width in pt. */
data class StrokeStyle(val tool: PenTool, val color: String, val width: Float)

data class InkRect(val x: Float, val y: Float, val width: Float, val height: Float) {
    val right: Float get() = x + width
    val bottom: Float get() = y + height

    fun union(other: InkRect): InkRect {
        val l = minOf(x, other.x)
        val t = minOf(y, other.y)
        return InkRect(l, t, maxOf(right, other.right) - l, maxOf(bottom, other.bottom) - t)
    }

    fun contains(px: Float, py: Float): Boolean = px >= x && px <= right && py >= y && py <= bottom

    fun inset(d: Float): InkRect = InkRect(x + d, y + d, width - 2 * d, height - 2 * d)

    companion object {
        fun unionOf(rects: Iterable<InkRect>): InkRect? = rects.reduceOrNull { a, b -> a.union(b) }
    }
}

/**
 * A stroke as the renderer needs it. [outline] is a closed polygon `x0, y0, x1, y1, ...` in page
 * pt, already smoothed and shaped by the core.
 *
 * The fields after [opacity] came with M4 and have defaults, so M1 code keeps compiling: the
 * [layer] and fractional-index [z] the stroke sits at, the `.inkj` [shape] JSON of a recognized
 * or drawn shape, its [fillOutline] and [fillColor], the tape [pattern], and the [mirrorOf] and
 * [group] links.
 */
class StrokeView(
    val id: String,
    val style: StrokeStyle,
    val bbox: InkRect,
    val outline: FloatArray,
    val opacity: Float,
    val layer: String = "",
    val z: String = "",
    val shape: String? = null,
    val fillOutline: FloatArray = FloatArray(0),
    val fillColor: String? = null,
    val pattern: String? = null,
    val mirrorOf: String? = null,
    val group: String? = null,
) {
    override fun toString(): String = "StrokeView($id, $style, $bbox, ${outline.size / 2} vertices)"
}

/** A page in the notebook's Deleted pages (PAG-08), kept 30 days. */
data class DeletedPage(
    /** The page; its index is where it comes back when restored now. */
    val page: PageSummary,
    val deletedMs: Long,
    /** Whole days until it is removed for good; 0 when due. */
    val daysLeft: Int,
) {
    val id: String get() = page.id
    val number: Int get() = page.index + 1
}

data class PageSummary(
    val id: String,
    val index: Int,
    val template: String,
    val width: Float,
    val height: Float,
    val bookmarked: Boolean,
    val modifiedMs: Long,
    /** M4: "paper" or "whiteboard" (PAG-13). */
    val kind: String = "paper",
    /** M4: a locked page takes no edits (PAG-20). */
    val locked: Boolean = false,
    /** M4: the planner date of the page: `2027`, `2027-03`, `2027-W11` or `2027-03-15`. */
    val plannerDate: String? = null,
    /** M12: how the page is shown, clockwise: 0, 90, 180 or 270 (PAG-28). `width` and `height` stay the page's own size. */
    val rotation: Int = 0,
) {
    val isWhiteboard: Boolean get() = kind == "whiteboard"

    /** How the page is shown (PAG-28): its turned outline and the transforms to and from the screen. */
    val turn: PageTurn get() = PageTurn(rotation, width, height)
}

/**
 * How a turned page is shown (PAG-28), the core's `turn::PageTurn`. The page keeps its own coordinates;
 * the editor draws it through [toView] and sends every touch through [toPage] before the core sees it.
 */
data class PageTurn(val requested: Int, val pageWidth: Float, val pageHeight: Float) {
    /** 0, 90, 180 or 270. */
    val rotation: Int = Math.floorMod(Math.round(requested / 90f), 4) * 90
    val isTurned: Boolean get() = rotation != 0

    /** The outline as shown: width and height swap at 90 and 270. */
    val width: Float get() = if (rotation % 180 == 0) pageWidth else pageHeight
    val height: Float get() = if (rotation % 180 == 0) pageHeight else pageWidth

    /** From page coordinates to the turned page as shown, origin top left. */
    val toView: Affine get() = when (rotation) {
        90 -> Affine(0f, 1f, -1f, 0f, pageHeight, 0f)
        180 -> Affine(-1f, 0f, 0f, -1f, pageWidth, pageHeight)
        270 -> Affine(0f, -1f, 1f, 0f, 0f, pageWidth)
        else -> Affine(1f, 0f, 0f, 1f, 0f, 0f)
    }

    /** From the turned page as shown back to page coordinates: where a touch lands. */
    val toPage: Affine get() = when (rotation) {
        90 -> Affine(0f, -1f, 1f, 0f, 0f, pageHeight)
        180 -> Affine(-1f, 0f, 0f, -1f, pageWidth, pageHeight)
        270 -> Affine(0f, 1f, -1f, 0f, pageWidth, 0f)
        else -> Affine(1f, 0f, 0f, 1f, 0f, 0f)
    }

    fun viewPoint(x: Float, y: Float): Pair<Float, Float> = toView.let { m -> (m.a * x + m.c * y + m.tx) to (m.b * x + m.d * y + m.ty) }

    fun pagePoint(x: Float, y: Float): Pair<Float, Float> = toPage.let { m -> (m.a * x + m.c * y + m.tx) to (m.b * x + m.d * y + m.ty) }

    companion object {
        /** The rotation after [quarters] quarter turns, clockwise when positive. */
        fun turned(rotation: Int, quarters: Int): Int = Math.floorMod(rotation / 90 + quarters, 4) * 90
    }
}

data class PenPreset(val id: String, val name: String, val style: StrokeStyle)

/**
 * What to redraw after an edit, undo or redo: remove [removed] first, then add [added]. Objects
 * (M4) work the same way: an updated object comes back in [addedObjects] with its old id.
 */
data class PageChange(
    val added: List<StrokeView>,
    val removed: List<String>,
    val addedObjects: List<CanvasObject> = emptyList(),
    val removedObjects: List<String> = emptyList(),
) {
    val isEmpty: Boolean get() = added.isEmpty() && removed.isEmpty() && addedObjects.isEmpty() && removedObjects.isEmpty()

    companion object {
        val None = PageChange(emptyList(), emptyList())
    }
}

/** Notebooks in the library, for the All notes grid. */
data class NotebookInfo(val id: String, val title: String, val modifiedMs: Long)

/**
 * A 2D affine transform. A point maps to `(a*x + c*y + tx, b*x + d*y + ty)`, as in SVG and in the
 * `transform` field of `.inkj`.
 */
data class Affine(
    val a: Float = 1f,
    val b: Float = 0f,
    val c: Float = 0f,
    val d: Float = 1f,
    val tx: Float = 0f,
    val ty: Float = 0f,
) {
    fun mapX(x: Float, y: Float): Float = a * x + c * y + tx
    fun mapY(x: Float, y: Float): Float = b * x + d * y + ty

    /** This transform applied after [other]. */
    fun after(other: Affine): Affine = Affine(
        a = a * other.a + c * other.b,
        b = b * other.a + d * other.b,
        c = a * other.c + c * other.d,
        d = b * other.c + d * other.d,
        tx = a * other.tx + c * other.ty + tx,
        ty = b * other.tx + d * other.ty + ty,
    )

    fun mapRect(r: InkRect): InkRect {
        val xs = floatArrayOf(mapX(r.x, r.y), mapX(r.right, r.y), mapX(r.x, r.bottom), mapX(r.right, r.bottom))
        val ys = floatArrayOf(mapY(r.x, r.y), mapY(r.right, r.y), mapY(r.x, r.bottom), mapY(r.right, r.bottom))
        val l = xs.min()
        val t = ys.min()
        return InkRect(l, t, xs.max() - l, ys.max() - t)
    }

    val isIdentity: Boolean get() = this == Identity

    companion object {
        val Identity = Affine()

        fun translate(dx: Float, dy: Float) = Affine(tx = dx, ty = dy)

        /** Scales by [sx], [sy] around the fixed point ([px], [py]). */
        fun scale(sx: Float, sy: Float, px: Float, py: Float) =
            Affine(a = sx, d = sy, tx = px - sx * px, ty = py - sy * py)

        /** Rotates by [radians] (clockwise on screen, y points down) around ([px], [py]). */
        fun rotate(radians: Float, px: Float, py: Float): Affine {
            val cos = kotlin.math.cos(radians)
            val sin = kotlin.math.sin(radians)
            return Affine(a = cos, b = sin, c = -sin, d = cos, tx = px - cos * px + sin * py, ty = py - sin * px - cos * py)
        }
    }
}

/** Colors are stored as "#RRGGBBAA". These convert to and from Android's ARGB ints. */
object InkColor {
    fun toArgb(hex: String): Int {
        val h = hex.removePrefix("#")
        val v = when (h.length) {
            6 -> (h.toLong(16) shl 8) or 0xFF
            8 -> h.toLong(16)
            else -> 0x000000FFL
        }
        val rgb = (v ushr 8).toInt() and 0xFFFFFF
        val alpha = (v and 0xFF).toInt()
        return (alpha shl 24) or rgb
    }

    fun fromArgb(argb: Int): String {
        val rgb = argb and 0xFFFFFF
        val alpha = (argb ushr 24) and 0xFF
        return "#%06X%02X".format(rgb, alpha)
    }

    /** "#RRGGBB" or "#RRGGBBAA" to the stored form, uppercase with alpha. */
    fun normalize(hex: String): String = fromArgb(toArgb(hex))
}
