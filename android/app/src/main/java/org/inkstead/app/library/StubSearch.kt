// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.library

/**
 * Search, quick switcher, links and tags for the stub core, by scanning every note. The real
 * core uses SQLite FTS5; this follows the same query syntax closely enough to try the screens.
 */
class StubSearch(private val tree: StubTree, private val notebookTitle: (String) -> String?) {

    private class Query(
        val groups: List<List<String>>,
        val excluded: List<String>,
        val tags: List<String>,
        val paths: List<String>,
        val kinds: List<ItemKind>,
        val titleWords: List<String>,
    )

    private fun parse(query: String): Query {
        // A quote may follow a key: `path:"Lab reports"` is one token, as in the core.
        val tokens = Regex("-?[^\\s\"]*\"[^\"]*\"\\S*|\\S+").findAll(query).map { it.value }.toList()
        val groups = ArrayList<MutableList<String>>()
        val excluded = ArrayList<String>()
        val tags = ArrayList<String>()
        val paths = ArrayList<String>()
        val kinds = ArrayList<ItemKind>()
        val titles = ArrayList<String>()
        var or = false
        for (raw in tokens) {
            val lower = raw.lowercase()
            when {
                raw == "OR" -> or = true
                lower.startsWith("tag:") -> tags += raw.substring(4).trim('"').removePrefix("#").lowercase()
                lower.startsWith("path:") -> paths += raw.substring(5).trim('"').trim('/')
                lower.startsWith("title:") -> titles += raw.substring(6).trim('"').lowercase()
                lower.startsWith("kind:") || lower.startsWith("type:") -> when (lower.substring(5)) {
                    "note", "md" -> kinds += ItemKind.Note
                    "notebook", "ink" -> kinds += ItemKind.Notebook
                    "file" -> kinds += ItemKind.File
                }
                raw.startsWith("-") && raw.length > 1 -> excluded += raw.substring(1).trim('"').lowercase()
                else -> {
                    val word = raw.trim('"').lowercase().removeSuffix("*")
                    if (word.isEmpty()) continue
                    if (or && groups.isNotEmpty()) groups.last() += word else groups += mutableListOf(word)
                    or = false
                }
            }
        }
        return Query(groups, excluded, tags, paths, kinds, titles)
    }

    private fun title(n: StubTree.Node) = tree.displayName(n, notebookTitle)

    fun search(query: String, limit: Int): List<SearchHit> {
        val q = parse(query)
        if (q.groups.isEmpty() && q.tags.isEmpty() && q.paths.isEmpty() && q.kinds.isEmpty() && q.titleWords.isEmpty()) {
            return emptyList()
        }
        val hits = ArrayList<SearchHit>()
        for (n in tree.all()) {
            // As in the core, a hidden title isn't found by its name.
            if (n.kind == ItemKind.Folder || StubLockedTitles.hidden(n.path)) continue
            if (q.kinds.isNotEmpty() && n.kind !in q.kinds) continue
            if (q.paths.isNotEmpty() && q.paths.none { LibraryPaths.isInside(n.path, it) && n.path != it }) continue
            val name = title(n)
            val haystack = (name + "\n" + n.text).lowercase()
            if (q.titleWords.any { !name.lowercase().contains(it) }) continue
            if (q.tags.isNotEmpty()) {
                val tags = StubMarkdown.tags(n.text).map { it.lowercase() }
                if (q.tags.any { t -> tags.none { it == t || it.startsWith("$t/") } }) continue
            }
            if (q.groups.any { group -> group.none { haystack.contains(it) } }) continue
            if (q.excluded.any { haystack.contains(it) }) continue
            val words = q.groups.flatten()
            hits += snippet(n, name, words)
        }
        return hits.sortedWith(
            compareByDescending<SearchHit> { h -> q.groups.flatten().count { h.title.lowercase().contains(it) } }
                .thenComparator { a, b -> NaturalOrder.compare(a.title, b.title) },
        ).take(limit)
    }

    private fun snippet(n: StubTree.Node, name: String, words: List<String>): SearchHit {
        val lines = n.text.split('\n')
        for ((i, line) in lines.withIndex()) {
            val lower = line.lowercase()
            val word = words.firstOrNull { lower.contains(it) } ?: continue
            val at = lower.indexOf(word)
            val from = (at - 40).coerceAtLeast(0)
            val to = (at + word.length + 60).coerceAtMost(line.length)
            val text = (if (from > 0) "…" else "") + line.substring(from, at) + "\u0002" +
                line.substring(at, at + word.length) + "\u0003" + line.substring(at + word.length, to) +
                (if (to < line.length) "…" else "")
            return SearchHit(n.path, name, n.kind, text, i)
        }
        return SearchHit(n.path, name, n.kind, lines.firstOrNull { it.isNotBlank() }?.take(100).orEmpty(), 0)
    }

    fun quickSwitch(query: String, limit: Int): List<StubTree.Node> {
        val q = query.trim().lowercase()
        if (q.isEmpty()) return tree.recent(limit)
        return tree.all()
            // A hidden title isn't found by its name either.
            .filter { it.kind != ItemKind.Folder && !StubLockedTitles.hidden(it.path) }
            .mapNotNull { n -> score(title(n).lowercase(), q)?.let { n to it } }
            .sortedWith(compareByDescending<Pair<StubTree.Node, Int>> { it.second }.thenBy { it.first.path.length })
            .take(limit)
            .map { it.first }
    }

    /** Subsequence match: higher for a prefix and for letters that follow each other. */
    private fun score(name: String, q: String): Int? {
        var i = 0
        var score = 0
        var last = -2
        for (c in q) {
            if (c == ' ') continue
            val at = name.indexOf(c, i)
            if (at < 0) return null
            score += if (at == last + 1) 3 else 1
            if (at == 0) score += 5
            last = at
            i = at + 1
        }
        return score
    }

    fun backlinks(path: String): List<LinkRef> {
        val out = ArrayList<LinkRef>()
        for (note in tree.notes()) {
            if (note.path == path) continue
            val lines = note.text.split('\n')
            for ((i, targets) in StubMarkdown.linkTargetLines(note.text)) {
                if (targets.any { tree.resolve(it, note.path) == path }) {
                    out += LinkRef(note.path, title(note), i, lines.getOrElse(i) { "" })
                }
            }
        }
        return out
    }

    fun unlinkedMentions(path: String): List<LinkRef> {
        val name = tree.find(path)?.let { title(it) } ?: return emptyList()
        if (name.isBlank()) return emptyList()
        val word = Regex("(?<![\\p{L}\\p{N}\\[])" + Regex.escape(name) + "(?![\\p{L}\\p{N}\\]])", RegexOption.IGNORE_CASE)
        val out = ArrayList<LinkRef>()
        for (note in tree.notes()) {
            if (note.path == path) continue
            note.text.split('\n').forEachIndexed { i, line ->
                val withoutLinks = line.replace(Regex("!?\\[\\[[^\\]]*]]"), " ")
                if (word.containsMatchIn(withoutLinks)) out += LinkRef(note.path, title(note), i, line)
            }
        }
        return out
    }

    fun tags(): List<TagCount> {
        val counts = HashMap<String, Int>()
        for (note in tree.notes()) {
            val all = StubMarkdown.tags(note.text).flatMap { tag ->
                // Each level counts, so "a/b" also lists "a".
                val parts = tag.split('/')
                parts.indices.map { parts.subList(0, it + 1).joinToString("/") }
            }.toSet()
            all.forEach { counts[it] = (counts[it] ?: 0) + 1 }
        }
        return counts.map { TagCount(it.key, it.value) }.sortedWith { a, b -> NaturalOrder.compare(a.tag, b.tag) }
    }

    fun itemsWithTag(tag: String): List<StubTree.Node> {
        val t = tag.removePrefix("#").lowercase()
        return tree.notes().filter { n ->
            StubMarkdown.tags(n.text).any { it.lowercase() == t || it.lowercase().startsWith("$t/") }
        }.sortedWith { a, b -> NaturalOrder.compare(title(a), title(b)) }
    }

    fun renameTag(oldTag: String, newTag: String): TagOperationReport =
        rewriteTag(oldTag, newTag, deduplicate = false)

    fun mergeTags(sourceTag: String, targetTag: String): TagOperationReport =
        rewriteTag(sourceTag, targetTag, deduplicate = true)

    private fun rewriteTag(fromRaw: String, toRaw: String, deduplicate: Boolean): TagOperationReport {
        val from = TagActions.clean(fromRaw)
        val to = TagActions.clean(toRaw)
        require(TagActions.isValid(from)) { "Invalid source tag." }
        require(TagActions.isValid(to)) { "Invalid target tag." }
        val fromLower = from.lowercase()
        val toLower = to.lowercase()
        if (deduplicate) {
            require(toLower != fromLower && !toLower.startsWith("$fromLower/")) {
                "Cannot merge a tag into itself or its child."
            }
        }
        var changed = 0
        var skippedLocked = 0
        for (note in tree.notes()) {
            if (StubLockedTitles.hidden(note.path)) {
                skippedLocked++
                continue
            }
            val updated = replaceTagsInText(note.text, from, to, deduplicate)
            if (updated != note.text) {
                note.text = updated
                note.modifiedMs = System.currentTimeMillis()
                changed++
            }
        }
        return TagOperationReport(changedNotes = changed, skippedLockedNotes = skippedLocked)
    }

    fun removeTagFromNote(path: String, tagRaw: String): Boolean {
        val tag = TagActions.clean(tagRaw)
        require(TagActions.isValid(tag)) { "Invalid tag." }
        val node = tree.find(path) ?: throw NoSuchElementException("No note $path")
        require(node.kind == ItemKind.Note) { "$path is not a note" }
        val updated = removeExactTagFromText(node.text, tag)
        if (updated == node.text) return false
        node.text = updated
        node.modifiedMs = System.currentTimeMillis()
        return true
    }

    private fun replaceTagsInText(text: String, from: String, to: String, deduplicate: Boolean): String {
        val fromLower = from.lowercase()
        val seen = linkedSetOf<String>()
        val tagRegex = Regex("(?<![\\p{L}\\p{N}_/])#([\\p{L}\\p{N}_-]+(?:/[\\p{L}\\p{N}_-]+)*)")
        return tagRegex.replace(text) { m ->
            val current = m.groupValues[1]
            val lower = current.lowercase()
            val mapped = when {
                lower == fromLower -> to
                lower.startsWith("$fromLower/") -> to + current.substring(from.length)
                else -> current
            }
            if (deduplicate && !seen.add(mapped.lowercase())) {
                ""
            } else {
                "#$mapped"
            }
        }.replace(Regex(" {2,}"), " ")
    }

    private fun removeExactTagFromText(text: String, tag: String): String {
        val targetLower = tag.lowercase()
        val tagRegex = Regex("(?<![\\p{L}\\p{N}_/])#([\\p{L}\\p{N}_-]+(?:/[\\p{L}\\p{N}_-]+)*)")
        val replaced = tagRegex.replace(text) { m ->
            if (m.groupValues[1].equals(targetLower, ignoreCase = true)) "" else m.value
        }
        return replaced.lines().joinToString("\n") { line ->
            line.replace(Regex(" {2,}"), " ").trimEnd()
        }
    }
}
