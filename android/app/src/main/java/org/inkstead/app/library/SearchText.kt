// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/** Search snippets: the core marks each match with U+0002 before and U+0003 after it. */
object Snippets {
    const val START = '\u0002'
    const val END = '\u0003'

    /** A piece of a snippet; [match] is true for the words the query found. */
    data class Part(val text: String, val match: Boolean)

    fun parts(snippet: String): List<Part> {
        val out = ArrayList<Part>()
        val current = StringBuilder()
        var inMatch = false
        for (c in snippet) {
            when (c) {
                START, END -> {
                    if (current.isNotEmpty()) out += Part(current.toString(), inMatch)
                    current.clear()
                    inMatch = c == START
                }
                else -> current.append(c)
            }
        }
        if (current.isNotEmpty()) out += Part(current.toString(), inMatch)
        return out
    }

    fun plain(snippet: String): String = snippet.filter { it != START && it != END }
}

/**
 * The filter chips below the search field write query syntax (ORG-10), so chips and typed text
 * are two views of the same query.
 */
object SearchSyntax {
    /** Values for `type:`, in chip order. */
    val kinds = listOf("note", "notebook", "file")

    /** Chips write `type:` (the spec's word, R10); `kind:` typed by hand is still read. */
    private val kindToken = Regex("(^|\\s)(?:type|kind):(\\S+)", RegexOption.IGNORE_CASE)

    fun kindOf(query: String): String? = kindToken.find(query)?.groupValues?.get(2)?.lowercase()

    /** Sets `type:<kind>` in [query], replacing another kind, or removes it when it is already set. */
    fun toggleKind(query: String, kind: String): String {
        val current = kindOf(query)
        val without = query.replace(kindToken, " ").replace(Regex("\\s+"), " ").trim()
        if (current == kind) return without
        return if (without.isEmpty()) "type:$kind " else "$without type:$kind "
    }

    /** The query for a tag, including nested tags: `tag:#a/b`. */
    fun tagQuery(tag: String): String = "tag:#" + tag.removePrefix("#")
}

/**
 * The rows of the quick switcher (ORG-11): the matches in the core's order, then "Create note"
 * last. Create is left out when the query is not a usable name or a note with exactly that name
 * (ignoring case) is already among the matches, so Enter on the first row opens a real note.
 */
object SwitcherRows {
    sealed interface Row {
        data class Open(val item: LibraryItem) : Row
        data class Create(val name: String) : Row
    }

    fun rows(query: String, matches: List<LibraryItem>): List<Row> {
        val out = ArrayList<Row>(matches.size + 1)
        matches.mapTo(out) { Row.Open(it) }
        val name = query.trim().takeIf { it.isNotEmpty() }?.let(LibraryPaths::cleanName) ?: return out
        val exists = matches.any { it.kind == ItemKind.Note && LibraryPaths.nfc(it.name).equals(name, ignoreCase = true) }
        if (!exists) out += Row.Create(name)
        return out
    }
}
