// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * A sticky note on the page (PAG-26, docs/spec/tools/sticky-notes.md), read from the object's JSON. The
 * canvas API hands notes over as objects of an unknown kind; the core keeps their box (the open note
 * grown with its text, or the 20 mm square of a folded one), their text and their ink, which is page
 * ink anchored to the note and hidden by the core while it is folded.
 */
data class StickyNote(val id: String, val color: String, val folded: Boolean, val text: String) {

    /** The first line without Markdown markers: what a folded note shows and TalkBack reads. */
    val firstLine: String
        get() = text.lineSequence()
            .map { line ->
                var t = line.trim().trimStart('#').trim()
                for (marker in listOf("- [ ] ", "- [x] ", "- ", "* ")) if (t.startsWith(marker)) t = t.removePrefix(marker)
                t.replace("**", "").replace("`", "").trim()
            }
            .firstOrNull { it.isNotEmpty() }
            .orEmpty()

    companion object {
        /** The five paper colors (yellow, pink, blue, green, orange), the core's `objects::sticky::COLORS`. */
        val COLORS = listOf("#FFE9A8FF", "#FFD3DCFF", "#CFE6FFFF", "#D3F1D0FF", "#FFDDB8FF")
        /** 60 mm and 20 mm, in pt. */
        const val SIDE = 60f * 72f / 25.4f
        const val FOLDED = 20f * 72f / 25.4f
        /** The room between the note's edge and its text, and the text size (the core's). */
        const val PADDING = 8f
        const val TEXT_SIZE = 14f
        /** Notes are paper: their text is dark in light and dark mode. */
        const val INK = "#1A1A1AFF"

        fun of(o: CanvasObject): StickyNote? = if (o.kind != ObjectKind.Unknown) null else fromJson(o.id, o.json)

        fun fromJson(id: String, json: String): StickyNote? {
            val m = runCatching { Json.obj(json) }.getOrNull() ?: return null
            if (m["type"] != "sticky") return null
            val children = (m["children"] as? List<*>).orEmpty().filterIsInstance<Map<*, *>>()
            // The core keeps the text in a text child; the stub in `md`.
            val text = children.firstOrNull { it["type"] == "text" }?.get("md") as? String ?: m["md"] as? String
            return StickyNote(
                id = id,
                color = (m["color"] as? String)?.takeIf { it.length == 9 && it.startsWith("#") } ?: COLORS[0],
                folded = m["folded"] == true,
                text = text.orEmpty(),
            )
        }

        /** The JSON of a new note at ([x], [y]), its top left corner, holding [text] when it is not empty. */
        fun newJson(x: Float, y: Float, color: String, folded: Boolean, text: String = ""): String = Json.write(
            linkedMapOf(
                "type" to "sticky", "x" to x, "y" to y, "w" to SIDE, "h" to SIDE, "rot" to 0,
                "color" to (color.takeIf { it in COLORS } ?: COLORS[0]), "folded" to folded,
                "children" to if (text.isEmpty()) emptyList<Any>() else listOf(
                    // The core's text child, in the note's own coordinates (core objects/sticky.rs).
                    linkedMapOf("type" to "text", "x" to PADDING, "y" to PADDING, "w" to SIDE - 2 * PADDING, "md" to text),
                ),
            ),
        )

        /** The box the note shows: the 20 mm square of a folded note at its top left corner, or the open note. */
        fun shownRect(o: CanvasObject, note: StickyNote): InkRect =
            if (note.folded) InkRect(o.x, o.y, FOLDED, FOLDED) else InkRect(o.x, o.y, o.w, maxOf(o.h, 1f))
    }
}
