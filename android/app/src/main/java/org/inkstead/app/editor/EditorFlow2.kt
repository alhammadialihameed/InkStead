// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ink.HandwritingHeading
import org.inkstead.app.ink.OutlineItem
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.PenPreset
import kotlin.math.abs

/**
 * The pages of a notebook under the headings of its outline (flow 2, Pages A1): each top-level
 * heading opens a group at its page, and a page belongs to the last heading at or before it.
 * Pages before the first heading form a group without a title.
 */
data class PageGroup(val title: String?, val firstIndex: Int, val indices: List<Int>)

object PageGroups {
    /** Top-level, live headings in page order, then by their place on the page. */
    fun headings(pages: List<PageSummary>, outline: List<OutlineItem>): List<Pair<Int, String>> {
        val indexOf = pages.withIndex().associate { it.value.id to it.index }
        return outline
            .filter { it.parent.isEmpty() && !it.pageDeleted && it.title.isNotBlank() }
            .mapNotNull { item -> indexOf[item.pageId]?.let { Triple(it, item.y, item.title.trim()) } }
            .sortedWith(compareBy({ it.first }, { it.second }))
            .map { it.first to it.third }
    }

    /** Null when the notebook has no headings: the panel then shows the plain grid. */
    fun group(pages: List<PageSummary>, outline: List<OutlineItem>): List<PageGroup>? {
        val heads = headings(pages, outline).distinctBy { it.first }
        if (heads.isEmpty() || pages.isEmpty()) return null
        val groups = ArrayList<PageGroup>()
        if (heads.first().first > 0) groups += PageGroup(null, 0, (0 until heads.first().first).toList())
        heads.forEachIndexed { i, (start, title) ->
            val end = heads.getOrNull(i + 1)?.first ?: pages.size
            groups += PageGroup(title, start, (start until end).toList())
        }
        return groups
    }

    /**
     * The headings that group the pages: the outline's top-level ones, or, without them, the
     * largest headings found in the handwriting (flow 2, Pages A4).
     */
    fun withHandwriting(outline: List<OutlineItem>, found: List<HandwritingHeading>): List<OutlineItem> =
        if (outline.any { it.parent.isEmpty() && !it.pageDeleted }) outline
        else found.filter { it.level == 0 }.map(::asOutline)

    /** A found heading as an outline item, to open it like one. */
    fun asOutline(h: HandwritingHeading) = OutlineItem("hw-${h.pageId}-${h.y.toInt()}", h.title, h.pageId, h.y, "", "", false)

    /** The heading a page sits under, or null. */
    fun headingOf(index: Int, pages: List<PageSummary>, outline: List<OutlineItem>): String? =
        headings(pages, outline).lastOrNull { it.first <= index }?.second
}

/** "School · Page 48 of 48": the folder, then the page; a notebook at the top level shows the page only. */
object EditorContextLine {
    fun folderName(notebookPath: String): String? {
        val parent = notebookPath.substringBeforeLast('/', missingDelimiterValue = "")
        return parent.substringAfterLast('/').takeIf { it.isNotBlank() }
    }
}

/** Saved pens in the pen box: hold to reorder (flow 2, Pen settings A4). */
object PresetOrder {
    fun move(presets: List<PenPreset>, from: Int, to: Int): List<PenPreset> {
        if (from !in presets.indices) return presets
        val target = to.coerceIn(0, presets.size - 1)
        if (target == from) return presets
        val list = presets.toMutableList()
        val p = list.removeAt(from)
        list.add(target, p)
        return list
    }

    /** The slot a tile dragged by [dragPx] from [from] lands in, with tiles [stepPx] apart. */
    fun slot(from: Int, dragPx: Float, stepPx: Float, count: Int): Int {
        if (stepPx <= 0f || count <= 0) return from
        return (from + Math.round(dragPx / stepPx)).coerceIn(0, count - 1)
    }

    /** A new name for a saved pen: trimmed, at most 24 characters; null keeps the old one. */
    fun cleanName(name: String): String? = name.trim().take(24).takeIf { it.isNotEmpty() }
}

/** Page sizes the Add page summary names ("Lined, A4 portrait"). */
enum class PaperSize(val label: String, val w: Float, val h: Float) {
    A4("A4", 595.28f, 841.89f),
    Letter("Letter", 612f, 792f),
    A5("A5", 419.53f, 595.28f),
    ;

    companion object {
        /** The named size of a page and whether it stands upright; null size for others. */
        fun of(width: Float, height: Float): Pair<PaperSize?, Boolean> {
            val portrait = height >= width
            val short = minOf(width, height)
            val long = maxOf(width, height)
            val size = entries.firstOrNull { abs(it.w - short) < 3f && abs(it.h - long) < 3f }
            return size to portrait
        }
    }
}

/** What Notebook info shows (flow 2, Writing): every value is one the app has. */
data class NotebookFacts(
    val folder: String?,
    val createdMs: Long?,
    val modifiedMs: Long?,
    val pages: Int,
    val bookmarks: Int,
    val sizeBytes: Long?,
    val recordings: Int?,
    val cards: Int?,
    val path: String,
) {
    companion object {
        /** The latest change: the file's, or a page's when that is newer. */
        fun modified(fileMs: Long?, pages: List<PageSummary>): Long? {
            val page = pages.maxOfOrNull { it.modifiedMs }?.takeIf { it > 0 }
            return listOfNotNull(fileMs?.takeIf { it > 0 }, page).maxOrNull()
        }

    }
}
