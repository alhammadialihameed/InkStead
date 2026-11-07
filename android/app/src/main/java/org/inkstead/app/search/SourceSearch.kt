// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.search

import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkRect
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.SearchHit

// Search everywhere (AUD-14, ORG-09 in M5) without Android imports: where each hit was found,
// the source tabs of design flow 5, grouping per item and where a hit opens. The core does the
// searching (`InkLibrary.searchAll`); NativeSearchMath adapts it.

/** Where a hit was found. */
enum class HitSource { Title, Text, Handwriting, Scan, Pdf, Transcript }

/** One hit. Matched words in [snippet] sit between U+0002 and U+0003, as in [SearchHit]. */
data class SourceHit(
    val path: String,
    val title: String,
    val kind: ItemKind,
    val source: HitSource,
    val snippet: String,
    /** Typed text: the line in the note, from 0. */
    val line: Int = 0,
    /** The page from 0 (notebook page in order, PDF page). */
    val page: Int? = null,
    /** The notebook page to open. */
    val pageId: String? = null,
    /** An image in a notebook (`assets/<file>`) or the recording id of a transcript. */
    val target: String? = null,
    /** Transcript: when the first matched word was said, ms into the recording. */
    val atMs: Long? = null,
    val endMs: Long? = null,
    val speaker: String? = null,
    /** The matched words on the page, in pt. */
    val boxes: List<InkRect> = emptyList(),
    /** Found through another reading of a word ("Matched a likely reading"). */
    val likely: Boolean = false,
)

data class SourceResults(val hits: List<SourceHit>, val pendingPages: Int) {
    companion object {
        val Empty = SourceResults(emptyList(), 0)

        /** Text hits from the M2 search, for a core without the M5 search. */
        fun fromTextHits(hits: List<SearchHit>) = SourceResults(
            hits.map { SourceHit(it.path, it.title, it.kind, if (it.snippet.isBlank()) HitSource.Title else HitSource.Text, it.snippet, it.line) },
            0,
        )
    }
}

/** The M5 search of one library. */
interface SourceSearch {
    fun searchAll(query: String, limit: Int): SourceResults
    fun searchIn(path: String, query: String, limit: Int): SourceResults

    /** Reads the item [path] belongs to into the index again (after a `.text.json` or `.vtt`). */
    fun refreshSearchSources(path: String)

    /** Notebook pages with handwriting still waiting for recognition (0 without an index). */
    fun pendingPages(): Int = 0
}

/** What the native core offers for search; [SearchMathBridge] loads it. */
interface SearchSupport {
    fun search(library: InkLibraryHandle): SourceSearch?
}

/** The source tabs of flow 5. */
enum class SearchTab(val sources: Set<HitSource>) {
    All(HitSource.entries.toSet()),
    Handwriting(setOf(HitSource.Handwriting)),
    Audio(setOf(HitSource.Transcript)),
    Pdf(setOf(HitSource.Pdf)),
    Typed(setOf(HitSource.Text, HitSource.Title)),
    Scans(setOf(HitSource.Scan)),
    ;

    fun count(hits: List<SourceHit>): Int = if (this == All) hits.size else hits.count { it.source in sources }

    fun filter(hits: List<SourceHit>): List<SourceHit> = if (this == All) hits else hits.filter { it.source in sources }
}

/** The hits of one item, in the core's order; the item ranks by its best hit. */
data class SearchGroup(val path: String, val title: String, val kind: ItemKind, val hits: List<SourceHit>) {
    companion object {
        /** Shown per item before "N more". */
        const val SHOWN = 3

        fun group(hits: List<SourceHit>): List<SearchGroup> {
            val order = LinkedHashMap<String, MutableList<SourceHit>>()
            for (hit in hits) order.getOrPut(hit.path) { ArrayList() } += hit
            return order.map { (path, list) -> SearchGroup(path, list[0].title, list[0].kind, list) }
        }
    }
}

/** How a hit's place reads: "Handwriting, p. 3", "Audio, 16:44", "PDF, p. 113". */
sealed interface HitPlace {
    data class Handwriting(val page: Int?) : HitPlace
    data class Scan(val page: Int?) : HitPlace
    data class Pdf(val page: Int?) : HitPlace
    data class Audio(val time: String) : HitPlace
    data class Text(val line: Int) : HitPlace
    data object Title : HitPlace

    companion object {
        fun of(hit: SourceHit): HitPlace = when (hit.source) {
            HitSource.Handwriting -> Handwriting(hit.page?.plus(1))
            HitSource.Scan -> Scan(hit.page?.plus(1))
            HitSource.Pdf -> Pdf(hit.page?.plus(1))
            HitSource.Transcript -> Audio(clock(hit.atMs ?: 0))
            HitSource.Text -> Text(hit.line + 1)
            HitSource.Title -> Title
        }

        /** 16:44, or 1:02:03 from an hour on. */
        fun clock(ms: Long): String {
            val s = (ms.coerceAtLeast(0) / 1000).toInt()
            val h = s / 3600
            val m = (s % 3600) / 60
            val sec = s % 60
            return if (h > 0) "%d:%02d:%02d".format(h, m, sec) else "%d:%02d".format(m, sec)
        }
    }
}

/** Where a hit opens. */
sealed interface SearchTarget {
    /** A note at a line, a file, or a PDF at `#page=N`. */
    data class Path(val path: String, val line: Int? = null) : SearchTarget

    /**
     * A notebook page, with the matched words marked. [placed] is true when every box is where a
     * word sits (words read from a picture); handwriting boxes are checked against the page's words.
     */
    data class NotebookPage(val path: String, val pageId: String, val boxes: List<InkRect>, val placed: Boolean = false) : SearchTarget

    /** A recording in a notebook, from [atMs]. */
    data class Recording(val notebook: String, val rec: String, val atMs: Long) : SearchTarget

    companion object {
        /** Audio starts this long before the word, so the sentence is heard. */
        const val LEAD_MS = 2_000L

        fun of(hit: SourceHit): SearchTarget = when (hit.source) {
            HitSource.Transcript -> if (hit.kind == ItemKind.Notebook && hit.target != null) {
                Recording(hit.path, hit.target, ((hit.atMs ?: 0) - LEAD_MS).coerceAtLeast(0))
            } else {
                Path(hit.path)
            }
            HitSource.Handwriting, HitSource.Scan -> if (hit.kind == ItemKind.Notebook && hit.pageId != null) {
                // A scan hit has a page once its picture was found on one (NotebookPictures.place),
                // and its boxes are then on the page.
                NotebookPage(hit.path, hit.pageId, hit.boxes, placed = hit.source == HitSource.Scan)
            } else {
                pdfOrPath(hit)
            }
            HitSource.Pdf -> pdfOrPath(hit)
            HitSource.Text, HitSource.Title -> Path(hit.path, if (hit.kind == ItemKind.Note && hit.source == HitSource.Text) hit.line else null)
        }

        private fun pdfOrPath(hit: SourceHit): SearchTarget =
            if (hit.page != null && hit.path.endsWith(".pdf", ignoreCase = true)) Path("${hit.path}#page=${hit.page + 1}") else Path(hit.path)
    }
}

/**
 * The matched words of a handwriting hit, drawn in yellow on their page when the notebook
 * opens from search. They stay until another search opens a page.
 */
object SearchMarks {
    @Volatile
    var pageId: String? = null
        private set

    @Volatile
    var boxes: List<InkRect> = emptyList()
        private set

    /** The match the find bar is on (flow 5): ringed in the accent, the others only yellow. */
    @Volatile
    var current: InkRect? = null
        private set

    fun set(pageId: String, boxes: List<InkRect>, current: InkRect? = null) {
        this.boxes = boxes
        this.current = current
        this.pageId = pageId
    }

    fun clear() {
        pageId = null
        boxes = emptyList()
        current = null
    }

    fun on(pageId: String): List<InkRect> = if (pageId == this.pageId) boxes else emptyList()
}
