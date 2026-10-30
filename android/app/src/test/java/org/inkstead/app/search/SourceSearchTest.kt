// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.InkRect
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.SearchHit
import org.inkstead.app.math.GraphFields
import org.inkstead.app.math.GraphPlot
import org.inkstead.app.math.tickText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Search everywhere (AUD-14) and graph fields (AUD-19): the logic under the screens. */
class SourceSearchTest {

    private fun hit(path: String, source: HitSource, kind: ItemKind = ItemKind.Notebook, page: Int? = null) =
        SourceHit(path, path.substringBefore('.'), kind, source, "a \u0002word\u0003", page = page, pageId = page?.let { "p$it" })

    @Test
    fun tabsCountTheirSources() {
        val hits = listOf(
            hit("Bio.ink", HitSource.Handwriting, page = 2),
            hit("Bio.ink", HitSource.Transcript),
            hit("Book.pdf", HitSource.Pdf, ItemKind.File, page = 112),
            hit("Lab.md", HitSource.Text, ItemKind.Note),
            hit("Lab.md", HitSource.Title, ItemKind.Note),
        )
        assertEquals(5, SearchTab.All.count(hits))
        assertEquals(1, SearchTab.Handwriting.count(hits))
        assertEquals(1, SearchTab.Audio.count(hits))
        assertEquals(1, SearchTab.Pdf.count(hits))
        assertEquals(2, SearchTab.Typed.count(hits))
        assertEquals(0, SearchTab.Scans.count(hits))
        assertEquals(listOf("Book.pdf"), SearchTab.Pdf.filter(hits).map { it.path })
    }

    @Test
    fun groupsKeepTheCoreOrder() {
        val groups = SearchGroup.group(
            listOf(hit("B.ink", HitSource.Handwriting), hit("A.md", HitSource.Text, ItemKind.Note), hit("B.ink", HitSource.Transcript)),
        )
        assertEquals(listOf("B.ink", "A.md"), groups.map { it.path })
        assertEquals(2, groups[0].hits.size)
    }

    @Test
    fun placesReadAsInTheDesign() {
        assertEquals(HitPlace.Handwriting(3), HitPlace.of(hit("B.ink", HitSource.Handwriting, page = 2)))
        assertEquals(HitPlace.Pdf(113), HitPlace.of(hit("Book.pdf", HitSource.Pdf, ItemKind.File, page = 112)))
        assertEquals(HitPlace.Audio("16:44"), HitPlace.of(hit("B.ink", HitSource.Transcript).copy(atMs = 1_004_000)))
        assertEquals("1:02:03", HitPlace.clock(3_723_000))
        assertEquals(HitPlace.Text(15), HitPlace.of(hit("A.md", HitSource.Text, ItemKind.Note).copy(line = 14)))
    }

    @Test
    fun hitsOpenWhereTheyWereFound() {
        val ink = hit("B.ink", HitSource.Handwriting, page = 2).copy(boxes = listOf(InkRect(1f, 2f, 3f, 4f)))
        assertEquals(SearchTarget.NotebookPage("B.ink", "p2", ink.boxes), SearchTarget.of(ink))
        val audio = hit("B.ink", HitSource.Transcript).copy(target = "r_1", atMs = 1_500)
        assertEquals(SearchTarget.Recording("B.ink", "r_1", 0), SearchTarget.of(audio))
        assertEquals(SearchTarget.Recording("B.ink", "r_1", 8_000), SearchTarget.of(audio.copy(atMs = 10_000)))
        assertEquals(SearchTarget.Path("Book.pdf#page=113"), SearchTarget.of(hit("Book.pdf", HitSource.Pdf, ItemKind.File, page = 112)))
        assertEquals(SearchTarget.Path("A.md", 4), SearchTarget.of(hit("A.md", HitSource.Text, ItemKind.Note).copy(line = 4)))
        // A voice note's audio file has no recording id: it opens as a file.
        assertEquals(SearchTarget.Path("Voice notes/audio/a.m4a"), SearchTarget.of(hit("Voice notes/audio/a.m4a", HitSource.Transcript, ItemKind.File)))
    }

    @Test
    fun textHitsStandInWithoutTheM5Core() {
        val r = SourceResults.fromTextHits(listOf(SearchHit("A.md", "A", ItemKind.Note, "x \u0002y\u0003", 3), SearchHit("B.ink", "B", ItemKind.Notebook, "", 0)))
        assertEquals(listOf(HitSource.Text, HitSource.Title), r.hits.map { it.source })
        assertEquals(3, r.hits[0].line)
    }

    @Test
    fun searchMarksBelongToOnePage() {
        SearchMarks.set("p1", listOf(InkRect(0f, 0f, 10f, 5f)))
        assertEquals(1, SearchMarks.on("p1").size)
        assertTrue(SearchMarks.on("p2").isEmpty())
        SearchMarks.clear()
        assertTrue(SearchMarks.on("p1").isEmpty())
    }

    @Test
    fun graphFieldsRoundTrip() {
        val json = """{"type":"graph","id":"g1","view":{"xmin":-5,"xmax":5,"ymin":"auto","ymax":"auto","grid":true},
            "series":[{"expr":"y = a*x^2","color":"#1F6FEB","style":"solid"}],"params":{"a":{"value":2,"min":-5,"max":5}}}"""
        val f = GraphFields.of(json)
        assertEquals(-5.0, f.xmin, 0.0)
        assertNull(f.ymin)
        assertEquals("y = a*x^2", f.series[0].expr)
        assertEquals(2.0, f.params["a"]!!.value, 0.0)
        assertEquals(f, GraphFields.of(f.json(mapOf("type" to "graph", "id" to "g1"))))
        assertEquals(listOf("a", "b"), f.withParameters(listOf("a", "b")).params.keys.sorted())
        assertEquals(2.0, f.withParameters(listOf("a")).params["a"]!!.value, 0.0)
    }

    @Test
    fun panAndZoomMoveTheWindow() {
        val f = GraphFields()
        val moved = f.panned(0.5, 0.0, -10.0, 10.0)
        assertEquals(0.0, moved.xmin, 1e-9)
        assertEquals(20.0, moved.xmax, 1e-9)
        assertEquals(-10.0, moved.ymin!!, 1e-9)
        val zoomed = f.zoomed(2.0, -4.0, 4.0)
        assertEquals(-5.0, zoomed.xmin, 1e-9)
        assertEquals(2.0, zoomed.ymax!!, 1e-9)
    }

    @Test
    fun plotMapsBothWays() {
        val p = GraphPlot(-10.0, 10.0, -5.0, 5.0, emptyList(), emptyList(), emptyList())
        assertEquals(100f, p.viewX(0.0, 200f), 1e-4f)
        assertEquals(0f, p.viewY(5.0, 100f), 1e-4f)
        assertEquals(5.0, p.graphX(150f, 200f), 1e-6)
        assertEquals(2.5, p.graphY(25f, 100f), 1e-6)
    }

    @Test
    fun ticksReadCleanly() {
        assertEquals("2", tickText(2.0, "."))
        assertEquals("0,5", tickText(0.5, ","))
        assertEquals("−1.25", tickText(-1.25, "."))
    }
}
