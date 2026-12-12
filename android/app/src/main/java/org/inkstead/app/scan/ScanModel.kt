// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import org.inkstead.app.library.LibraryPaths
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt

/*
 * Scanning paper (flow 10, DOC-01): the pages of one scan, their crop, turn and filter, and the
 * plan for saving them. No Android imports, so all of it is tested on the JVM.
 */

enum class ScanMode { Document, Whiteboard, Book }

enum class ScanFilter { Original, Colour, Greyscale, BlackAndWhite }

/** A point in a photo, as a fraction of its width and height (0 to 1). */
data class ScanPoint(val x: Float, val y: Float)

/**
 * The crop of a page: four corners in the photo, clockwise from the top left (top left, top right,
 * bottom right, bottom left). Any four-sided shape; saving straightens it into a rectangle.
 */
data class ScanQuad(val corners: List<ScanPoint>) {
    init {
        require(corners.size == 4) { "a crop has four corners" }
    }

    val isWhole: Boolean get() = this == WHOLE

    /** Moves corner [index] to ([x], [y]), kept inside the photo. */
    fun move(index: Int, x: Float, y: Float): ScanQuad =
        ScanQuad(corners.mapIndexed { i, p -> if (i == index) ScanPoint(x.coerceIn(0f, 1f), y.coerceIn(0f, 1f)) else p })

    companion object {
        /** The whole photo: what "Whole photo" sets, and where a page starts without found edges. */
        val WHOLE = ScanQuad(listOf(ScanPoint(0f, 0f), ScanPoint(1f, 0f), ScanPoint(1f, 1f), ScanPoint(0f, 1f)))
    }
}

/**
 * One scanned page: the photo on disk ([file], [photoWidth] by [photoHeight] pixels, upright), the
 * crop, a turn in quarter turns clockwise (0, 90, 180, 270) and the filter. [id] stays with the
 * page while it moves.
 */
data class ScanPage(
    val id: Long,
    val file: String,
    val photoWidth: Int,
    val photoHeight: Int,
    val quad: ScanQuad = ScanQuad.WHOLE,
    val rotation: Int = 0,
    val filter: ScanFilter = ScanFilter.Original,
    val whiteboard: Boolean = false,
) {
    /** Turned a quarter to the left, as Rotate does (Main: one press is 270° clockwise). */
    fun rotatedLeft(): ScanPage = copy(rotation = (rotation + 270) % 360)
}

/** The edits of the review screen as pure functions on the page list. */
object ScanPages {
    /** Moves the page at [from] to [to] (drag in the strip, or Move up / Move down). Out of range: unchanged. */
    fun move(pages: List<ScanPage>, from: Int, to: Int): List<ScanPage> {
        if (from !in pages.indices || to !in pages.indices || from == to) return pages
        val out = pages.toMutableList()
        val page = out.removeAt(from)
        out.add(to, page)
        return out
    }

    fun delete(pages: List<ScanPage>, index: Int): List<ScanPage> =
        if (index in pages.indices) pages.filterIndexed { i, _ -> i != index } else pages

    /** Retake: the new photo takes the old page's place and keeps its filter; crop and turn start again. */
    fun retake(pages: List<ScanPage>, index: Int, photo: ScanPage): List<ScanPage> =
        if (index in pages.indices) pages.mapIndexed { i, p -> if (i == index) photo.copy(filter = p.filter) else p } else pages

    /** "Use for all pages": every page gets [filter]. */
    fun filterAll(pages: List<ScanPage>, filter: ScanFilter): List<ScanPage> = pages.map { it.copy(filter = filter) }

    /** The page to show after deleting [index] from a list that had [count] pages. */
    fun selectionAfterDelete(index: Int, count: Int): Int = index.coerceAtMost(count - 2).coerceAtLeast(0)
}

/** Straightening a crop: the size of the page it makes, and the corners for a perspective transform. */
object CropMath {
    /**
     * The pixel size of the straightened page: the longer of the two edges each way, so nothing is
     * squeezed. A turn of 90 or 270 swaps them.
     */
    fun outputSize(quad: ScanQuad, photoWidth: Int, photoHeight: Int, rotation: Int = 0): Pair<Int, Int> {
        val p = quad.corners.map { ScanPoint(it.x * photoWidth, it.y * photoHeight) }
        fun len(a: ScanPoint, b: ScanPoint) = hypot((a.x - b.x).toDouble(), (a.y - b.y).toDouble())
        val w = maxOf(len(p[0], p[1]), len(p[3], p[2])).roundToInt().coerceAtLeast(1)
        val h = maxOf(len(p[0], p[3]), len(p[1], p[2])).roundToInt().coerceAtLeast(1)
        return if (rotation % 180 == 0) w to h else h to w
    }

    /** The four corners in photo pixels, x and y one after the other, for `Matrix.setPolyToPoly`. */
    fun sourcePoints(quad: ScanQuad, photoWidth: Int, photoHeight: Int): FloatArray =
        quad.corners.flatMap { listOf(it.x * photoWidth, it.y * photoHeight) }.toFloatArray()

    /** The corners of the straightened page, in the same order as [sourcePoints]. */
    fun targetPoints(width: Int, height: Int): FloatArray =
        floatArrayOf(0f, 0f, width.toFloat(), 0f, width.toFloat(), height.toFloat(), 0f, height.toFloat())

    /**
     * Fits [width] by [height] into at most [maxSide] on the long side, keeping the shape. Saving
     * keeps about 200 dpi on a letter page, so scans stay small.
     */
    fun fit(width: Int, height: Int, maxSide: Int): Pair<Int, Int> {
        val long = maxOf(width, height)
        if (long <= maxSide) return width to height
        val k = maxSide.toFloat() / long
        return (width * k).roundToInt().coerceAtLeast(1) to (height * k).roundToInt().coerceAtLeast(1)
    }

    /** True when the corners make a shape that can be straightened: convex, and not too small. */
    fun usable(quad: ScanQuad): Boolean {
        val c = quad.corners
        var sign = 0
        for (i in 0 until 4) {
            val a = c[i]
            val b = c[(i + 1) % 4]
            val d = c[(i + 2) % 4]
            val cross = (b.x - a.x) * (d.y - b.y) - (b.y - a.y) * (d.x - b.x)
            if (cross == 0f) return false
            val s = if (cross > 0) 1 else -1
            if (sign == 0) sign = s else if (s != sign) return false
        }
        var area = 0f
        for (i in 0 until 4) {
            val a = c[i]
            val b = c[(i + 1) % 4]
            area += a.x * b.y - b.x * a.y
        }
        return kotlin.math.abs(area) / 2 >= MIN_AREA
    }

    /** A crop smaller than this share of the photo is a slip of the finger. */
    const val MIN_AREA = 0.02f
}

/** Where a scan was started, which decides what saving offers first. */
sealed interface ScanOrigin {
    /** New › Scan in a library folder ("" is All notes). */
    data class Library(val folder: String) : ScanOrigin

    /** Scan in a notebook's page menu: the pages go into this notebook. */
    data class Notebook(val notebookId: String, val path: String, val title: String, val pageCount: Int) : ScanOrigin
}

/** Where saving puts the pages (Save A1). */
enum class ScanDestination { Pdf, NotebookPages, NoteAttachment }

/** Where pages go in an existing notebook (Main: Insert, At the end or At the start). */
enum class InsertAt { End, Start }

/** What the Save scan sheet holds. */
data class SaveForm(
    val destination: ScanDestination,
    val name: String,
    val folder: String,
    val recognize: Boolean,
    val insertAt: InsertAt = InsertAt.End,
    /** Note attachment: the note the PDF goes into. */
    val notePath: String? = null,
    /** Selected OCR language tags (empty means Automatic). */
    val languages: List<String> = emptyList(),
)

/** The save plan: names, paths and the words the sheet shows. */
object ScanSave {
    /** A name for the scan when nothing better is known: "Scan" and the date, as the iPad does. */
    fun defaultName(prefix: String, date: String): String = "$prefix $date"

    /** The file name the scan gets, without the ending; null while the name is empty. */
    fun fileStem(name: String): String? = LibraryPaths.cleanName(name)

    /** The path line under the folder ("School/Lab 4 worksheet.pdf"). */
    fun pathLine(form: SaveForm, notebookTitle: String? = null): String {
        val stem = fileStem(form.name) ?: ""
        return when (form.destination) {
            ScanDestination.Pdf -> LibraryPaths.join(form.folder, "$stem.pdf")
            ScanDestination.NotebookPages -> notebookTitle ?: LibraryPaths.join(form.folder, stem)
            ScanDestination.NoteAttachment -> LibraryPaths.join(form.notePath?.let(LibraryPaths::parentOf) ?: form.folder, "$stem.pdf")
        }
    }

    /** What the save button can do now; the reason it cannot, when it cannot. */
    fun problem(form: SaveForm, pageCount: Int, intoNotebook: Boolean): SaveProblem? = when {
        pageCount == 0 -> SaveProblem.NoPages
        form.destination == ScanDestination.NoteAttachment && form.notePath == null -> SaveProblem.NoNote
        form.destination == ScanDestination.NotebookPages && intoNotebook -> null
        fileStem(form.name) == null -> SaveProblem.NoName
        else -> null
    }

    /**
     * How many saved pages are read right after saving: every notebook page when Recognize text is
     * on and the build reads pictures, else none (the background queue reads them later where it
     * can). PDFs are read by the reader's own bar, so they count none here.
     */
    fun picturesReadAtSave(destination: ScanDestination, recognize: Boolean, readerAvailable: Boolean, pageCount: Int): Int =
        if (destination == ScanDestination.NotebookPages && recognize && readerAvailable) pageCount else 0

    /** Main: about 5 seconds a page on a tablet. */
    fun ocrSeconds(pageCount: Int): Int = SECONDS_PER_PAGE * pageCount

    /** The pages an insert makes in a notebook of [notebookPages] pages, counted from 1 ("Pages 49 to 52"). */
    fun insertedRange(notebookPages: Int, count: Int, at: InsertAt): IntRange =
        if (at == InsertAt.Start) 1..count else (notebookPages + 1)..(notebookPages + count)

    /** Where the new pages go, counted from 0, in a notebook of [notebookPages] pages. */
    fun insertIndex(notebookPages: Int, at: InsertAt): Int = if (at == InsertAt.Start) 0 else notebookPages

    /** The Markdown that embeds the attached PDF, on a line of its own after [text]. */
    fun embedAtEnd(text: String, fileName: String): String {
        val embed = "![[$fileName]]"
        val base = text.trimEnd('\n')
        return if (base.isEmpty()) "$embed\n" else "$base\n\n$embed\n"
    }

    const val SECONDS_PER_PAGE = 5
}

enum class SaveProblem { NoPages, NoName, NoNote }

/**
 * Text recognition while a scan is open (Result A2): how far it is, and what the bar says.
 * [done] pages of [total] are ready; [running] is false while paused or finished.
 */
data class OcrState(
    val done: Int,
    val total: Int,
    val running: Boolean,
    val paused: Boolean = false,
    /** Pages that could not be read and were skipped (they no longer count in [total]). */
    val skipped: Int = 0,
    /** True when recognition paused automatically because the device battery is low. */
    val pausedForLowBattery: Boolean = false,
) {
    val finished: Boolean get() = total > 0 && done >= total

    /** The page being recognized now, counted from 1 ("Recognizing text · page 2 of 4"). */
    val current: Int get() = minOf(done + 1, total)

    /** From 0 to 1, with half a page for the one under way. */
    val fraction: Float get() = if (total <= 0) 0f else ((done + if (running && !paused && !finished) 0.5f else 0f) / total).coerceIn(0f, 1f)
}

/**
 * When the reader offers "This looks like a scan. Recognize text?" (Result A1): a PDF whose first
 * pages have no text of their own and that was not recognized yet, unless the person said Not now.
 */
object ScanBarRule {
    /** How many pages from the start are checked for text of their own. */
    const val SAMPLE = 3

    fun asks(
        sampledPages: Int,
        pagesWithText: Int,
        ocrDone: Int,
        dismissed: Boolean,
        enabled: Boolean = true,
    ): Boolean = enabled && !dismissed && sampledPages > 0 && pagesWithText == 0 && ocrDone == 0
}

/** One shutter latch per scan, including trips to review. A missed detection is
 * not evidence of movement. Compare to the first frame to catch slow drift. */
internal class ScanStability {
    private var anchor: ScanQuad? = null
    private var taken: ScanQuad? = null
    private var awaitingReference = false
    private var since = 0L
    private var previous = 0L
    private var moved = 0

    private fun distance(a: ScanQuad, b: ScanQuad) = a.corners.zip(b.corners).maxOf { (p, q) ->
        maxOf(abs(p.x - q.x), abs(p.y - q.y))
    }

    fun captured(quad: ScanQuad?) {
        taken = quad
        // A manual shot may precede the first usable analysis frame.
        awaitingReference = quad == null
        reset()
    }

    fun reset() {
        anchor = null
        moved = 0
    }

    fun ready(quad: ScanQuad?, sharp: Boolean, now: Long): Boolean {
        if (now - previous > 400) reset()
        previous = now
        if (quad == null) {
            reset()
            return false
        }
        if (awaitingReference) captured(quad)
        taken?.let {
            moved = if (distance(it, quad) > 0.065f) moved + 1 else 0
            if (moved < 2) return false
            taken = null
        }
        if (!sharp) {
            reset()
            return false
        }
        val start = anchor
        if (start == null || distance(start, quad) > 0.015f) {
            anchor = quad
            since = now
            return false
        }
        return now - since >= 900
    }

    val waitingForMovement get() = awaitingReference || taken != null
}

internal fun ScanQuad.splitAt(t: Float): List<ScanQuad> {
    val (a, b, c, d) = corners
    fun between(p: ScanPoint, q: ScanPoint) = ScanPoint(p.x + (q.x - p.x) * t, p.y + (q.y - p.y) * t)
    val top = between(a, b)
    val bottom = between(d, c)
    return listOf(ScanQuad(listOf(a, top, bottom, d)), ScanQuad(listOf(top, b, c, bottom)))
}
