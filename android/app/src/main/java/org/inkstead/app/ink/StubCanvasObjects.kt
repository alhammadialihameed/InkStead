// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.ink.Json.bool
import org.inkstead.app.ink.Json.list
import org.inkstead.app.ink.Json.map
import org.inkstead.app.ink.Json.num
import org.inkstead.app.ink.Json.str

/**
 * Builds [CanvasObject]s from their `.inkj` JSON, the way the core reads them (PAG-19), for the
 * stub core and for tests. Unknown types are kept as they are and come out as [ObjectKind.Unknown].
 */
object StubCanvasObjects {

    fun kindOf(type: String?): ObjectKind = when (type) {
        "text" -> ObjectKind.Text
        "table" -> ObjectKind.Table
        "image" -> ObjectKind.Image
        "sticker" -> ObjectKind.Sticker
        "link" -> ObjectKind.Link
        "linkcard" -> ObjectKind.LinkCard
        "frame" -> ObjectKind.Frame
        "connector" -> ObjectKind.Connector
        "checkbox" -> ObjectKind.Checkbox
        else -> ObjectKind.Unknown
    }

    fun typeOf(kind: ObjectKind): String = when (kind) {
        ObjectKind.Text -> "text"
        ObjectKind.Table -> "table"
        ObjectKind.Image -> "image"
        ObjectKind.Sticker -> "sticker"
        ObjectKind.Link -> "link"
        ObjectKind.LinkCard -> "linkcard"
        ObjectKind.Frame -> "frame"
        ObjectKind.Connector -> "connector"
        ObjectKind.Checkbox -> "checkbox"
        ObjectKind.Unknown -> "unknown"
    }

    /** Reads the base fields; a table's size comes from its rows and columns. */
    fun fromMap(m: Map<String, Any?>, path: FloatArray = FloatArray(0)): CanvasObject {
        val kind = kindOf(m.str("type"))
        var w = m.num("w") ?: 0f
        var h = m.num("h") ?: -1f
        if (kind == ObjectKind.Table) {
            w = m.list("cols")?.sumOf { ((it as? Map<*, *>)?.get("w") as? Number)?.toDouble() ?: 0.0 }?.toFloat() ?: w
            h = m.list("rows")?.sumOf { ((it as? Map<*, *>)?.get("h") as? Number)?.toDouble() ?: 0.0 }?.toFloat() ?: h
        }
        val rect = m.list("rect")
        val x = m.num("x") ?: (rect?.getOrNull(0) as? Number)?.toFloat() ?: 0f
        val y = m.num("y") ?: (rect?.getOrNull(1) as? Number)?.toFloat() ?: 0f
        if (rect != null && m["w"] == null) {
            w = (rect.getOrNull(2) as? Number)?.toFloat() ?: w
            h = (rect.getOrNull(3) as? Number)?.toFloat() ?: h
        }
        return CanvasObject(
            id = m.str("id") ?: "",
            kind = kind,
            layer = m.str("layer") ?: "",
            z = m.str("z") ?: "",
            x = x,
            y = y,
            w = w,
            h = h,
            rot = m.num("rot") ?: 0f,
            locked = m.bool("locked") ?: false,
            group = m.str("group"),
            link = m.str("link") ?: m.str("target").takeIf { kind == ObjectKind.Link },
            json = Json.write(m),
            path = path,
        )
    }

    fun fromJson(json: String, path: FloatArray = FloatArray(0)): CanvasObject = fromMap(Json.obj(json), path)

    /** The same object under a new id (duplicate, paste). */
    fun withId(o: CanvasObject, id: String): CanvasObject {
        val m = LinkedHashMap(Json.obj(o.json))
        m["id"] = id
        return fromMap(m, o.path)
    }

    /** Applies a merge patch and reads the result back. */
    fun patched(o: CanvasObject, patch: String): CanvasObject {
        @Suppress("UNCHECKED_CAST")
        val merged = Json.mergePatch(Json.obj(o.json), Json.parse(patch)) as Map<String, Any?>
        return fromMap(merged, o.path)
    }

    /** The text of a text box, a table cell or a checkbox label kept as Markdown. */
    fun text(o: CanvasObject, cell: String?): String {
        val m = Json.obj(o.json)
        return if (cell != null) m.map("cells")?.map(cell)?.str("md") ?: "" else m.str("md") ?: m.str("label") ?: ""
    }

    /** Anchor points of PAG-21: side midpoints and corners, in page pt. */
    fun anchors(o: CanvasObject): List<Anchor> {
        val b = o.bounds
        val cx = b.x + b.width / 2
        val cy = b.y + b.height / 2
        return listOf(
            Anchor("top", cx, b.y), Anchor("right", b.right, cy), Anchor("bottom", cx, b.bottom), Anchor("left", b.x, cy),
            Anchor("topLeft", b.x, b.y), Anchor("topRight", b.right, b.y), Anchor("bottomRight", b.right, b.bottom), Anchor("bottomLeft", b.x, b.bottom),
        )
    }
}
