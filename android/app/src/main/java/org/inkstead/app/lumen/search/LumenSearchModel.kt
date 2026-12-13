// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.search

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.ScopedSearchHit
import org.inkstead.app.search.HitSource
import org.inkstead.app.search.SearchTab

/**
 * What the Lumen search shows of one search pass (boards Phone-Search, Tablet-Search): the kind chips and the source
 * tabs offer only what the results hold, so a chip or a tab never leads to an empty list. The results themselves come from the
 * same search as the screen without Lumen (searchLibraries); this only picks and orders them.
 */
object LumenSearchModel {
    // The query menu covers notes, notebooks and files. Only folders need an extra kind switch.
    fun needsKindChips(kinds: List<ItemKind>, selected: ItemKind?) = ItemKind.Folder in kinds || selected != null

    /** The order of the kind chips after "All", as in the Library. */
    private val kindOrder = listOf(ItemKind.Notebook, ItemKind.Note, ItemKind.File, ItemKind.Folder)

    /** The kinds of the items found, in chip order; no chips (empty) when there is only one kind to show. */
    fun kinds(hits: List<ScopedSearchHit>): List<ItemKind> {
        val present = hits.mapTo(HashSet()) { it.hit.kind }
        return kindOrder.filter { it in present }.takeIf { it.size >= 2 }.orEmpty()
    }

    /**
     * The source tabs, All first and then each source with hits (boards `se-tabs`, Apple search): there whenever the
     * search found something, also when all hits share one source, so the screen always says where they were found.
     * A source with no hits has no tab; no hits, no tabs.
     */
    fun sources(hits: List<ScopedSearchHit>): List<SearchTab> {
        if (hits.isEmpty()) return emptyList()
        val plain = hits.map { it.hit }
        return listOf(SearchTab.All) + SearchTab.entries.filter { it != SearchTab.All && it.count(plain) > 0 }
    }

    /** The kind that still applies: one the results no longer hold falls back to all kinds. */
    fun kindInUse(kind: ItemKind?, hits: List<ScopedSearchHit>): ItemKind? = kind?.takeIf { it in kinds(hits) }

    /** The tab that still applies: one with no hits left falls back to All. */
    fun tabInUse(tab: SearchTab, hits: List<ScopedSearchHit>): SearchTab = if (tab in sources(hits)) tab else SearchTab.All

    /** The hits shown: of [kind] (all kinds when null) and from the [tab]'s sources, in the core's order. */
    fun shown(hits: List<ScopedSearchHit>, kind: ItemKind?, tab: SearchTab): List<ScopedSearchHit> {
        val k = kindInUse(kind, hits)
        val t = tabInUse(tab, hits)
        return hits.filter { (k == null || it.hit.kind == k) && it.hit.source in t.sources }
    }

    /** How many hits each tab would show with [kind] set, for the counts on the tabs. */
    fun tabCount(hits: List<ScopedSearchHit>, kind: ItemKind?, tab: SearchTab): Int = shown(hits, kind, tab).size

    /** A hit found by its name alone shows as its name; it has no line of its own to show. */
    fun nameOnly(hit: ScopedSearchHit): Boolean = hit.hit.source == HitSource.Title && hit.hit.snippet.isBlank()

    /**
     * Drops redundant title-only hits when the same item in the same library also has a content hit
     * (e.g. a PDF whose filename and text layer both match the query). Standalone title hits stay.
     */
    fun deduplicate(hits: List<ScopedSearchHit>): List<ScopedSearchHit> {
        if (hits.size < 2) return hits
        val withContent = hits.filterNot(::nameOnly).mapTo(HashSet()) { it.libraryId to it.hit.path }
        if (withContent.isEmpty()) return hits
        return hits.filterNot { nameOnly(it) && (it.libraryId to it.hit.path) in withContent }
    }
}

internal enum class MediaFilter {
    Pdf, Recording, HasAudio;

    fun matches(scoped: ScopedSearchHit, audioPaths: Map<String, Set<String>>): Boolean {
        val hit = scoped.hit
        val embedded = hit.kind == ItemKind.Notebook && hit.path in audioPaths[scoped.libraryPath].orEmpty()
        val recording = hit.source == HitSource.Transcript || (hit.kind == ItemKind.File &&
            hit.path.substringAfterLast('.', "").lowercase() in audioExtensions)
        return when (this) {
            Pdf -> hit.source == HitSource.Pdf || hit.path.endsWith(".pdf", ignoreCase = true)
            Recording -> recording || (embedded && hit.source == HitSource.Title)
            HasAudio -> recording || embedded
        }
    }

    private companion object {
        val audioExtensions = setOf("aac", "m4a", "mp3", "ogg", "opus", "wav", "flac", "caf")
    }
}
