// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.lumen.search

import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.ScopedSearchHit
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.lumen.LumenFlags
import org.inkstead.app.search.HitSource
import org.inkstead.app.search.SearchTab
import org.inkstead.app.search.SourceHit
import org.inkstead.app.ui.AppSettings
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** The Lumen search offers only the kinds and sources its results hold, and filters without touching the query. */
class LumenSearchModelTest {
    @Test fun onlyFoldersOrAnActiveKindNeedTheExtraSwitch() {
        val kinds = listOf(ItemKind.Note, ItemKind.File)
        assertFalse(LumenSearchModel.needsKindChips(kinds, null))
        assertTrue(LumenSearchModel.needsKindChips(kinds + ItemKind.Folder, null))
        assertTrue(LumenSearchModel.needsKindChips(kinds, ItemKind.Note))
    }

    private fun hit(path: String, kind: ItemKind, source: HitSource, snippet: String = "a [carnot] line") = ScopedSearchHit(
        libraryId = "own",
        libraryName = "My library",
        libraryPath = "/lib",
        isOwnLibrary = true,
        isCurrentLibrary = true,
        hit = SourceHit(path = path, title = path.substringAfterLast('/'), kind = kind, source = source, snippet = snippet),
    )

    private val lecture = hit("Physics/Lecture 14", ItemKind.Notebook, HitSource.Handwriting)
    private val outline = hit("Thesis/Outline.md", ItemKind.Note, HitSource.Text)
    private val outlineName = hit("Thesis/Outline.md", ItemKind.Note, HitSource.Title, snippet = "")
    private val chapter = hit("Reading/Ch 3.pdf", ItemKind.File, HitSource.Pdf)
    private val all = listOf(lecture, outline, outlineName, chapter)

    @After
    fun reset() {
        LumenFlags.allForThisRun = false
    }

    @Test
    fun kindChipsAreOnlyTheKindsFoundAndNoneForOneKind() {
        assertEquals(listOf(ItemKind.Notebook, ItemKind.Note, ItemKind.File), LumenSearchModel.kinds(all))
        assertEquals(emptyList<ItemKind>(), LumenSearchModel.kinds(listOf(outline, outlineName)))
        assertEquals(emptyList<ItemKind>(), LumenSearchModel.kinds(emptyList()))
    }

    @Test
    fun sourceTabsAreAllAndTheSourcesFound() {
        assertEquals(listOf(SearchTab.All, SearchTab.Handwriting, SearchTab.Pdf, SearchTab.Typed), LumenSearchModel.sources(all))
        // Text and a name are both typed: one source, still its tab next to All, as on the board and on Apple.
        assertEquals(listOf(SearchTab.All, SearchTab.Typed), LumenSearchModel.sources(listOf(outline, outlineName)))
        // Nothing found: no tabs.
        assertEquals(emptyList<SearchTab>(), LumenSearchModel.sources(emptyList()))
    }

    @Test
    fun aKindAndATabNarrowTheHitsInTheCoresOrder() {
        assertEquals(all, LumenSearchModel.shown(all, null, SearchTab.All))
        assertEquals(listOf(outline, outlineName), LumenSearchModel.shown(all, ItemKind.Note, SearchTab.All))
        assertEquals(listOf(lecture), LumenSearchModel.shown(all, null, SearchTab.Handwriting))
        assertEquals(0, LumenSearchModel.tabCount(all, ItemKind.Note, SearchTab.Pdf))
        assertEquals(2, LumenSearchModel.tabCount(all, ItemKind.Note, SearchTab.Typed))
    }

    @Test
    fun aChoiceTheResultsNoLongerHoldFallsBackToAll() {
        val typedOnly = listOf(outline, outlineName)
        assertEquals(null, LumenSearchModel.kindInUse(ItemKind.Notebook, typedOnly))
        assertEquals(SearchTab.All, LumenSearchModel.tabInUse(SearchTab.Handwriting, typedOnly))
        assertEquals(typedOnly, LumenSearchModel.shown(typedOnly, ItemKind.Notebook, SearchTab.Handwriting))
    }

    @Test
    fun aHitByNameAloneShowsAsItsName() {
        assertTrue(LumenSearchModel.nameOnly(outlineName))
        assertFalse(LumenSearchModel.nameOnly(outline))
    }

    @Test
    fun deduplicateDropsBlankTitleHitWhenSameItemHasPdfOrTextContentHit() {
        val pdfTitle = hit("Physics/Carnot diagrams.pdf", ItemKind.File, HitSource.Title, snippet = "")
        val pdfBody = hit("Physics/Carnot diagrams.pdf", ItemKind.File, HitSource.Pdf, snippet = "Carnot cycle")
        val notebookTitleOnly = hit("Physics/Carnot lecture", ItemKind.Notebook, HitSource.Title, snippet = "")
        val deduped = LumenSearchModel.deduplicate(listOf(notebookTitleOnly, pdfTitle, outline, outlineName, pdfBody))
        assertEquals(listOf(notebookTitleOnly, outline, pdfBody), deduped)
    }

    @Test
    fun titleHitsAreLabelledTitleNotTypedText() {
        assertEquals(org.inkstead.app.R.string.lumen_search_source_title, sourceName(HitSource.Title))
        assertEquals(org.inkstead.app.ui.sourceLabel(SearchTab.Typed), sourceName(HitSource.Text))
    }

    @Test
    fun theLumenSearchIsOffUntilItsFlagIsOn() {
        val settings = AppSettings.inMemory().apply { LumenArea.entries.forEach { lumen.set(it, false) } }
        assertFalse(settings.lumen.search)
        settings.lumen.set(LumenArea.Search, true)
        assertTrue(settings.lumen.search)
        settings.lumen.set(LumenArea.Search, false)
        assertFalse(settings.lumen.search)
    }
}
