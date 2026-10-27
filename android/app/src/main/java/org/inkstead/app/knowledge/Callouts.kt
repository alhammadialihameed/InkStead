// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.knowledge

/**
 * Callout types (MD-16): Obsidian's built-in types with their aliases, and how a type name from
 * the text finds its type. The core sends the same list plus the library's custom types; this
 * copy is the fallback and the stub's list.
 */
object Callouts {
    val defaults: List<CalloutType> = listOf(
        CalloutType("note", emptyList(), "edit", "8, 109, 221"),
        CalloutType("abstract", listOf("summary", "tldr"), "assignment", "0, 191, 188"),
        CalloutType("info", emptyList(), "info", "8, 109, 221"),
        CalloutType("todo", emptyList(), "check_circle", "8, 109, 221"),
        CalloutType("tip", listOf("hint", "important"), "local_fire_department", "0, 191, 188"),
        CalloutType("success", listOf("check", "done"), "check", "8, 185, 78"),
        CalloutType("question", listOf("help", "faq"), "help", "236, 117, 0"),
        CalloutType("warning", listOf("caution", "attention"), "warning", "236, 117, 0"),
        CalloutType("failure", listOf("fail", "missing"), "close", "233, 49, 71"),
        CalloutType("danger", listOf("error"), "bolt", "233, 49, 71"),
        CalloutType("bug", emptyList(), "bug_report", "233, 49, 71"),
        CalloutType("example", emptyList(), "list", "120, 82, 238"),
        CalloutType("quote", listOf("cite"), "format_quote", "158, 158, 158"),
    )

    /** Known color names for `[!note|yellow]` metadata (MD-16 step 4), as "r, g, b". */
    val namedColors: Map<String, String> = mapOf(
        "red" to "233, 49, 71",
        "orange" to "236, 117, 0",
        "yellow" to "224, 172, 0",
        "green" to "8, 185, 78",
        "cyan" to "0, 191, 188",
        "blue" to "8, 109, 221",
        "purple" to "120, 82, 238",
        "pink" to "213, 57, 132",
        "gray" to "158, 158, 158",
        "grey" to "158, 158, 158",
    )

    /**
     * The type for [name] (any case, alias or not). An unknown type shows as `note` (step 7);
     * [known] is false then, and the editor uses the type name as the title.
     */
    fun resolve(name: String, types: List<CalloutType> = defaults): Pair<CalloutType, Boolean> {
        val key = name.trim().lowercase()
        val found = types.firstOrNull { it.name.equals(key, ignoreCase = true) || it.aliases.any { a -> a.equals(key, ignoreCase = true) } }
            ?: defaults.firstOrNull { it.name == key || key in it.aliases }
        return if (found != null) found to true else (types.firstOrNull { it.name == "note" } ?: defaults.first()) to false
    }

    /** The title shown when the callout has none: the type name, capitalized as Obsidian does. */
    fun defaultTitle(name: String): String = name.trim().lowercase().replaceFirstChar { it.uppercase() }

    /** "#RRGGBB", "#RGB" or "r, g, b" as an ARGB int, or null. */
    fun parseColor(value: String): Int? {
        val v = value.trim()
        if (v.startsWith("#")) {
            val hex = v.substring(1)
            val full = if (hex.length == 3) hex.map { "$it$it" }.joinToString("") else hex
            return full.takeIf { it.length == 6 }?.toLongOrNull(16)?.let { (0xFF000000 or it).toInt() }
        }
        namedColors[v.lowercase()]?.let { return parseColor(it) }
        val parts = v.split(',').map { it.trim().toIntOrNull() ?: return null }
        if (parts.size != 3 || parts.any { it !in 0..255 }) return null
        return (0xFF shl 24) or (parts[0] shl 16) or (parts[1] shl 8) or parts[2]
    }
}
