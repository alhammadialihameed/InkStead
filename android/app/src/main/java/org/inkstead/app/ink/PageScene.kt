// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * The strokes of the page on screen, kept in step with the core through [PageChange]s. Used on
 * the main thread only; the renderer gets immutable snapshots.
 *
 * With a canvas (M4) it also holds the page's objects and the notebook's layers, and
 * [renderItems] gives everything in drawing order: layer by layer, and within a layer by the
 * shared z-order of strokes and objects (PAG-19).
 */
class PageScene {
    var summary: PageSummary? = null
        private set

    private val strokes = LinkedHashMap<String, StrokeView>()
    private val objects = LinkedHashMap<String, CanvasObject>()

    /** The notebook's layers as seen from this page, bottom first; empty without a canvas. */
    var layers: List<LayerInfo> = emptyList()
        private set

    /** Bumped on every change, so the view knows when to rebuild its snapshot. */
    var version: Int = 0
        private set

    val size: Int get() = strokes.size

    val objectCount: Int get() = objects.size

    fun reset(summary: PageSummary, list: List<StrokeView>, objectList: List<CanvasObject> = emptyList()) {
        this.summary = summary
        strokes.clear()
        list.forEach { strokes[it.id] = it }
        objects.clear()
        objectList.forEach { objects[it.id] = it }
        version++
    }

    fun updateSummary(summary: PageSummary) {
        this.summary = summary
        version++
    }

    /** Sets the layers, bottom to top by [LayerInfo.order]; deleted ones are dropped. */
    fun setLayers(list: List<LayerInfo>) {
        layers = list.filter { !it.isDeleted }.sortedBy { it.order }
        version++
    }

    fun apply(change: PageChange) {
        if (change.isEmpty) return
        change.removed.forEach { strokes.remove(it) }
        change.added.forEach { strokes[it.id] = it }
        change.removedObjects.forEach { objects.remove(it) }
        change.addedObjects.forEach { objects[it.id] = it }
        version++
    }

    /** Replaces one object in place, for edits made without an undo step (text being typed). */
    fun putObject(o: CanvasObject) {
        objects[o.id] = o
        version++
    }

    operator fun get(id: String): StrokeView? = strokes[id]

    fun objectOf(id: String): CanvasObject? = objects[id]

    fun objects(): List<CanvasObject> = objects.values.toList()

    fun strokes(): List<StrokeView> = strokes.values.toList()

    /** Drawing order: highlights under everything else (PEN-07), otherwise oldest first. */
    fun renderOrder(): List<StrokeView> {
        val out = ArrayList<StrokeView>(strokes.size)
        strokes.values.filterTo(out) { it.style.tool == PenTool.Highlighter }
        strokes.values.filterTo(out) { it.style.tool != PenTool.Highlighter }
        return out
    }

    /** One layer's content in drawing order ([order] holds [StrokeView]s and [CanvasObject]s). */
    class LayerItems(val layer: LayerInfo?, val order: List<Any>)

    /**
     * Everything to draw, layer by layer from the bottom. Items in a layer the scene does not
     * know (or with no layer, from an older file) go into the bottom layer (PEN-20). Hidden
     * layers are left out. Highlights stay under the ink of their layer (PEN-07).
     */
    fun renderItems(): List<LayerItems> {
        if (layers.isEmpty()) return listOf(LayerItems(null, ordered(strokes.values, objects.values)))
        val known = layers.map { it.id }.toSet()
        val bottom = layers.first().id
        fun layerOf(id: String) = if (id in known) id else bottom
        return layers.filter { it.shown }.map { layer ->
            LayerItems(layer, ordered(strokes.values.filter { layerOf(it.layer) == layer.id }, objects.values.filter { layerOf(it.layer) == layer.id }))
        }
    }

    private fun ordered(s: Collection<StrokeView>, o: Collection<CanvasObject>): List<Any> {
        // Stable sort: items without a z (M1 files) keep their file order.
        val sorted = (s.map { it.z to it as Any } + o.map { it.z to it as Any }).sortedBy { it.first }.map { it.second }
        val out = ArrayList<Any>(sorted.size)
        sorted.filterTo(out) { it is StrokeView && it.style.tool == PenTool.Highlighter }
        sorted.filterTo(out) { !(it is StrokeView && it.style.tool == PenTool.Highlighter) }
        return out
    }

    /** Ids of strokes and objects in hidden or locked layers, which tools leave alone. */
    fun untouchable(): Set<String> {
        if (layers.isEmpty()) return emptySet()
        val blocked = layers.filter { !it.shown || it.locked }.map { it.id }.toSet()
        if (blocked.isEmpty()) return emptySet()
        val bottom = layers.first().id
        val known = layers.map { it.id }.toSet()
        fun layerOf(id: String) = if (id in known) id else bottom
        return (strokes.values.filter { layerOf(it.layer) in blocked }.map { it.id } + objects.values.filter { layerOf(it.layer) in blocked }.map { it.id }).toSet()
    }

    fun boundsOf(ids: Collection<String>): InkRect? =
        InkRect.unionOf(ids.mapNotNull { strokes[it]?.bbox ?: objects[it]?.visualBounds })

    /** Everything on the page, or null when it is empty. */
    fun contentBounds(): InkRect? = InkRect.unionOf(strokes.values.map { it.bbox } + objects.values.map { it.visualBounds })

    /** Strokes the whole-stroke eraser would take along [path]; a preview only. */
    fun hitBy(path: List<InkPoint>, radius: Float): Set<String> {
        val skip = untouchable()
        return strokes.values.filter { it.id !in skip && Geometry.pathTouchesOutline(path, radius, it.outline, it.bbox) }.mapTo(HashSet()) { it.id }
    }

    /** The topmost object under ([x], [y]) in a shown layer, or null. */
    fun objectAt(x: Float, y: Float, slop: Float = 0f): CanvasObject? {
        val hidden = layers.filter { !it.shown }.map { it.id }.toSet()
        return objects.values.filter { it.layer !in hidden && it.visualBounds.inset(-slop).contains(x, y) }.maxByOrNull { it.z }
    }

    /** The topmost tape stroke under ([x], [y]), for opening and closing it (PEN-22). */
    fun tapeAt(x: Float, y: Float): StrokeView? {
        val hidden = layers.filter { !it.shown }.map { it.id }.toSet()
        return strokes.values.filter {
            it.style.tool == PenTool.Tape && it.layer !in hidden && it.bbox.contains(x, y) &&
                (Geometry.pointInPolygon(x, y, it.outline) || Geometry.distanceToPolygonEdge(x, y, it.outline) < 2f)
        }.maxByOrNull { it.z }
    }
}
