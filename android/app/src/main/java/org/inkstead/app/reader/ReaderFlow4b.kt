// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import org.inkstead.app.document.DocRect
import org.inkstead.app.document.Margins
import org.inkstead.app.library.LibraryPaths

/*
 * The rules behind flow 4's page edge pull, excerpt loop, excerpt collection and flashcards from
 * a selection. No Android imports, so they are tested on the JVM.
 */

/**
 * Pulling the page edge (Margin A2): the margin follows the finger as a fraction of the PDF page's
 * width, from no margin up to the widest the margin panel allows. On release a margin of at least
 * [Margins.MIN_FRACTION] goes on every page, snapped to 5 % as the panel's slider; less removes it.
 */
object MarginPull {
    /** The fraction while pulling: where the pull started plus the finger's travel, on screen pixels. */
    fun fraction(start: Float, dragPx: Float, pageWidthPx: Float): Float {
        if (pageWidthPx <= 0f) return start.coerceIn(0f, Margins.MAX_FRACTION)
        return (start + dragPx / pageWidthPx).coerceIn(0f, Margins.MAX_FRACTION)
    }

    /** Less room than this (dp) beside the page, and the margin is pulled in over the page. */
    const val ROOM_DP = 64f

    /**
     * The fraction when the page fills the width: the finger marks where the page will end, and
     * the margin takes the rest up to the [outer] edge, as the page is fitted again after.
     */
    fun inward(left: Float, outer: Float, boundary: Float): Float {
        val page = boundary - left
        if (page <= 0f) return Margins.MAX_FRACTION
        return ((outer - boundary) / page).coerceIn(0f, Margins.MAX_FRACTION)
    }

    /** The width the pull ends on: 5 % steps, as the margin panel's slider. */
    fun snapped(fraction: Float): Float = (Math.round(fraction * 20f) / 20f).coerceIn(0f, Margins.MAX_FRACTION)

    /** True when letting go now adds (or keeps) a margin: "Release to add" rather than "Pull further". */
    fun adds(fraction: Float): Boolean = snapped(fraction) >= Margins.MIN_FRACTION - 1e-4f

    /** What letting go does. */
    fun outcome(fraction: Float, hadMargin: Boolean): Outcome = when {
        adds(fraction) -> Outcome.Add(snapped(fraction).coerceAtLeast(Margins.MIN_FRACTION))
        hadMargin -> Outcome.Remove
        else -> Outcome.Nothing
    }

    /** The label over the pull: "Margin 40 %". */
    fun percent(fraction: Float): Int = Math.round(snapped(fraction) * 100f)

    sealed interface Outcome {
        data class Add(val fraction: Float) : Outcome
        data object Remove : Outcome
        data object Nothing : Outcome
    }
}

/** How the excerpt pen catches (Margin A3): a loop drawn around it, or a rectangle dragged over it. */
enum class ExcerptShape { Loop, Rectangle }

/** A point on the page, in PDF points. */
data class PagePoint(val x: Float, val y: Float)

/**
 * The excerpt pen's loop (Margin A3): the loop is drawn as it goes and closes when the pen lifts.
 * The core cuts excerpts as rectangles, so what the loop catches is the box around it.
 */
object ExcerptLoop {
    /** Points closer than this (in PDF points) to the last one are not kept. */
    const val STEP = 1.5f

    /** Adds [p] unless it is too close to the last point. */
    fun add(points: List<PagePoint>, p: PagePoint): List<PagePoint> {
        val last = points.lastOrNull() ?: return listOf(p)
        return if (kotlin.math.abs(last.x - p.x) + kotlin.math.abs(last.y - p.y) < STEP) points else points + p
    }

    /** The area the loop catches: the box around its points; null for a loop too small to clip. */
    fun area(points: List<PagePoint>, minSize: Float = 4f): DocRect? {
        if (points.size < 3) return null
        val x0 = points.minOf { it.x }
        val x1 = points.maxOf { it.x }
        val y0 = points.minOf { it.y }
        val y1 = points.maxOf { it.y }
        if (x1 - x0 <= minSize || y1 - y0 <= minSize) return null
        return DocRect(x0, y0, x1 - x0, y1 - y0)
    }
}

/** One excerpt in a collection note (Margin A4). */
data class ExcerptEntry(
    /** The excerpt's image as a library path, or null when it has none. */
    val image: String?,
    /** The quoted text under the excerpt, its lines joined by spaces. */
    val quote: String,
    /** The PDF it came from, as named in the link (`Mechanics.pdf`). */
    val pdf: String,
    /** The page, 1-based, as in the link. */
    val page: Int,
    /** "Mechanics, p. 112": the link's label. */
    val label: String,
)

/**
 * The excerpts in a collection note, read back from what the core writes for each one: the image
 * (`![[_excerpts/Mechanics-p112-k….png]]`), the text as a quote, and the closing line
 * `> Source: [[Mechanics.pdf#page=112|Mechanics, p. 112]] ^k…`. Anything else in the note is the
 * reader's own and is left out.
 */
object ExcerptCollection {
    private val source = Regex("""^>\s*Source:\s*\[\[([^#\]|]+)#page=(\d+)(?:\|([^\]]*))?]]""")
    private val image = Regex("""^!\[\[([^\]|]+)(?:\|[^\]]*)?]]\s*$""")

    fun parse(text: String, notePath: String): List<ExcerptEntry> {
        val folder = LibraryPaths.parentOf(notePath)
        val out = mutableListOf<ExcerptEntry>()
        var img: String? = null
        val quote = mutableListOf<String>()
        for (raw in text.lines()) {
            val line = raw.trim()
            val s = source.find(line)
            if (s != null) {
                val pdf = s.groupValues[1].trim()
                val page = s.groupValues[2].toIntOrNull() ?: 0
                val label = s.groupValues[3].trim().ifEmpty { "${pdf.substringBeforeLast('.')}, p. $page" }
                out += ExcerptEntry(img, quote.joinToString(" ").trim(), pdf, page, label)
                img = null
                quote.clear()
                continue
            }
            val i = image.find(line)
            when {
                i != null -> {
                    img = resolve(folder, i.groupValues[1].trim())
                    quote.clear()
                }
                line.startsWith(">") -> quote += line.removePrefix(">").trim()
                line.isEmpty() -> Unit
                else -> {
                    // Text of the reader's own between excerpts: what came before belongs to no excerpt.
                    img = null
                    quote.clear()
                }
            }
        }
        return out
    }

    /** How many different PDFs the excerpts come from. */
    fun sources(entries: List<ExcerptEntry>): Int = entries.map { it.pdf.lowercase() }.distinct().size

    /** True when [entry] points into the PDF at [pdfPath], so tapping it turns there. */
    fun isFrom(entry: ExcerptEntry, pdfPath: String): Boolean =
        entry.pdf.equals(LibraryPaths.fileName(pdfPath), ignoreCase = true)

    /** Builds a standalone Markdown note from collected excerpts (Flow 4: "Make a note"). */
    fun toMarkdownNote(title: String, entries: List<ExcerptEntry>): String = buildString {
        appendLine("# ${title.ifBlank { "Excerpts" }}")
        appendLine()
        for (entry in entries) {
            if (!entry.image.isNullOrBlank()) {
                appendLine("![[${entry.image}]]")
            }
            if (entry.quote.isNotBlank()) {
                appendLine("> ${entry.quote}")
            }
            appendLine("> Source: [[${entry.pdf}#page=${entry.page}|${entry.label}]]")
            appendLine()
        }
    }.trimEnd() + "\n"

    /** An embed is relative to the note's folder unless it already names a path from the library root. */
    private fun resolve(folder: String, link: String): String =
        if (folder.isEmpty() || link.startsWith("$folder/")) link else LibraryPaths.join(folder, link)
}

/**
 * Flashcards from a selection (Mark A1), as the iPad writes them: `front::back` and on the next
 * line a link back to the page, in `Flashcards/<document>.md`, the deck tag on the first line, so
 * the study screens find the card.
 */
object SelectionFlashcards {
    const val FOLDER = "Flashcards"

    /** `Flashcards/Mechanics.md` for `Physics/Mechanics.pdf`. */
    fun deckPath(documentPath: String): String = LibraryPaths.join(FOLDER, "${deckName(documentPath)}.md")

    fun deckName(documentPath: String): String = LibraryPaths.fileName(documentPath).substringBeforeLast('.').ifEmpty { "Cards" }

    /** `#flashcards/Deck-name`: spaces become dashes, other marks are dropped. */
    fun tag(deck: String): String {
        val part = deck.map { if (it.isWhitespace()) '-' else it }.filter { it.isLetterOrDigit() || it == '-' || it == '_' }.joinToString("")
        return if (part.isEmpty()) "#flashcards" else "#flashcards/$part"
    }

    /** `[[Mechanics.pdf#page=112]]`. */
    fun sourceLink(documentPath: String, page: Int): String = "[[${LibraryPaths.fileName(documentPath)}#page=${page + 1}]]"

    /** One side of a card on one line, without the `::` that would split it. */
    fun clean(text: String): String = text.replace("\r", " ").replace("\n", " ").replace("::", ":").trim()

    /**
     * What to add to the end of the deck's text: the tag first for a new or empty deck, then the
     * card and its link and an empty line.
     */
    fun addition(existing: String?, deck: String, front: String, back: String, source: String): String = buildString {
        if (existing.isNullOrEmpty()) {
            append(tag(deck)).append("\n\n")
        } else if (!existing.endsWith("\n")) {
            append("\n")
        }
        append(clean(front)).append("::").append(clean(back)).append('\n')
        append(source).append("\n\n")
    }
}
