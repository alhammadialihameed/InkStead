// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkRect

// Page flow (PAG-09, #198, #199): how a notebook's pages follow each other. Vertical: below
// each other, scrolling continuously. Horizontal: side by side, one page at a time like a book;
// in a right-to-left notebook the next page is on the left. The layout and where a swipe comes to
// rest are the core's; without its bindings the stub below follows the same rules.

/** How a notebook's pages follow each other; a notebook setting that syncs. */
enum class FlowDirection(val stored: String) {
    Vertical("vertical"),
    Horizontal("horizontal"),
}

/** Where the pages of a notebook sit, in pt from the flow's top left. "Along" is down, or across in a row. */
interface NotebookPageFlow {
    val slots: List<InkRect>
    val width: Float
    val height: Float

    /** Side by side (the horizontal page flow). */
    val isRow: Boolean

    /** The page a view from [start], [length] long along the flow, is on. */
    fun pageAt(start: Float, length: Float): Int

    /** The pages to draw: within [margin] of the view. */
    fun near(start: Float, length: Float, margin: Float): IntRange

    /** Where a view [length] long rests on [page]: centred when it fits, else as close to [start] as the page allows. */
    fun rest(page: Int, start: Float, length: Float): Float

    /**
     * Where a swipe that lifts at [start], would glide on to [projected] and moves at [speed]
     * views per second comes to rest: the page and the view's start. One page at a time.
     */
    fun settle(from: Int, start: Float, projected: Float, length: Float, speed: Float): Pair<Int, Float>
}

object PageFlows {
    /** The layout: the core's when its bindings are there. */
    fun layout(sizes: List<Pair<Float, Float>>, direction: FlowDirection, rightToLeft: Boolean): NotebookPageFlow =
        PageTouches.factory?.pageFlow(sizes, direction == FlowDirection.Horizontal, rightToLeft)
            ?: StubPageFlow(sizes, GAP_PT, direction == FlowDirection.Horizontal, rightToLeft)

    /** The notebook's page flow; vertical when it can't be read. */
    fun direction(notebook: InkNotebookHandle): FlowDirection =
        runCatching { PageTouches.factory?.flowDirection(notebook) ?: (notebook as? FlowSetting)?.pageFlow }.getOrNull() ?: FlowDirection.Vertical

    fun setDirection(notebook: InkNotebookHandle, direction: FlowDirection) {
        if (PageTouches.factory?.setFlowDirection(notebook, direction) == true) return
        (notebook as? FlowSetting)?.pageFlow = direction
    }

    /** The gap between pages (PAG-09: 8 pt). */
    const val GAP_PT = 8f
}

/** A notebook that keeps its page flow itself (the stub's). */
interface FlowSetting {
    var pageFlow: FlowDirection
}

/** The core's page flow rules in Kotlin, for builds without the core. */
class StubPageFlow(sizes: List<Pair<Float, Float>>, gap: Float, override val isRow: Boolean, rightToLeft: Boolean) : NotebookPageFlow {
    override val slots: List<InkRect>
    override val width: Float
    override val height: Float
    private val backwards = isRow && rightToLeft

    init {
        val across = if (isRow) sizes.maxOfOrNull { it.second } ?: 0f else sizes.maxOfOrNull { it.first } ?: 0f
        var along = 0f
        val out = ArrayList<InkRect>(sizes.size)
        sizes.forEachIndexed { k, (w, h) ->
            if (k > 0) along += gap
            out += if (isRow) InkRect(along, (across - h) / 2, w, h) else InkRect((across - w) / 2, along, w, h)
            along += if (isRow) w else h
        }
        slots = if (backwards) out.map { InkRect(along - it.x - it.width, it.y, it.width, it.height) } else out
        width = if (isRow) along else across
        height = if (isRow) across else along
    }

    private fun span(k: Int): Pair<Float, Float> = slots[k].let { if (isRow) it.x to it.right else it.y to it.bottom }

    override fun pageAt(start: Float, length: Float): Int {
        val middle = start + length / 2
        val found = if (backwards) slots.indices.firstOrNull { middle > span(it).first } else slots.indices.firstOrNull { middle < span(it).second }
        return found ?: (slots.size - 1).coerceAtLeast(0)
    }

    override fun near(start: Float, length: Float, margin: Float): IntRange {
        val close = slots.indices.filter { span(it).second > start - margin && span(it).first < start + length + margin }
        if (close.isNotEmpty()) return close.first()..close.last()
        if (slots.isEmpty()) return IntRange.EMPTY
        val k = pageAt(start, length)
        return k..k
    }

    override fun rest(page: Int, start: Float, length: Float): Float {
        if (slots.isEmpty()) return start
        val (lo, hi) = span(page.coerceIn(0, slots.size - 1))
        return if (hi - lo <= length) (lo + hi - length) / 2 else start.coerceIn(lo, hi - length)
    }

    override fun settle(from: Int, start: Float, projected: Float, length: Float, speed: Float): Pair<Int, Float> {
        if (slots.isEmpty()) return 0 to start
        val k = from.coerceIn(0, slots.size - 1)
        val (lo, hi) = span(k)
        val middle = start + length / 2
        val pulled = length * 0.01f
        val forward = speed > -FLICK && (middle > hi || (speed >= FLICK && start > rest(k, Float.MAX_VALUE, length) + pulled))
        val back = speed < FLICK && (middle < lo || (speed <= -FLICK && start < rest(k, -Float.MAX_VALUE, length) - pulled))
        var step = if (forward == back) 0 else if (forward) 1 else -1
        if (backwards) step = -step
        val page = (k + step).coerceIn(0, slots.size - 1)
        return page to rest(page, if (page == k) projected else start, length)
    }

    private companion object {
        const val FLICK = 0.3f
    }
}
