// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json

// Search inside a notebook (flow 5, Main and Search A3) and handwriting hits drawn as ink (Search
// A1, A4), without Android imports. The core finds the words (`searchIn`); this decides what can
// be counted, stepped through and boxed.

/** What the find bar searches: the ink only, or the ink and what was said in the recordings. */
enum class FindScope { Ink, InkAndAudio }

/** One place the find bar steps to: a page, and the word's box on it when its place is known. */
data class FindMatch(val pageId: String, val page: Int, val box: InkRect?)

/** A recording passage that said the words: where it starts, for the marks on the waveform. */
data class SpokenMatch(val rec: String, val atMs: Long)

object FindInNotebook {
    private val inkSources = setOf(HitSource.Handwriting, HitSource.Scan)

    /**
     * The matches in page order. A hit whose words have a known place on the page gives one match
     * per word, top to bottom; a hit read from the whole page without places ([placed] false for
     * its boxes) gives one match for the page, without a box. Scan hits on a notebook's pictures
     * count once they have a page, their boxes already on it.
     */
    fun matches(hits: List<SourceHit>, pageIds: List<String>, placed: (pageId: String, box: InkRect) -> Boolean): List<FindMatch> {
        val out = ArrayList<FindMatch>()
        for (hit in hits) {
            if (hit.source !in inkSources) continue
            val index = hit.pageId?.let { pageIds.indexOf(it) }?.takeIf { it >= 0 } ?: hit.page ?: continue
            val id = hit.pageId ?: pageIds.getOrNull(index) ?: continue
            // Words read from a picture are boxed where they are (NotebookPictures.place).
            val boxes = hit.boxes.filter { hit.source == HitSource.Scan || placed(id, it) }.distinct().sortedWith(compareBy({ it.y }, { it.x }))
            if (boxes.isEmpty()) out += FindMatch(id, index, null) else boxes.mapTo(out) { FindMatch(id, index, it) }
        }
        return out.sortedWith(compareBy({ it.page }, { it.box?.y ?: 0f }, { it.box?.x ?: 0f }))
    }

    /** How many matches each page has, for the badge on its thumbnail. */
    fun perPage(matches: List<FindMatch>): Map<String, Int> = matches.groupingBy { it.pageId }.eachCount()

    /** [index] kept inside 0 until [size], going round at both ends; 0 when there is nothing. */
    fun wrap(index: Int, size: Int): Int = if (size <= 0) 0 else ((index % size) + size) % size

    /** The first match on or after [page], so stepping starts where the reader is. */
    fun startAt(matches: List<FindMatch>, page: Int): Int = matches.indexOfFirst { it.page >= page }.takeIf { it >= 0 } ?: 0

    /** The passages of this notebook's recordings that said the words, in time order. */
    fun spoken(hits: List<SourceHit>): List<SpokenMatch> =
        hits.filter { it.source == HitSource.Transcript && it.target != null }
            .map { SpokenMatch(it.target!!, it.atMs ?: 0) }
            .distinct()
            .sortedWith(compareBy({ it.rec }, { it.atMs }))
}

/**
 * A recognized word of a page (`p-<ULID>.text.json`). [placed] is true when the core gave it its
 * own strokes, so [box] is where the word sits; otherwise [box] is the box of the whole page's
 * writing (recognizers that read a page without word places, as ML Kit Digital Ink often does).
 */
data class RecognizedWord(val text: String, val box: InkRect, val line: Int, val placed: Boolean)

object RecognizedWords {
    /** The words of a `.text.json`; empty when it can't be read. */
    fun parse(json: String): List<RecognizedWord> {
        val root = Json.obj(json)
        if (root["format"] != "inkstead-text/1") return emptyList()
        val words = root["words"] as? List<*> ?: return emptyList()
        return words.mapNotNull { w ->
            val m = w as? Map<*, *> ?: return@mapNotNull null
            val b = (m["bbox"] as? List<*>)?.mapNotNull { (it as? Number)?.toFloat() }?.takeIf { it.size == 4 } ?: return@mapNotNull null
            RecognizedWord(
                text = m["text"] as? String ?: "",
                box = InkRect(b[0], b[1], b[2] - b[0], b[3] - b[1]),
                line = (m["line"] as? Number)?.toInt() ?: 0,
                placed = (m["strokes"] as? List<*>)?.isNotEmpty() == true,
            )
        }
    }

    /** The placed word whose box is [box] (a hit's box), or null when no word there has a place. */
    fun wordAt(words: List<RecognizedWord>, box: InkRect): RecognizedWord? =
        words.firstOrNull { it.placed && same(it.box, box) }

    /** Whether [box] is where a word sits rather than the box of the whole page's writing. */
    fun placed(words: List<RecognizedWord>, box: InkRect): Boolean = wordAt(words, box) != null

    /**
     * The strip of ink a handwriting hit shows (Search A1): the line the first placed hit word is
     * on, a little wider, with every hit word on that line to box. Null when no hit word has a place.
     */
    fun crop(words: List<RecognizedWord>, boxes: List<InkRect>, pad: Float = 6f): InkCrop? {
        val hitWords = boxes.mapNotNull { wordAt(words, it) }
        val first = hitWords.minWithOrNull(compareBy({ it.line }, { it.box.x })) ?: return null
        val line = words.filter { it.placed && it.line == first.line }
        val area = InkRect.unionOf(line.map { it.box }) ?: first.box
        val marked = hitWords.filter { it.line == first.line }.map { it.box }.distinct().sortedBy { it.x }
        return InkCrop(InkRect(area.x - pad, area.y - pad, area.width + 2 * pad, area.height + 2 * pad), marked)
    }

    private fun same(a: InkRect, b: InkRect): Boolean =
        kotlin.math.abs(a.x - b.x) < 0.5f && kotlin.math.abs(a.y - b.y) < 0.5f &&
            kotlin.math.abs(a.right - b.right) < 0.5f && kotlin.math.abs(a.bottom - b.bottom) < 0.5f
}

/** A piece of a page in pt: [area] to draw, [marks] the found words in it. */
data class InkCrop(val area: InkRect, val marks: List<InkRect>)
