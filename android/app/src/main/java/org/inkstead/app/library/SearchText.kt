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

    /** Palette names for `color:`, matching folder/item colors in core. */
    val colors = listOf("red", "orange", "yellow", "green", "blue", "purple", "gray")

    /** Preset values for `date:`. */
    const val DATE_LAST_7_DAYS = "last7d"
    const val DATE_CREATED_30_DAYS = "created30d"

    /** Chips write `type:` (the spec's word, R10); `kind:` typed by hand is still read. */
    private val kindToken = Regex("(^|\\s)(?:type|kind):(\\S+)", RegexOption.IGNORE_CASE)
    private val inTitleToken = Regex("(^|\\s)in:title\\b", RegexOption.IGNORE_CASE)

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

    private fun token(key: String) = Regex("(^|\\s)$key:(\"[^\"]*\"|\\S+)", RegexOption.IGNORE_CASE)

    /** The value of `key:` in [query] (quotes taken off), or null. */
    fun valueOf(query: String, key: String): String? = token(key).find(query)?.groupValues?.get(2)?.trim('"')?.takeIf { it.isNotEmpty() }

    /** [query] with `key:value` set (replacing an earlier one), or taken out for a null [value]. */
    fun withValue(query: String, key: String, value: String?): String {
        val without = query.replace(token(key), " ").replace(Regex("\\s+"), " ").trim()
        if (value.isNullOrEmpty()) return without
        val v = if (value.any { it.isWhitespace() }) "\"$value\"" else value
        return if (without.isEmpty()) "$key:$v " else "$without $key:$v "
    }

    /** The folder filter, `path:Biology/Cells`. */
    fun folderOf(query: String): String? = valueOf(query, "path")?.trim('/')

    fun withFolder(query: String, folder: String?): String = withValue(query, "path", folder)

    /** The tag filter, `tag:#topic`, without the `#`. */
    fun tagOf(query: String): String? = valueOf(query, "tag")?.removePrefix("#")

    fun withTag(query: String, tag: String?): String = withValue(query, "tag", tag?.let { "#" + it.removePrefix("#") })

    /** The date filter, `date:last7d`, `date:created30d`, or `date:YYYY-MM-DD..YYYY-MM-DD`. */
    fun dateOf(query: String): String? = valueOf(query, "date")?.lowercase()

    fun withDate(query: String, date: String?): String = withValue(query, "date", date?.lowercase())

    /** The color filter, `color:blue`. */
    fun colorOf(query: String): String? = valueOf(query, "color")?.lowercase()?.takeIf { it in colors }

    fun withColor(query: String, color: String?): String = withValue(query, "color", color?.lowercase())

    /** True when `in:title` is set (Titles only filter, flow 5). */
    fun titlesOnly(query: String): Boolean = inTitleToken.containsMatchIn(query)

    fun withTitlesOnly(query: String, on: Boolean): String {
        val without = query.replace(inTitleToken, " ").replace(Regex("\\s+"), " ").trim()
        if (!on) return without
        return if (without.isEmpty()) "in:title " else "$without in:title "
    }

    /** Removes client-side filters (`date:`, `color:`, `in:title`) before querying core FTS5. */
    fun coreQuery(query: String): String =
        withTitlesOnly(withColor(withDate(query, null), null), false).trim()

    /** True when any client-side filter (`date:`, `color:`, `in:title`) is set. */
    fun hasClientFilters(query: String): Boolean =
        dateOf(query) != null || colorOf(query) != null || titlesOnly(query)

    /** [query] with kind, folder, tag, date, color, and title filters taken out (the words stay). */
    fun withoutFilters(query: String): String {
        val withoutKind = kindOf(query)?.let { toggleKind(query, it) } ?: query
        return coreQuery(withTag(withFolder(withoutKind, null), null))
    }
}

/** Parsed date filter for search results (flow 5 `5:search-filters`). */
sealed interface SearchDateFilter {
    /** Opened or modified in the last 7 days (`date:last7d`). */
    data object Last7Days : SearchDateFilter

    /** Created in the last 30 days (`date:created30d`). */
    data object Created30Days : SearchDateFilter

    /** Created between [fromDay] and [toDay] inclusive (`date:YYYY-MM-DD..YYYY-MM-DD`). */
    data class CustomRange(val fromDay: java.time.LocalDate, val toDay: java.time.LocalDate) : SearchDateFilter

    companion object {
        fun parse(raw: String?): SearchDateFilter? {
            if (raw.isNullOrBlank()) return null
            val v = raw.trim().lowercase()
            return when (v) {
                SearchSyntax.DATE_LAST_7_DAYS -> Last7Days
                SearchSyntax.DATE_CREATED_30_DAYS -> Created30Days
                else -> {
                    val parts = v.split("..")
                    if (parts.size != 2) return null
                    val from = runCatching { java.time.LocalDate.parse(parts[0].trim()) }.getOrNull() ?: return null
                    val to = runCatching { java.time.LocalDate.parse(parts[1].trim()) }.getOrNull() ?: return null
                    if (from.isAfter(to)) CustomRange(to, from) else CustomRange(from, to)
                }
            }
        }

        fun encodeCustom(from: String, to: String): String? {
            val a = runCatching { java.time.LocalDate.parse(from.trim()) }.getOrNull() ?: return null
            val b = runCatching { java.time.LocalDate.parse(to.trim()) }.getOrNull() ?: return null
            val (start, end) = if (a.isAfter(b)) b to a else a to b
            return "$start..$end"
        }
    }
}

/** Pure JVM post-filtering for Date, Color, and Titles search filters (flow 5). */
object SearchFilterMatcher {
    private const val DAY_MS = 24L * 60L * 60L * 1000L

    fun matches(
        path: String,
        title: String,
        isTitleHit: Boolean,
        item: LibraryItem?,
        folderColors: Map<String, String>,
        query: String,
        nowMs: Long = System.currentTimeMillis(),
        zone: java.time.ZoneId = java.time.ZoneId.systemDefault(),
    ): Boolean {
        if (SearchSyntax.titlesOnly(query)) {
            val words = SearchSyntax.withoutFilters(query).trim().lowercase().split(Regex("\\s+")).filter { it.isNotEmpty() }
            val titleMatch = isTitleHit || (words.isNotEmpty() && words.all { it in title.lowercase() }) || words.isEmpty()
            if (!titleMatch) return false
        }
        val color = SearchSyntax.colorOf(query)
        if (color != null) {
            val itemColor = item?.color?.lowercase() ?: folderColorOf(path, folderColors)
            if (itemColor != color) return false
        }
        val dateFilter = SearchDateFilter.parse(SearchSyntax.dateOf(query))
        if (dateFilter != null) {
            if (item == null) return false
            val matchesDate = when (dateFilter) {
                SearchDateFilter.Last7Days -> item.modifiedMs >= nowMs - 7L * DAY_MS
                SearchDateFilter.Created30Days -> item.createdMs >= nowMs - 30L * DAY_MS
                is SearchDateFilter.CustomRange -> {
                    val created = java.time.Instant.ofEpochMilli(item.createdMs).atZone(zone).toLocalDate()
                    !created.isBefore(dateFilter.fromDay) && !created.isAfter(dateFilter.toDay)
                }
            }
            if (!matchesDate) return false
        }
        return true
    }

    private fun folderColorOf(path: String, folderColors: Map<String, String>): String? {
        var cur = LibraryPaths.parentOf(path)
        while (cur.isNotEmpty()) {
            folderColors[cur]?.let { return it.lowercase() }
            cur = LibraryPaths.parentOf(cur)
        }
        return null
    }
}

/** Pure helpers for converting between a search bar query and a [SavedSearch] smart folder. */
object SavedSearchHelper {
    fun fromQuery(name: String, fullQuery: String, id: String = ""): SavedSearch {
        val folder = SearchSyntax.folderOf(fullQuery)?.takeIf { it.isNotBlank() }
        val tag = SearchSyntax.tagOf(fullQuery)?.takeIf { it.isNotBlank() }
        val kind = SearchSyntax.kindOf(fullQuery)?.takeIf { it.isNotBlank() }
        // Preserve Date, Color, and Titles tokens inside SavedSearch.query for full #1075 compatibility.
        val withoutCore = SearchSyntax.withTag(
            SearchSyntax.withFolder(
                kind?.let { SearchSyntax.toggleKind(fullQuery, it) } ?: fullQuery,
                null,
            ),
            null,
        ).trim()
        return SavedSearch(
            id = id,
            name = name.trim(),
            query = withoutCore,
            folder = folder,
            tag = tag,
            kind = kind,
        )
    }

    /** Reconstructs the full search query string from a [SavedSearch]. */
    fun toQuery(search: SavedSearch): String {
        var out = search.query.trim()
        search.kind?.takeIf { it.isNotBlank() }?.let { out = SearchSyntax.toggleKind(out, it) }
        search.folder?.takeIf { it.isNotBlank() }?.let { out = SearchSyntax.withFolder(out, it) }
        search.tag?.takeIf { it.isNotBlank() }?.let { out = SearchSyntax.withTag(out, it) }
        return out.trim()
    }

    /** A short human-readable summary of a saved search's query and active filters. */
    fun summary(search: SavedSearch): String {
        val parts = buildList {
            search.query.trim().takeIf { it.isNotEmpty() }?.let { add(it) }
            search.tag?.trim()?.removePrefix("#")?.takeIf { it.isNotEmpty() }?.let { add("#$it") }
            search.folder?.trim('/')?.takeIf { it.isNotEmpty() }?.let { add(it) }
            search.kind?.trim()?.takeIf { it.isNotEmpty() }?.let { add("type:$it") }
        }
        return parts.joinToString(" · ")
    }
}

/** Executable commands offered directly in the Quick switcher (flow 5 `5:quick-switcher-commands`). */
enum class QuickSwitcherCommand(val isAi: Boolean, private val keywords: List<String>) {
    DarkTheme(false, listOf("dark", "theme", "light", "appearance", "donker", "thema")),
    ExportPdf(false, listOf("export", "pdf", "share", "exporteren")),
    StartRecording(false, listOf("record", "recording", "audio", "voice", "mic", "opname", "opnemen")),
    SummarizeNotebook(true, listOf("summarize", "summary", "ai", "notebook", "samenvatten", "notitieboek")),
    ;

    companion object {
        fun matching(
            query: String,
            aiEnabled: Boolean,
            labels: Map<QuickSwitcherCommand, String> = emptyMap(),
        ): List<QuickSwitcherCommand> {
            val needle = query.trim().lowercase()
            return entries.filter { cmd ->
                if (cmd.isAi && !aiEnabled) return@filter false
                if (needle.isEmpty()) return@filter true
                val label = labels[cmd]?.lowercase().orEmpty()
                label.contains(needle) || cmd.keywords.any { it.contains(needle) }
            }
        }
    }
}

/**
 * The rows of the quick switcher (ORG-11, flow 5): the matches in the core's order, then
 * "Create note", "Search everywhere for …", and matching commands.
 */
object SwitcherRows {
    sealed interface Row {
        data class Open(val item: LibraryItem) : Row
        data class Create(val name: String) : Row
        data class SearchEverywhere(val query: String) : Row
        data class Command(val command: QuickSwitcherCommand) : Row
    }

    fun rows(
        query: String,
        matches: List<LibraryItem>,
        aiEnabled: Boolean = false,
        commandLabels: Map<QuickSwitcherCommand, String> = emptyMap(),
    ): List<Row> {
        val out = ArrayList<Row>(matches.size + 6)
        matches.mapTo(out) { Row.Open(it) }
        val trimmed = query.trim()
        if (trimmed.isNotEmpty()) {
            val name = LibraryPaths.cleanName(trimmed)
            val exists = matches.any { it.kind == ItemKind.Note && LibraryPaths.nfc(it.name).equals(name, ignoreCase = true) }
            if (name != null && !exists) out += Row.Create(name)
            out += Row.SearchEverywhere(trimmed)
        }
        QuickSwitcherCommand.matching(trimmed, aiEnabled, commandLabels).forEach { cmd ->
            out += Row.Command(cmd)
        }
        return out
    }
}
