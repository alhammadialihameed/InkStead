// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * A family the library keeps from the font catalog (UI-27, "Fonts in this library"): [notes] is how
 * many notes use it ("Used in 3 notes"; a notebook counts once).
 */
data class KeptFont(
    val id: String,
    val name: String,
    val size: Long,
    val files: List<KeptFontFile>,
    val used: Boolean,
    val notes: Int = if (used) 1 else 0,
)

/**
 * A family in the signed catalog of open fonts (UI-27, "More fonts"). [id] is also the `font` style
 * value of text that uses it; [group] is `serif`, `sans`, `handwriting`, `display`, `mono`,
 * `arabic` or `cjk`; [kept]: in this library, so it can be picked offline.
 */
data class CatalogFont(
    val id: String,
    val name: String,
    val group: String,
    val license: String,
    val scripts: List<String>,
    val size: Long,
    val kept: Boolean,
)

/** One file of a kept family: its style (`regular`, `bold`, `italic`, `bold-italic`) and path. */
data class KeptFontFile(val style: String, val path: String)

/**
 * The library's kept fonts for this app run (UI-27). Text boxes, sticky notes and Markdown notes name a kept
 * font by its catalog id in their `font` style; this maps the id to its file, and the painter makes the
 * typeface from it once ([typeface]).
 */
object CatalogFonts {
    private val kept = java.util.concurrent.ConcurrentHashMap<String, KeptFont>()
    private val typefaces = java.util.concurrent.ConcurrentHashMap<String, Any>()

    /** Keeps the library's families; returns the ids that are new. */
    fun keep(fonts: List<KeptFont>): List<String> = fonts.filter { it.files.isNotEmpty() }.mapNotNull { f ->
        val isNew = kept.put(f.id, f) == null
        if (isNew) f.id else null
    }

    fun isKept(id: String): Boolean = kept.containsKey(id)

    /** The family name of a kept font (the font button shows it), or null. */
    fun nameOf(id: String): String? = kept[id]?.name

    /** The file for [id] in [bold] or regular; bold falls back to the regular file. Null when not kept. */
    fun fileFor(id: String, bold: Boolean = false): String? {
        val files = kept[id]?.files ?: return null
        val pick = if (bold) files.firstOrNull { it.style == "bold" } else null
        return (pick ?: files.firstOrNull { it.style == "regular" } ?: files.first()).path
    }

    /** The typeface of a kept family, made once from its file by [make]; null when not kept or unreadable. */
    @Suppress("UNCHECKED_CAST")
    fun <T : Any> typeface(id: String, make: (String) -> T?): T? {
        typefaces[id]?.let { return it as T }
        val path = fileFor(id) ?: return null
        val t = runCatching { make(path) }.getOrNull() ?: return null
        typefaces[id] = t
        return t
    }
}
