// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * The strokes of the page on screen, kept in step with the core through [PageChange]s. Used on
 * the main thread only; the renderer gets immutable snapshots.
 */
class PageScene {
    var summary: PageSummary? = null
        private set

    private val strokes = LinkedHashMap<String, StrokeView>()

    /** Bumped on every change, so the view knows when to rebuild its snapshot. */
    var version: Int = 0
        private set

    val size: Int get() = strokes.size

    fun reset(summary: PageSummary, list: List<StrokeView>) {
        this.summary = summary
        strokes.clear()
        list.forEach { strokes[it.id] = it }
        version++
    }

    fun updateSummary(summary: PageSummary) {
        this.summary = summary
        version++
    }

    fun apply(change: PageChange) {
        if (change.isEmpty) return
        change.removed.forEach { strokes.remove(it) }
        change.added.forEach { strokes[it.id] = it }
        version++
    }

    operator fun get(id: String): StrokeView? = strokes[id]

    /** Drawing order: highlights under everything else (PEN-07), otherwise oldest first. */
    fun renderOrder(): List<StrokeView> {
        val out = ArrayList<StrokeView>(strokes.size)
        strokes.values.filterTo(out) { it.style.tool == PenTool.Highlighter }
        strokes.values.filterTo(out) { it.style.tool != PenTool.Highlighter }
        return out
    }

    fun boundsOf(ids: Collection<String>): InkRect? = InkRect.unionOf(ids.mapNotNull { strokes[it]?.bbox })

    /** Strokes the whole-stroke eraser would take along [path]; a preview only. */
    fun hitBy(path: List<InkPoint>, radius: Float): Set<String> =
        strokes.values.filter { Geometry.pathTouchesOutline(path, radius, it.outline, it.bbox) }.mapTo(HashSet()) { it.id }
}
