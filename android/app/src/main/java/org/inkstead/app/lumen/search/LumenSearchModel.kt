// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.search

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.ScopedSearchHit
import org.inkstead.app.search.HitSource
import org.inkstead.app.search.SearchTab

/**
 * What the Lumen search shows of one search pass (boards Phone-Search, Tablet-Search): the kind chips and the source
 * tabs offer only what the results hold, so a chip never leads to an empty list. The results themselves come from the
 * same search as the screen without Lumen (searchLibraries); this only picks and orders them.
 */
object LumenSearchModel {
    /** The order of the kind chips after "All", as in the Library. */
    private val kindOrder = listOf(ItemKind.Notebook, ItemKind.Note, ItemKind.File, ItemKind.Folder)

    /** The kinds of the items found, in chip order; no chips (empty) when there is only one kind to show. */
    fun kinds(hits: List<ScopedSearchHit>): List<ItemKind> {
        val present = hits.mapTo(HashSet()) { it.hit.kind }
        return kindOrder.filter { it in present }.takeIf { it.size >= 2 }.orEmpty()
    }

    /** The source tabs with hits, All first; no tabs (empty) when every hit has the same source. */
    fun sources(hits: List<ScopedSearchHit>): List<SearchTab> {
        val plain = hits.map { it.hit }
        val present = SearchTab.entries.filter { it != SearchTab.All && it.count(plain) > 0 }
        return if (present.size >= 2) listOf(SearchTab.All) + present else emptyList()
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
}
