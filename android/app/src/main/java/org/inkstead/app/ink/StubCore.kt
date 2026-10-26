// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import java.util.concurrent.atomic.AtomicLong
import kotlin.math.hypot

/**
 * An in-memory stand-in for the Rust core, used when the native library is not packaged (and in
 * tests). It follows the same contract, with simpler geometry, and keeps nothing on disk: the
 * library starts empty on every launch.
 */
class StubCore : InkCore {
    override val isNative: Boolean = false
    override val version: String = STUB_VERSION

    private val libraries = HashMap<String, StubLibrary>()

    @Synchronized
    override fun openLibrary(path: String, deviceId: String?): InkLibraryHandle =
        libraries.getOrPut(path) { StubLibrary() }

    override fun newDeviceId(): String = "d-stub-${ids.incrementAndGet()}"

    override fun strokeOutline(style: StrokeStyle, points: List<InkPoint>): FloatArray =
        Geometry.simpleOutline(style, points)

    override fun builtinTemplates(): List<String> = listOf("blank", "lined", "dotted", "grid")

    companion object {
        const val STUB_VERSION = "0.0.0"
        internal val ids = AtomicLong()
        internal fun newId(prefix: String) = "$prefix-${ids.incrementAndGet()}"
    }
}

private class StubLibrary : InkLibraryHandle {
    private val notebooks = LinkedHashMap<String, StubNotebook>()
    private var presets: List<PenPreset> = PenDefaults.presets

    @Synchronized
    override fun listNotebooks(): List<NotebookInfo> =
        notebooks.values.map { it.info() }.sortedByDescending { it.modifiedMs }

    @Synchronized
    override fun createNotebook(title: String): NotebookInfo {
        val nb = StubNotebook(StubCore.newId("n"), title)
        notebooks[nb.id] = nb
        return nb.info()
    }

    @Synchronized
    override fun openNotebook(id: String): InkNotebookHandle =
        notebooks[id] ?: throw NoSuchElementException("No notebook $id")

    @Synchronized
    override fun penPresets(): List<PenPreset> = presets

    @Synchronized
    override fun setPenPresets(presets: List<PenPreset>) {
        this.presets = presets.take(PenDefaults.MAX_PRESETS)
    }
}

private class StubNotebook(override val id: String, override val title: String) : InkNotebookHandle {
    private val pages = ArrayList<StubPage>()
    private var modified = System.currentTimeMillis()

    init {
        pages += StubPage(StubCore.newId("p"), "lined")
    }

    fun info() = NotebookInfo(id, title, modified)

    private fun touch() {
        modified = System.currentTimeMillis()
    }

    private fun find(pageId: String) = pages.firstOrNull { it.id == pageId }
        ?: throw NoSuchElementException("No page $pageId")

    @Synchronized
    override fun pages(): List<PageSummary> = pages.mapIndexed { i, p -> p.summary(i) }

    @Synchronized
    override fun addPage(at: Int, template: String): PageSummary {
        val page = StubPage(StubCore.newId("p"), template)
        val index = at.coerceIn(0, pages.size)
        pages.add(index, page)
        touch()
        return page.summary(index)
    }

    @Synchronized
    override fun movePage(from: Int, to: Int) {
        require(from in pages.indices) { "No page at $from" }
        val page = pages.removeAt(from)
        pages.add(to.coerceIn(0, pages.size), page)
        touch()
    }

    @Synchronized
    override fun duplicatePage(pageId: String): PageSummary {
        val source = find(pageId)
        val copy = StubPage(StubCore.newId("p"), source.template)
        copy.bookmarked = source.bookmarked
        copy.copyStrokesFrom(source)
        val index = pages.indexOf(source) + 1
        pages.add(index, copy)
        touch()
        return copy.summary(index)
    }

    @Synchronized
    override fun deletePage(pageId: String) {
        pages.remove(find(pageId))
        // A notebook always has at least one page (PAG-08).
        if (pages.isEmpty()) pages += StubPage(StubCore.newId("p"), "lined")
        touch()
    }

    @Synchronized
    override fun setTemplate(pageId: String, template: String) {
        find(pageId).template = template
        touch()
    }

    @Synchronized
    override fun setBookmark(pageId: String, bookmarked: Boolean) {
        find(pageId).bookmarked = bookmarked
        touch()
    }

    @Synchronized
    override fun openPage(pageId: String): InkPageHandle = find(pageId).also { it.notebook = this }

    @Synchronized
    override fun pageSvg(pageId: String): String = find(pageId).svg()

    @Synchronized
    fun indexOf(page: StubPage): Int = pages.indexOf(page)
}

private class StubStroke(val view: StrokeView, val points: List<InkPoint>)

private class StubPage(val id: String, var template: String) : InkPageHandle {
    var bookmarked = false
    var notebook: StubNotebook? = null
    private var modified = System.currentTimeMillis()
    private val strokes = LinkedHashMap<String, StubStroke>()

    /** One undo step: what it removed and what it added. */
    private class Step(val removed: List<StubStroke>, val added: List<StubStroke>)

    private val undoStack = ArrayDeque<Step>()
    private val redoStack = ArrayDeque<Step>()

    fun summary(index: Int) = PageSummary(
        id, index, template, PenDefaults.A4_WIDTH, PenDefaults.A4_HEIGHT, bookmarked, modified,
    )

    @Synchronized
    fun copyStrokesFrom(other: StubPage) {
        for (s in other.snapshot()) {
            val copy = makeStroke(s.view.style, s.points)
            strokes[copy.view.id] = copy
        }
    }

    @Synchronized
    fun snapshot(): List<StubStroke> = strokes.values.toList()

    // Not synchronized on the page: it takes the notebook's lock, and the notebook may already
    // hold its own while it calls into a page.
    override fun summary(): PageSummary = summary(notebook?.indexOf(this) ?: 0)

    @Synchronized
    override fun strokes(): List<StrokeView> = strokes.values.map { it.view }

    @Synchronized
    override fun addStroke(style: StrokeStyle, points: List<InkPoint>): StrokeView {
        require(points.isNotEmpty()) { "A stroke needs at least one point" }
        val stroke = makeStroke(style, points)
        apply(Step(removed = emptyList(), added = listOf(stroke)))
        return stroke.view
    }

    @Synchronized
    override fun eraseStrokesAt(path: List<InkPoint>, radius: Float): PageChange {
        val hit = strokes.values.filter { Geometry.pathTouchesOutline(path, radius, it.view.outline, it.view.bbox) }
        return apply(Step(removed = hit, added = emptyList()))
    }

    @Synchronized
    override fun erasePartial(path: List<InkPoint>, radius: Float): PageChange {
        val removed = ArrayList<StubStroke>()
        val added = ArrayList<StubStroke>()
        for (s in strokes.values) {
            if (!Geometry.pathTouchesOutline(path, radius, s.view.outline, s.view.bbox)) continue
            val reach = radius + s.view.style.width / 2
            val keep = s.points.map { p -> distanceToPath(p.x, p.y, path) > reach }
            removed += s
            var run = ArrayList<InkPoint>()
            for (i in s.points.indices) {
                if (keep[i]) {
                    run += s.points[i]
                } else {
                    if (run.size >= 2) added += makeStroke(s.view.style, run)
                    run = ArrayList()
                }
            }
            if (run.size >= 2) added += makeStroke(s.view.style, run)
        }
        return apply(Step(removed, added))
    }

    private fun distanceToPath(x: Float, y: Float, path: List<InkPoint>): Float {
        if (path.size == 1) return hypot(path[0].x - x, path[0].y - y)
        var best = Float.MAX_VALUE
        for (i in 1 until path.size) {
            best = minOf(best, Geometry.distanceToSegment(x, y, path[i - 1].x, path[i - 1].y, path[i].x, path[i].y))
        }
        return best
    }

    @Synchronized
    override fun selectLasso(polygon: FloatArray): List<String> = strokes.values.filter { s ->
        val inside = s.points.count { Geometry.pointInPolygon(it.x, it.y, polygon) }
        inside >= 0.6f * s.points.size
    }.map { it.view.id }

    @Synchronized
    override fun transform(ids: List<String>, m: Affine): PageChange {
        val targets = ids.mapNotNull { strokes[it] }
        val moved = targets.map { s ->
            val pts = s.points.map { it.copy(x = m.mapX(it.x, it.y), y = m.mapY(it.x, it.y)) }
            val scale = kotlin.math.sqrt(kotlin.math.abs(m.a * m.d - m.b * m.c))
            val style = s.view.style.copy(width = s.view.style.width * scale)
            makeStroke(style, pts, id = s.view.id)
        }
        return apply(Step(targets, moved))
    }

    @Synchronized
    override fun delete(ids: List<String>): PageChange = apply(Step(ids.mapNotNull { strokes[it] }, emptyList()))

    @Synchronized
    override fun undo(): PageChange {
        val step = undoStack.removeLastOrNull() ?: return PageChange.None
        redoStack.addLast(step)
        return replace(remove = step.added, add = step.removed)
    }

    @Synchronized
    override fun redo(): PageChange {
        val step = redoStack.removeLastOrNull() ?: return PageChange.None
        undoStack.addLast(step)
        return replace(remove = step.removed, add = step.added)
    }

    @Synchronized
    override fun canUndo(): Boolean = undoStack.isNotEmpty()

    @Synchronized
    override fun canRedo(): Boolean = redoStack.isNotEmpty()

    override fun save() = Unit

    private fun apply(step: Step): PageChange {
        if (step.removed.isEmpty() && step.added.isEmpty()) return PageChange.None
        undoStack.addLast(step)
        redoStack.clear()
        return replace(remove = step.removed, add = step.added)
    }

    private fun replace(remove: List<StubStroke>, add: List<StubStroke>): PageChange {
        remove.forEach { strokes.remove(it.view.id) }
        add.forEach { strokes[it.view.id] = it }
        modified = System.currentTimeMillis()
        return PageChange(added = add.map { it.view }, removed = remove.map { it.view.id })
    }

    private fun makeStroke(style: StrokeStyle, points: List<InkPoint>, id: String = StubCore.newId("s")): StubStroke {
        val outline = Geometry.simpleOutline(style, points)
        val bbox = Geometry.boundsOf(outline) ?: InkRect(points[0].x, points[0].y, 0f, 0f)
        return StubStroke(StrokeView(id, style, bbox, outline, PenDefaults.opacity(style.tool)), points)
    }

    @Synchronized
    fun svg(): String {
        val w = PenDefaults.A4_WIDTH
        val h = PenDefaults.A4_HEIGHT
        val body = StringBuilder()
        val ordered = strokes.values.sortedBy { if (it.view.style.tool == PenTool.Highlighter) 0 else 1 }
        for (s in ordered) {
            val o = s.view.outline
            if (o.size < 6) continue
            body.append("<path d=\"M").append(o[0]).append(' ').append(o[1])
            var i = 2
            while (i + 1 < o.size) {
                body.append(" L").append(o[i]).append(' ').append(o[i + 1])
                i += 2
            }
            val rgb = s.view.style.color.take(7)
            body.append(" Z\" fill=\"").append(rgb).append("\" fill-opacity=\"").append(s.view.opacity).append("\"/>")
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 $w $h\">$body</svg>"
    }
}
