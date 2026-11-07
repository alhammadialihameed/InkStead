// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.InkRect
import org.inkstead.app.library.ItemKind
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Find in this notebook and handwriting hits as ink (flow 5, Main and Search A1, A3). */
class FindInNotebookTest {
    private val pages = listOf("p-a", "p-b", "p-c")
    private val tile1 = InkRect(38.86f, 45.87f, 46.14f, 16.19f)
    private val tile2 = InkRect(110.1f, 80.95f, 46.14f, 16.19f)
    private val wholePage = InkRect(38.86f, 45.87f, 128.71f, 86.35f)

    private fun hit(page: String?, source: HitSource = HitSource.Handwriting, boxes: List<InkRect> = emptyList(), atMs: Long? = null, rec: String? = null) =
        SourceHit("Physics.ink", "Physics", ItemKind.Notebook, source, "\u0002tile\u0003", page = page?.let { pages.indexOf(it) }, pageId = page, boxes = boxes, atMs = atMs, target = rec)

    @Test
    fun placedWordsCountOneByOneAndAWholePageReadOnce() {
        val hits = listOf(
            hit("p-b", boxes = listOf(tile2, tile1)),
            // Read from the whole page: both words share the page's box, so no place is known.
            hit("p-a", boxes = listOf(wholePage, wholePage)),
            hit(null, HitSource.Transcript, atMs = 12_000, rec = "r_1"),
        )
        val matches = FindInNotebook.matches(hits, pages) { _, box -> box != wholePage }
        assertEquals(listOf("p-a", "p-b", "p-b"), matches.map { it.pageId })
        assertNull(matches[0].box)
        // Top to bottom on the page.
        assertEquals(listOf(tile1, tile2), matches.drop(1).map { it.box })
        assertEquals(mapOf("p-a" to 1, "p-b" to 2), FindInNotebook.perPage(matches))
    }

    @Test
    fun steppingGoesRoundAndStartsAtThePageOnScreen() {
        assertEquals(2, FindInNotebook.wrap(-1, 3))
        assertEquals(0, FindInNotebook.wrap(3, 3))
        assertEquals(0, FindInNotebook.wrap(5, 0))
        val matches = listOf(FindMatch("p-a", 0, null), FindMatch("p-c", 2, tile1), FindMatch("p-c", 2, tile2))
        assertEquals(1, FindInNotebook.startAt(matches, 1))
        assertEquals(0, FindInNotebook.startAt(matches, 0))
        assertEquals(0, FindInNotebook.startAt(matches, 5))
    }

    @Test
    fun spokenHitsAreTheTranscriptPassages() {
        val hits = listOf(
            hit(null, HitSource.Transcript, atMs = 40_000, rec = "r_1"),
            hit(null, HitSource.Transcript, atMs = 12_000, rec = "r_1"),
            hit("p-a", boxes = listOf(tile1)),
            hit(null, HitSource.Transcript, atMs = 9_000, rec = null),
        )
        assertEquals(listOf(SpokenMatch("r_1", 12_000), SpokenMatch("r_1", 40_000)), FindInNotebook.spoken(hits))
    }

    private val textJson = """
        { "format": "inkstead-text/1", "engine": "mlkit-digital-ink", "engineVersion": "19", "lang": ["en"], "inkHash": "",
          "words": [
            { "text": "TILE", "conf": 0.9, "bbox": [38.86, 45.87, 85.0, 62.06], "line": 0, "strokes": ["s-1", "s-2"] },
            { "text": "HILL", "conf": 0.9, "bbox": [38.86, 80.95, 82.84, 97.14], "line": 1, "strokes": ["s-3"] },
            { "text": "TILE", "conf": 0.9, "bbox": [110.1, 80.95, 156.24, 97.14], "line": 1, "strokes": ["s-4"] },
            { "text": "LIFT", "conf": 0.9, "bbox": [38.86, 45.87, 167.57, 132.22], "line": 2 }
          ] }
    """.trimIndent()

    @Test
    fun wordsWithStrokesHaveTheirOwnBox() {
        val words = RecognizedWords.parse(textJson)
        assertEquals(4, words.size)
        assertTrue(words[0].placed)
        assertFalse(words[3].placed)
        assertTrue(RecognizedWords.placed(words, InkRect(38.86f, 45.87f, 85.0f - 38.86f, 62.06f - 45.87f)))
        // The box of a word without strokes is the page's writing: not boxed.
        assertFalse(RecognizedWords.placed(words, InkRect(38.86f, 45.87f, 167.57f - 38.86f, 132.22f - 45.87f)))
        assertTrue(RecognizedWords.parse("{\"format\":\"other\"}").isEmpty())
        assertTrue(RecognizedWords.parse("not json").isEmpty())
    }

    @Test
    fun aCropIsTheLineWithItsHitWordsBoxed() {
        val words = RecognizedWords.parse(textJson)
        val second = InkRect(110.1f, 80.95f, 156.24f - 110.1f, 97.14f - 80.95f)
        val crop = RecognizedWords.crop(words, listOf(second), pad = 6f)!!
        // The whole of line 1 ("HILL TILE"), 6 pt wider on each side.
        assertEquals(38.86f - 6f, crop.area.x, 0.01f)
        assertEquals(80.95f - 6f, crop.area.y, 0.01f)
        assertEquals(156.24f - 38.86f + 12f, crop.area.width, 0.01f)
        assertEquals(listOf(second), crop.marks)
        // A hit whose words have no place on the page shows no ink.
        assertNull(RecognizedWords.crop(words, listOf(InkRect(38.86f, 45.87f, 128.71f, 86.35f))))
    }
}
