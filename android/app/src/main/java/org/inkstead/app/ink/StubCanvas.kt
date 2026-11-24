// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.ink.Json.list
import org.inkstead.app.ink.Json.map
import org.inkstead.app.ink.Json.num
import org.inkstead.app.ink.Json.str
import org.inkstead.app.library.ItemKind
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LinkRef
import java.io.File
import java.security.MessageDigest
import java.util.WeakHashMap
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * The canvas part of [StubCore], so the M4 screens can be used without the native library. It
 * keeps the contract with simple geometry, and fakes one layer, one text box and one shape on
 * every page the editor opens. Nothing is written to disk except the files the screens need to
 * load (assets, exported PDFs and sticker packs, in the temp folder).
 */
object StubCanvas : CanvasSupport {
    override val isNative: Boolean = false
    override val geometry: CanvasGeometry = StubCanvasGeometry

    private val pages = WeakHashMap<StubPage, StubCanvasPage>()
    private val notebooks = WeakHashMap<StubNotebook, StubCanvasNotebook>()
    private val libraries = WeakHashMap<StubLibrary, StubCanvasLibrary>()

    /** Layers and the active layer of standalone pages (ink blocks), which have no notebook. */
    private val looseLayers = StubLayers()

    @Synchronized
    override fun page(handle: InkPageHandle): CanvasPage? {
        val page = handle as? StubPage ?: return null
        return pages.getOrPut(page) {
            val layers = page.notebook?.let { (notebook(it) as StubCanvasNotebook).layers } ?: looseLayers
            StubCanvasPage(page, layers).also { it.seed() }
        }
    }

    @Synchronized
    override fun notebook(handle: InkNotebookHandle): CanvasNotebook? {
        val nb = handle as? StubNotebook ?: return null
        return notebooks.getOrPut(nb) { StubCanvasNotebook(nb) }
    }

    @Synchronized
    override fun library(handle: InkLibraryHandle): CanvasLibrary? {
        val lib = handle as? StubLibrary ?: return null
        return libraries.getOrPut(lib) { StubCanvasLibrary(lib) }
    }

    /** A folder in the temp directory for files the stub hands out by path. */
    internal val scratch: File by lazy {
        File(System.getProperty("java.io.tmpdir"), "inkstead-stub-canvas").apply { mkdirs() }
    }

    internal fun sha16(bytes: ByteArray): String =
        MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }.take(16)
}

/** One stub layer; [hiddenOn] holds page ids (PEN-20). */
internal class StubLayer(
    val id: String,
    var name: String,
    var visible: Boolean = true,
    var locked: Boolean = false,
    var opacity: Float = 1f,
    val hiddenOn: MutableSet<String> = HashSet(),
    var deletedAt: Long? = null,
)

internal class StubLayers {
    /** Bottom to top. */
    val list = arrayListOf(StubLayer("l-main", "Layer 1"))
    var active = "l-main"

    fun live() = list.filter { it.deletedAt == null }

    fun info(l: StubLayer, pageId: String) = LayerInfo(
        id = l.id, name = l.name, order = live().indexOf(l).coerceAtLeast(0), visible = l.visible, locked = l.locked,
        opacity = l.opacity, hiddenOnPage = pageId in l.hiddenOn, deletedAtMs = l.deletedAt,
    )

    fun find(id: String) = list.firstOrNull { it.id == id }

    /** Layers that hide content on [pageId]; strokes in an unknown layer count as the first one. */
    fun blocked(layer: String, pageId: String): Boolean {
        val l = find(layer) ?: list.first()
        return !l.visible || l.locked || pageId in l.hiddenOn || l.deletedAt != null
    }
}

internal class StubCanvasPage(private val page: StubPage, private val layers: StubLayers) : CanvasPage {

    /** Original points of restyled strokes, for "Restore original" while the page is open (PEN-27). */
    private val originals = HashMap<String, StubStroke>()

    /** The fake content of the stub (one text box and one shape), added once without an undo step. */
    fun seed() = synchronized(page) {
        if (page.objects.isNotEmpty() || page.strokes.values.any { it.view.shape != null }) return
        if (page.kind == "inkblock") return
        val text = linkedMapOf<String, Any?>(
            "type" to "text", "id" to StubCore.newId("o"), "layer" to layers.active, "z" to page.nextZ(),
            "x" to 72, "y" to 96, "w" to 260, "h" to null, "rot" to 0,
            "md" to "## Text box\nTyped notes sit next to your handwriting.",
            "style" to linkedMapOf("font" to "system", "size" to 14, "color" to "#1A1A1AFF", "align" to "start", "dir" to "auto"),
        )
        val o = StubCanvasObjects.fromMap(text)
        page.objects[o.id] = o
        val fit = StubCanvasGeometry.panelShape("rectangle", InkRect(360f, 96f, 150f, 90f))
        val style = StrokeStyle(PenTool.Ballpoint, "#1F5FBFFF", PenDefaults.mm(0.5f))
        val like = StrokeView("", style, InkRect(0f, 0f, 0f, 0f), FloatArray(0), 1f, layer = layers.active, shape = fit.params)
        val s = page.makeStroke(style, StubCanvasGeometry.samples(fit), like = like)
        page.strokes[s.view.id] = s
    }

    private fun strokeList() = page.strokes.values.toList()

    private fun editable(s: StubStroke) = !layers.blocked(s.view.layer, page.id)
    private fun editable(o: CanvasObject) = !o.locked && !layers.blocked(o.layer, page.id)

    override fun strokes(): List<StrokeView> = synchronized(page) { page.strokes() }
    override fun objects(): List<CanvasObject> = synchronized(page) { page.objects.values.toList() }

    override fun objectsIn(rect: InkRect): List<CanvasObject> = objects().filter { intersects(it.bounds, rect) }

    override fun strokesIn(rect: InkRect): List<StrokeView> = strokes().filter { intersects(it.bbox, rect) }

    private fun intersects(a: InkRect, b: InkRect) = a.x <= b.right && a.right >= b.x && a.y <= b.bottom && a.bottom >= b.y

    override fun undo(): PageChange = page.undo()
    override fun redo(): PageChange = page.redo()
    override fun canUndo(): Boolean = page.canUndo()
    override fun canRedo(): Boolean = page.canRedo()
    override fun takeRemoteChange(): PageChange = PageChange.None

    override fun delete(ids: List<String>): PageChange = synchronized(page) {
        val set = ids.toSet()
        page.apply(
            StubPage.Step(
                removed = strokeList().filter { it.view.id in set },
                added = emptyList(),
                removedObjects = page.objects.values.filter { it.id in set },
            ),
        )
    }

    // Pen

    override fun commit(style: PenStyle, points: List<InkPoint>, opts: CommitOptions): CommitResult = synchronized(page) {
        require(points.isNotEmpty()) { "A stroke needs at least one point" }
        if (layers.blocked(layers.active, page.id)) throw IllegalStateException("Layer is locked")
        // Scribble to erase (PEN-12): a narrow zigzag over existing ink, never with the highlighter.
        if (opts.scribble && style.tool != PenTool.Highlighter && isZigzag(points)) {
            val box = Geometry.boundsOf(points.flatMap { listOf(it.x, it.y) }.toFloatArray())!!
            val hit = strokeList().filter { s -> editable(s) && coveredShare(s, box) >= 0.3f }
            if (hit.isNotEmpty()) {
                val change = page.apply(StubPage.Step(removed = hit, added = emptyList()))
                return CommitResult(change, "scribble", 0f)
            }
        }
        var pts = points
        var kind = "stroke"
        var length = 0f
        var shape: String? = null
        opts.ruler?.let { ruler ->
            ruled(pts, ruler)?.let { line ->
                pts = line
                kind = "ruled"
                length = hypot(line.last().x - line.first().x, line.last().y - line.first().y)
                shape = Json.write(linkedMapOf("type" to "line", "points" to listOf(listOf(line.first().x, line.first().y), listOf(line.last().x, line.last().y))))
            }
        }
        val group = opts.mirror?.let { StubCore.newId("g") }
        // The id made at pen-down (pencil T3), unless a stroke on the page has it already.
        val id = opts.strokeId?.takeIf { want -> strokeList().none { it.view.id == want } }
        val first = newStroke(style, pts, shape = shape, group = group, pattern = style.pattern.takeIf { style.tool == PenTool.Tape }, id = id)
        val added = arrayListOf(first)
        opts.mirror?.let { axis ->
            for (m in MirrorMath.images(axis)) {
                val mirrored = pts.map { p -> p.copy(x = m.mapX(p.x, p.y), y = m.mapY(p.x, p.y)) }
                added += newStroke(style, mirrored, shape = shape, group = group, mirrorOf = first.view.id, pattern = first.view.pattern)
            }
        }
        // Ink written while a video plays is tied to its time (PAG-27), as the core does.
        videoClock?.let { (media, at) -> added.forEach { videoTimes[it.view.id] = media to at } }
        CommitResult(page.apply(StubPage.Step(removed = emptyList(), added = added)), kind, length)
    }

    /** The video playing on the page and where it is (PAG-27), and the ink tied to a video time. */
    private var videoClock: Pair<String, Long>? = null
    private val videoTimes = HashMap<String, Pair<String, Long>>()

    private fun newStroke(
        style: PenStyle,
        points: List<InkPoint>,
        shape: String? = null,
        group: String? = null,
        mirrorOf: String? = null,
        pattern: String? = null,
        fill: FloatArray? = null,
        id: String? = null,
    ): StubStroke {
        val like = StrokeView(
            "", style.strokeStyle, InkRect(0f, 0f, 0f, 0f), FloatArray(0), 1f,
            layer = layers.active, shape = shape, fillOutline = FloatArray(0), fillColor = style.fill.takeIf { fill != null },
            pattern = pattern, mirrorOf = mirrorOf, group = group,
        )
        val s = page.makeStroke(style.strokeStyle, points, id = id ?: StubCore.newId("s"), like = like)
        if (fill == null) return s
        val v = s.view
        return StubStroke(
            StrokeView(v.id, v.style, v.bbox, v.outline, v.opacity, v.layer, v.z, v.shape, fill, style.fill, v.pattern, v.mirrorOf, v.group),
            s.points,
        )
    }

    /** At least four direction changes in a narrow band (PEN-12). */
    private fun isZigzag(points: List<InkPoint>): Boolean {
        if (points.size < 8) return false
        var changes = 0
        var lastSign = 0
        for (i in 1 until points.size) {
            val dx = points[i].x - points[i - 1].x
            val sign = if (dx > 0.5f) 1 else if (dx < -0.5f) -1 else 0
            if (sign != 0 && lastSign != 0 && sign != lastSign) changes++
            if (sign != 0) lastSign = sign
        }
        val box = Geometry.boundsOf(points.flatMap { listOf(it.x, it.y) }.toFloatArray()) ?: return false
        val duration = points.last().tMs - points.first().tMs
        return changes >= 4 && duration <= 800 + 400 * (changes / 4) && box.height < box.width * 0.8f
    }

    private fun coveredShare(s: StubStroke, box: InkRect): Float {
        if (s.points.isEmpty()) return 0f
        return s.points.count { box.contains(it.x, it.y) }.toFloat() / s.points.size
    }

    /**
     * A straight line along the ruler edge when the stroke starts within 4 mm of it and runs along it more than
     * across it, as the core rules it (PEN-21, ruler T1): a hand that drifts away still gets the line.
     */
    private fun ruled(points: List<InkPoint>, ruler: RulerPose): List<InkPoint>? {
        if (points.size < 2) return null
        val a = Math.toRadians(ruler.angleDeg.toDouble())
        val ux = cos(a).toFloat()
        val uy = sin(a).toFloat()
        val reach = PenDefaults.mm(4f)
        val ts = points.map { p -> (p.x - ruler.x) * ux + (p.y - ruler.y) * uy }
        val ns = points.map { p -> -uy * (p.x - ruler.x) + ux * (p.y - ruler.y) }
        if (abs(ns.first()) > reach) return null
        if (ts.max() - ts.min() < ns.max() - ns.min()) return null
        val t0 = ts.first()
        val t1 = ts.last()
        val p0 = points.first()
        val p1 = points.last()
        return listOf(
            p0.copy(x = ruler.x + ux * t0, y = ruler.y + uy * t0),
            p1.copy(x = ruler.x + ux * t1, y = ruler.y + uy * t1),
        )
    }

    override fun addShape(style: PenStyle, fit: ShapeFit): PageChange = synchronized(page) {
        val pts = StubCanvasGeometry.samples(fit)
        val closed = fit.outline.size >= 6 &&
            fit.outline[0] == fit.outline[fit.outline.size - 2] && fit.outline[1] == fit.outline[fit.outline.size - 1]
        val fill = if (style.fill != null && closed) fit.outline else null
        val s = newStroke(style, pts, shape = fit.params, fill = fill)
        page.apply(StubPage.Step(removed = emptyList(), added = listOf(s)))
    }

    /** The stub has no coordinate axes rule: the shape stays as drawn. */
    override fun fitShapeToPage(fit: ShapeFit): ShapeFit = fit

    override fun reshape(id: String, fit: ShapeFit): PageChange = synchronized(page) {
        val s = page.strokes[id] ?: throw IllegalArgumentException("stroke $id")
        require(s.view.shape != null) { "stroke $id is no shape" }
        check(editable(s)) { "stroke $id is on a locked or hidden layer" }
        val like = StrokeView(
            s.view.id, s.view.style, s.view.bbox, s.view.outline, s.view.opacity,
            layer = s.view.layer, z = s.view.z, shape = fit.params, fillColor = s.view.fillColor,
            pattern = s.view.pattern, mirrorOf = s.view.mirrorOf, group = s.view.group,
        )
        val after = page.makeStroke(s.view.style, StubCanvasGeometry.samples(fit), id = s.view.id, like = like)
        page.apply(StubPage.Step(removed = listOf(s), added = listOf(after)))
    }

    /** The stub paints watercolor as the core does, from the stroke's color and the default wetness. */
    override fun watercolorPaint(id: String, darkPage: Boolean, eInk: Boolean): WatercolorPaint? = synchronized(page) {
        val s = page.strokes[id] ?: return null
        if (s.view.style.tool != PenTool.Watercolor) return null
        Watercolor.paint(PenStyle.of(s.view.style), id, s.view.outline, darkPage, eInk)
    }

    override fun circleToLasso(tool: PenTool, fillMode: Boolean, points: FloatArray, mostly: Boolean, kinds: SelectKinds): CanvasSelection? {
        if (!StubCanvasGeometry.circleToLassoAllowed(tool, fillMode) || !StubCanvasGeometry.isLoop(points)) return null
        return select(points, mostly, kinds).takeIf { !it.isEmpty }
    }

    /** The stub has no reference render (the core's CPU render). */
    override fun watercolorReference(id: String, x: Float, y: Float, width: Int, height: Int, scale: Float, darkPage: Boolean): ByteArray? = null

    override fun measure(ids: List<String>, scale: Float): Measurement? = synchronized(page) {
        val picked = ids.mapNotNull { page.strokes[it] }
        val cmPerPt = 2.54f / 72f * scale
        when (picked.size) {
            1 -> {
                val xy = picked[0].points.flatMap { listOf(it.x, it.y) }.toFloatArray()
                val n = xy.size / 2
                val closed = n >= 4 && hypot(xy[0] - xy[2 * n - 2], xy[1] - xy[2 * n - 1]) < 2f
                if (closed) {
                    val area = StubCanvasGeometry.area(xy) * cmPerPt * cmPerPt
                    Measurement("area", area, "%.1f cm²".format(area))
                } else {
                    val len = StubCanvasGeometry.length(xy) * cmPerPt
                    Measurement("length", len, "%.1f cm".format(len))
                }
            }
            2 -> {
                val (a, b) = picked.map { s -> atan2(s.points.last().y - s.points.first().y, s.points.last().x - s.points.first().x) }
                var deg = Math.toDegrees(abs(a - b).toDouble()).toFloat() % 180f
                if (deg > 90f) deg = 180f - deg
                Measurement("angle", deg, "%.1f°".format(deg))
            }
            else -> null
        }
    }

    // Objects

    override fun addObject(json: String): CanvasObject = synchronized(page) {
        val m = LinkedHashMap(Json.obj(json))
        require(m["type"] is String) { "An object needs a type" }
        if ((m["id"] as? String).isNullOrEmpty()) m["id"] = StubCore.newId("o")
        if ((m["layer"] as? String).isNullOrEmpty()) m["layer"] = layers.active
        m["z"] = page.nextZ()
        val o = withPath(StubCanvasObjects.fromMap(m))
        page.apply(StubPage.Step(emptyList(), emptyList(), addedObjects = listOf(o)))
        o
    }

    override fun updateObject(id: String, patch: String): PageChange = synchronized(page) {
        val old = page.objects[id] ?: throw NoSuchElementException("No object $id")
        val new = withPath(StubCanvasObjects.patched(old, patch))
        val moved = connectorsFor(listOf(new))
        page.apply(StubPage.Step(emptyList(), emptyList(), removedObjects = listOf(old) + moved.first, addedObjects = listOf(new) + moved.second))
    }

    override fun setVideoPlaying(media: String?, atMs: Long) = synchronized(page) {
        videoClock = media?.let { it to atMs }
    }

    override fun videoTimeAt(x: Float, y: Float, r: Float): Pair<String, Long>? = synchronized(page) {
        val id = hit(x, y, r).strokes.firstOrNull() ?: return null
        videoTimes[id]?.takeIf { (media, _) -> page.objects.containsKey(media) }
    }

    /** The stub keeps a note's text in `md`: Ungroup leaves it as a text box in the note's place. */
    override fun ungroupSticky(id: String): PageChange = synchronized(page) {
        val note = page.objects[id] ?: throw NoSuchElementException("No object $id")
        val m = Json.obj(note.json)
        require(m["type"] == "sticky") { "Not a sticky note" }
        val text = (m["md"] as? String).orEmpty()
        val added = if (text.isEmpty()) emptyList() else listOf(
            withPath(
                StubCanvasObjects.fromMap(
                    linkedMapOf(
                        "id" to StubCore.newId("o"), "type" to "text", "layer" to note.layer, "z" to page.nextZ(),
                        "x" to note.x + StickyNote.PADDING, "y" to note.y + StickyNote.PADDING, "w" to note.w - 2 * StickyNote.PADDING,
                        "h" to null, "rot" to note.rot, "md" to text,
                    ),
                ),
            ),
        )
        page.apply(StubPage.Step(emptyList(), emptyList(), removedObjects = listOf(note), addedObjects = added))
    }

    override fun toggleCheckbox(id: String): PageChange = synchronized(page) {
        val old = page.objects[id] ?: throw NoSuchElementException("No object $id")
        val checked = Json.obj(old.json)["checked"] as? Boolean ?: false
        updateObject(id, Json.patch("checked" to !checked))
    }

    override fun objectText(id: String, cell: String?): String = synchronized(page) {
        page.objects[id]?.let { StubCanvasObjects.text(it, cell) } ?: ""
    }

    override fun editObjectText(id: String, cell: String?, start: Int, len: Int, text: String) {
        synchronized(page) {
            val old = page.objects[id] ?: throw NoSuchElementException("No object $id")
            val current = StubCanvasObjects.text(old, cell)
            require(start in 0..current.length && start + len <= current.length) { "Range out of bounds" }
            val next = current.substring(0, start) + text + current.substring(start + len)
            val patch = if (cell == null) {
                Json.patch((if (old.kind == ObjectKind.Checkbox) "label" else "md") to next)
            } else {
                Json.patch("cells" to linkedMapOf(cell to linkedMapOf("md" to next)))
            }
            updateObject(id, patch)
        }
    }

    override fun tableEdit(id: String, op: String, index: Int, to: Int): PageChange = synchronized(page) {
        val old = page.objects[id] ?: throw NoSuchElementException("No object $id")
        val m = LinkedHashMap(Json.obj(old.json))
        @Suppress("UNCHECKED_CAST")
        val rows = ArrayList((m["rows"] as? List<Map<String, Any?>>).orEmpty())
        @Suppress("UNCHECKED_CAST")
        val cols = ArrayList((m["cols"] as? List<Map<String, Any?>>).orEmpty())
        @Suppress("UNCHECKED_CAST")
        val cells = LinkedHashMap((m["cells"] as? Map<String, Any?>).orEmpty())
        when (op) {
            "insertRow" -> rows.add(index.coerceIn(0, rows.size), linkedMapOf("id" to StubCore.newId("r"), "h" to 28))
            "insertCol" -> cols.add(index.coerceIn(0, cols.size), linkedMapOf("id" to StubCore.newId("c"), "w" to 120))
            "deleteRow" -> if (index in rows.indices && rows.size > 1) {
                val rid = rows.removeAt(index)["id"]
                cells.keys.removeAll { it.startsWith("$rid:") }
            }
            "deleteCol" -> if (index in cols.indices && cols.size > 1) {
                val cid = cols.removeAt(index)["id"]
                cells.keys.removeAll { it.endsWith(":$cid") }
            }
            "moveRow" -> if (index in rows.indices) rows.add(to.coerceIn(0, rows.size - 1), rows.removeAt(index))
            "moveCol" -> if (index in cols.indices) cols.add(to.coerceIn(0, cols.size - 1), cols.removeAt(index))
            else -> throw IllegalArgumentException("Unknown table operation $op")
        }
        m["rows"] = rows
        m["cols"] = cols
        m["cells"] = cells
        val new = StubCanvasObjects.fromMap(m)
        page.apply(StubPage.Step(emptyList(), emptyList(), removedObjects = listOf(old), addedObjects = listOf(new)))
    }

    private fun tableGrid(id: String): List<List<String>> {
        val o = page.objects[id] ?: return emptyList()
        val m = Json.obj(o.json)
        val rows = m.list("rows").orEmpty().mapNotNull { (it as? Map<*, *>)?.get("id") as? String }
        val cols = m.list("cols").orEmpty().mapNotNull { (it as? Map<*, *>)?.get("id") as? String }
        val cells = m.map("cells").orEmpty()
        return rows.map { r -> cols.map { c -> ((cells["$r:$c"] as? Map<*, *>)?.get("md") as? String).orEmpty() } }
    }

    override fun tableMarkdown(id: String): String = synchronized(page) {
        val grid = tableGrid(id)
        if (grid.isEmpty()) return ""
        val esc = { s: String -> s.replace("|", "\\|").replace("\n", " ") }
        val lines = ArrayList<String>()
        lines += grid[0].joinToString(" | ", "| ", " |") { esc(it) }
        lines += grid[0].joinToString(" | ", "| ", " |") { "---" }
        grid.drop(1).forEach { row -> lines += row.joinToString(" | ", "| ", " |") { esc(it) } }
        lines.joinToString("\n") + "\n"
    }

    override fun tableTsv(id: String): String = synchronized(page) {
        tableGrid(id).joinToString("\n", postfix = "\n") { row -> row.joinToString("\t") { it.replace("\t", " ").replace("\n", " ") } }
    }

    override fun anchors(id: String): List<Anchor> = synchronized(page) {
        page.objects[id]?.let { StubCanvasObjects.anchors(it) }
            ?: page.strokes[id]?.let { s -> StubCanvasObjects.anchors(CanvasObject(id, ObjectKind.Unknown, "", "", s.view.bbox.x, s.view.bbox.y, s.view.bbox.width, s.view.bbox.height, 0f, false, null, null, "{}")) }
            ?: emptyList()
    }

    override fun connect(from: ConnectorEnd, to: ConnectorEnd, route: String, heads: String): CanvasObject {
        fun end(e: ConnectorEnd): Map<String, Any?> =
            if (e.objectId != null) linkedMapOf("object" to e.objectId, "anchor" to e.anchor) else linkedMapOf("point" to listOf(e.x, e.y))
        val json = linkedMapOf<String, Any?>(
            "type" to "connector", "from" to end(from), "to" to end(to), "route" to route, "radius" to 6, "heads" to heads,
            "waypoints" to emptyList<Any>(), "style" to linkedMapOf("color" to "#1A1A1AFF", "width" to 1.42),
        )
        return addObject(Json.write(json))
    }

    /** Computes a connector's line from its ends; other objects keep their path. */
    private fun withPath(o: CanvasObject): CanvasObject {
        if (o.kind != ObjectKind.Connector) return o
        val m = Json.obj(o.json)
        val a = endPoint(m.map("from")) ?: return o
        val b = endPoint(m.map("to")) ?: return o
        val path = when (m.str("route")) {
            "straight" -> floatArrayOf(a.first, a.second, b.first, b.second)
            "curved" -> {
                val mx = (a.first + b.first) / 2
                FloatArray(34) { i ->
                    val t = (i / 2) / 16f
                    if (i % 2 == 0) {
                        (1 - t) * (1 - t) * (1 - t) * a.first + 3 * (1 - t) * (1 - t) * t * mx + 3 * (1 - t) * t * t * mx + t * t * t * b.first
                    } else {
                        (1 - t) * (1 - t) * (1 - t) * a.second + 3 * (1 - t) * (1 - t) * t * a.second + 3 * (1 - t) * t * t * b.second + t * t * t * b.second
                    }
                }
            }
            else -> {
                val mx = (a.first + b.first) / 2
                floatArrayOf(a.first, a.second, mx, a.second, mx, b.second, b.first, b.second)
            }
        }
        val box = Geometry.boundsOf(path)!!
        val mm = LinkedHashMap(m)
        mm["x"] = box.x; mm["y"] = box.y; mm["w"] = box.width; mm["h"] = box.height
        return StubCanvasObjects.fromMap(mm, path)
    }

    private fun endPoint(end: Map<String, Any?>?): Pair<Float, Float>? {
        end ?: return null
        val obj = end.str("object")
        if (obj != null) {
            val anchorName = end.str("anchor") ?: "right"
            val anchor = anchors(obj).firstOrNull { it.name == anchorName } ?: return null
            return anchor.x to anchor.y
        }
        val p = end.list("point") ?: return null
        return ((p[0] as Number).toFloat()) to ((p[1] as Number).toFloat())
    }

    /** Connectors attached to [moved], before and after recomputing their lines. */
    private fun connectorsFor(moved: List<CanvasObject>): Pair<List<CanvasObject>, List<CanvasObject>> {
        val ids = moved.map { it.id }.toSet()
        // Read anchors from the moved state.
        val saved = moved.associateBy { it.id }.mapValues { (id, _) -> page.objects[id] }
        moved.forEach { page.objects[it.id] = it }
        val before = ArrayList<CanvasObject>()
        val after = ArrayList<CanvasObject>()
        for (c in page.objects.values.filter { it.kind == ObjectKind.Connector }) {
            val m = Json.obj(c.json)
            if (m.map("from")?.str("object") in ids || m.map("to")?.str("object") in ids) {
                before += c
                after += withPath(c)
            }
        }
        saved.forEach { (id, old) -> if (old != null) page.objects[id] = old else page.objects.remove(id) }
        return before to after
    }

    override fun mermaid(sel: CanvasSelection): String = synchronized(page) {
        val objs = sel.objects.mapNotNull { page.objects[it] }
        val nodes = objs.filter { it.kind != ObjectKind.Connector }
        val names = nodes.mapIndexed { i, o -> o.id to "n${i + 1}" }.toMap()
        val out = StringBuilder("flowchart TD\n")
        for (o in nodes) {
            val label = StubCanvasObjects.text(o, null).lineSequence().firstOrNull { it.isNotBlank() }?.trimStart('#', ' ') ?: o.kind.name
            out.append("    ").append(names[o.id]).append("[\"").append(label.replace("\"", "'")).append("\"]\n")
        }
        for (c in objs.filter { it.kind == ObjectKind.Connector }) {
            val m = Json.obj(c.json)
            val a = names[m.map("from")?.str("object")] ?: continue
            val b = names[m.map("to")?.str("object")] ?: continue
            val label = m.str("label")
            out.append("    ").append(a).append(if (label.isNullOrEmpty()) " --> " else " -->|${label.replace("|", "/")}| ").append(b).append('\n')
        }
        out.toString()
    }

    // Selection

    private fun strokeKindOk(v: StrokeView, k: SelectKinds) = when {
        v.style.tool == PenTool.Tape -> k.tape
        v.style.tool == PenTool.Highlighter -> k.highlights
        v.shape != null -> k.shapes
        else -> k.ink
    }

    private fun objectKindOk(o: CanvasObject, k: SelectKinds) = when (o.kind) {
        ObjectKind.Image -> k.images
        ObjectKind.Sticker -> k.stickers
        ObjectKind.Text, ObjectKind.Table, ObjectKind.Checkbox, ObjectKind.LinkCard -> k.text
        ObjectKind.Connector -> k.shapes
        else -> true
    }

    override fun select(polygon: FloatArray, mostly: Boolean, kinds: SelectKinds): CanvasSelection = synchronized(page) {
        val need = if (mostly) 0.6f else 1f
        val strokes = strokeList().filter { s ->
            editable(s) && strokeKindOk(s.view, kinds) && s.points.isNotEmpty() &&
                s.points.count { Geometry.pointInPolygon(it.x, it.y, polygon) } >= need * s.points.size
        }.map { it.view.id }
        var skipped = 0
        val objects = page.objects.values.filter { o ->
            val b = o.bounds
            val inside = Geometry.pointInPolygon(b.x + b.width / 2, b.y + b.height / 2, polygon)
            if (inside && o.locked) skipped++
            inside && editable(o) && objectKindOk(o, kinds)
        }.map { it.id }
        CanvasSelection(strokes, objects, skipped)
    }

    override fun selectRect(rect: InkRect, mostly: Boolean, kinds: SelectKinds): CanvasSelection =
        select(floatArrayOf(rect.x, rect.y, rect.right, rect.y, rect.right, rect.bottom, rect.x, rect.bottom), mostly, kinds)

    override fun hit(x: Float, y: Float, r: Float): CanvasSelection = synchronized(page) {
        val o = page.objects.values.sortedByDescending { it.z }.firstOrNull { it.bounds.inset(-r).contains(x, y) && !layers.blocked(it.layer, page.id) }
        val s = strokeList().sortedByDescending { it.view.z }.firstOrNull { s ->
            editable(s) && s.view.bbox.inset(-r).contains(x, y) &&
                (Geometry.pointInPolygon(x, y, s.view.outline) || Geometry.distanceToPolygonEdge(x, y, s.view.outline) <= r)
        }
        when {
            o != null && (s == null || o.z > s.view.z) -> if (o.locked) CanvasSelection(emptyList(), emptyList(), 1) else CanvasSelection(emptyList(), listOf(o.id))
            s != null -> CanvasSelection(listOf(s.view.id), emptyList())
            else -> CanvasSelection.None
        }
    }

    override fun mirrorGroup(id: String): CanvasSelection = synchronized(page) {
        val group = page.strokes[id]?.view?.group ?: return CanvasSelection(listOf(id), emptyList())
        CanvasSelection(strokeList().filter { it.view.group == group }.map { it.view.id }, emptyList())
    }

    override fun transformItems(sel: CanvasSelection, m: Affine): PageChange = synchronized(page) {
        val strokes = sel.strokes.mapNotNull { page.strokes[it] }.filter(::editable)
        val scale = kotlin.math.sqrt(abs(m.a * m.d - m.b * m.c))
        val moved = strokes.map { s ->
            val pts = s.points.map { it.copy(x = m.mapX(it.x, it.y), y = m.mapY(it.x, it.y)) }
            val style = s.view.style.copy(width = s.view.style.width * scale)
            page.makeStroke(style, pts, id = s.view.id, like = s.view)
        }
        val objects = sel.objects.mapNotNull { page.objects[it] }.filter(::editable)
        val angle = Math.toDegrees(atan2(m.b, m.a).toDouble()).toFloat()
        val newObjects = objects.map { o -> transformObject(o, m, angle) }
        val connectors = connectorsFor(newObjects)
        page.apply(
            StubPage.Step(
                removed = strokes, added = moved,
                removedObjects = objects + connectors.first, addedObjects = newObjects + connectors.second,
            ),
        )
    }

    private fun transformObject(o: CanvasObject, m: Affine, angle: Float): CanvasObject {
        val b = o.bounds
        val cx = b.x + b.width / 2
        val cy = b.y + b.height / 2
        val sx = hypot(m.a, m.b)
        val sy = hypot(m.c, m.d)
        val ncx = m.mapX(cx, cy)
        val ncy = m.mapY(cx, cy)
        val w = b.width * sx
        val h = if (o.h < 0f) o.h else b.height * sy
        val patch = linkedMapOf<String, Any?>("x" to ncx - w / 2, "y" to ncy - max(h, 0f) / 2, "w" to w, "rot" to ((o.rot + angle) % 360f))
        if (o.h >= 0f) patch["h"] = h
        if (o.kind == ObjectKind.Connector) {
            // Loose ends move with the selection; attached ends follow their objects.
            val mm = Json.obj(o.json)
            for (key in listOf("from", "to")) {
                val end = mm.map(key) ?: continue
                val p = end.list("point") ?: continue
                val px = (p[0] as Number).toFloat()
                val py = (p[1] as Number).toFloat()
                patch[key] = linkedMapOf("point" to listOf(m.mapX(px, py), m.mapY(px, py)))
            }
        }
        return withPath(StubCanvasObjects.patched(o, Json.write(patch)))
    }

    override fun reorder(sel: CanvasSelection, op: String): PageChange = synchronized(page) {
        val all = (strokeList().map { it.view.z to it.view.id } + page.objects.values.map { it.z to it.id }).sortedBy { it.first }.map { it.second }.toMutableList()
        val picked = sel.ids.toSet()
        val order = when (op) {
            "front" -> all.filterNot { it in picked } + all.filter { it in picked }
            "back" -> all.filter { it in picked } + all.filterNot { it in picked }
            "forward", "backward" -> {
                val list = all.toMutableList()
                val indices = list.indices.filter { list[it] in picked }.let { if (op == "forward") it.reversed() else it }
                for (i in indices) {
                    val j = if (op == "forward") i + 1 else i - 1
                    if (j in list.indices && list[j] !in picked) { val t = list[i]; list[i] = list[j]; list[j] = t }
                }
                list
            }
            else -> throw IllegalArgumentException("Unknown order $op")
        }
        val zOf = order.mapIndexed { i, id -> id to "z" + (i + 1).toString(36).padStart(6, '0') }.toMap()
        restamp(sel, zOf)
    }

    /** Gives every item in [zOf] its new z, as one step (only the selection is reported). */
    private fun restamp(sel: CanvasSelection, zOf: Map<String, String>): PageChange {
        val oldStrokes = strokeList().filter { zOf[it.view.id] != it.view.z }
        val newStrokes = oldStrokes.map { s -> StubStroke(copyView(s.view, z = zOf.getValue(s.view.id)), s.points) }
        val oldObjects = page.objects.values.filter { zOf[it.id] != it.z }
        val newObjects = oldObjects.map { o -> StubCanvasObjects.patched(o, Json.patch("z" to zOf.getValue(o.id))) }
        if (sel.isEmpty) return PageChange.None
        return page.apply(StubPage.Step(oldStrokes, newStrokes, oldObjects, newObjects))
    }

    private fun copyView(
        v: StrokeView,
        z: String = v.z,
        layer: String = v.layer,
        group: String? = v.group,
        style: StrokeStyle = v.style,
    ) = StrokeView(v.id, style, v.bbox, v.outline, v.opacity, layer, z, v.shape, v.fillOutline, v.fillColor, v.pattern, v.mirrorOf, group)

    override fun group(sel: CanvasSelection): String = synchronized(page) {
        val id = StubCore.newId("g")
        setGroup(sel, id)
        id
    }

    private fun setGroup(sel: CanvasSelection, group: String?): PageChange {
        val strokes = sel.strokes.mapNotNull { page.strokes[it] }
        val objects = sel.objects.mapNotNull { page.objects[it] }
        return page.apply(
            StubPage.Step(
                strokes, strokes.map { StubStroke(copyView(it.view, group = group), it.points) },
                objects, objects.map { StubCanvasObjects.patched(it, Json.patch("group" to group)) },
            ),
        )
    }

    override fun ungroup(id: String): PageChange = synchronized(page) {
        val strokes = strokeList().filter { it.view.group == id }.map { it.view.id }
        val objects = page.objects.values.filter { it.group == id }.map { it.id }
        setGroup(CanvasSelection(strokes, objects), null)
    }

    override fun setLocked(sel: CanvasSelection, locked: Boolean): PageChange = synchronized(page) {
        val objects = sel.objects.mapNotNull { page.objects[it] }
        page.apply(StubPage.Step(emptyList(), emptyList(), objects, objects.map { StubCanvasObjects.patched(it, Json.patch("locked" to locked)) }))
    }

    override fun setStyle(sel: CanvasSelection, color: String?, width: Float?): PageChange = synchronized(page) {
        val strokes = sel.strokes.mapNotNull { page.strokes[it] }.filter(::editable)
        val restyled = strokes.map { s ->
            val style = s.view.style.copy(color = color ?: s.view.style.color, width = width ?: s.view.style.width)
            if (width == null) StubStroke(copyView(s.view, style = style), s.points) else page.makeStroke(style, s.points, id = s.view.id, like = s.view)
        }
        page.apply(StubPage.Step(strokes, restyled))
    }

    override fun moveToLayer(sel: CanvasSelection, layerId: String): PageChange = synchronized(page) {
        val strokes = sel.strokes.mapNotNull { page.strokes[it] }
        val objects = sel.objects.mapNotNull { page.objects[it] }
        page.apply(
            StubPage.Step(
                strokes, strokes.map { StubStroke(copyView(it.view, layer = layerId), it.points) },
                objects, objects.map { StubCanvasObjects.patched(it, Json.patch("layer" to layerId)) },
            ),
        )
    }

    override fun setActiveLayer(layerId: String) {
        synchronized(layers) { layers.active = layerId }
    }

    // Tidying

    private fun boundsOf(sel: CanvasSelection): Map<String, InkRect> =
        sel.strokes.mapNotNull { id -> page.strokes[id]?.let { id to it.view.bbox } }.toMap() +
            sel.objects.mapNotNull { id -> page.objects[id]?.let { id to it.bounds } }.toMap()

    override fun snap(sel: CanvasSelection, dx: Float, dy: Float, grid: Boolean, objects: Boolean): SnapResult = synchronized(page) {
        val box = InkRect.unionOf(boundsOf(sel).values) ?: return SnapResult(dx, dy, FloatArray(0), null)
        val reach = PenDefaults.mm(2f)
        var sx = dx
        var sy = dy
        val guides = ArrayList<Float>()
        // Page centre and the lines of the template.
        val cx = box.x + dx + box.width / 2
        if (abs(cx - page.width / 2) < reach) {
            sx += page.width / 2 - cx
            guides += listOf(page.width / 2, 0f, page.width / 2, page.height)
        }
        if (grid) {
            val pattern = Templates.pattern(page.template, page.width, page.height)
            val ys = pattern.lines.filter { it.y1 == it.y2 }.map { it.y1 }
            val bottom = box.bottom + dy
            ys.minByOrNull { abs(it - bottom) }?.takeIf { abs(it - bottom) < reach }?.let { y ->
                sy += y - bottom
                guides += listOf(0f, y, page.width, y)
            }
        }
        if (objects) {
            val others = page.objects.values.filter { it.id !in sel.objects }.map { it.bounds }
            val left = box.x + sx
            others.flatMap { listOf(it.x, it.right) }.minByOrNull { abs(it - left) }?.takeIf { abs(it - left) < reach }?.let { x ->
                sx += x - left
                guides += listOf(x, 0f, x, page.height)
            }
        }
        SnapResult(sx, sy, guides.toFloatArray(), null)
    }

    override fun align(sel: CanvasSelection, how: String): PageChange = synchronized(page) {
        val boxes = boundsOf(sel)
        val all = InkRect.unionOf(boxes.values) ?: return PageChange.None
        moveEach(sel, boxes) { b ->
            when (how) {
                "left" -> (all.x - b.x) to 0f
                "right" -> (all.right - b.right) to 0f
                "center" -> (all.x + all.width / 2 - (b.x + b.width / 2)) to 0f
                "top" -> 0f to (all.y - b.y)
                "bottom" -> 0f to (all.bottom - b.bottom)
                "middle" -> 0f to (all.y + all.height / 2 - (b.y + b.height / 2))
                else -> 0f to 0f
            }
        }
    }

    override fun distribute(sel: CanvasSelection, axis: String): PageChange = synchronized(page) {
        val boxes = boundsOf(sel)
        if (boxes.size < 3) return PageChange.None
        val horizontal = axis == "horizontal"
        val sorted = boxes.entries.sortedBy { if (horizontal) it.value.x else it.value.y }
        val span = if (horizontal) sorted.last().value.right - sorted.first().value.x else sorted.last().value.bottom - sorted.first().value.y
        val sizes = sorted.sumOf { (if (horizontal) it.value.width else it.value.height).toDouble() }.toFloat()
        val gap = (span - sizes) / (sorted.size - 1)
        var at = if (horizontal) sorted.first().value.x else sorted.first().value.y
        val target = HashMap<String, Float>()
        for (e in sorted) {
            target[e.key] = at
            at += (if (horizontal) e.value.width else e.value.height) + gap
        }
        moveEach(sel, boxes) { b ->
            val id = boxes.entries.first { it.value === b }.key
            if (horizontal) (target.getValue(id) - b.x) to 0f else 0f to (target.getValue(id) - b.y)
        }
    }

    private fun moveEach(sel: CanvasSelection, boxes: Map<String, InkRect>, offset: (InkRect) -> Pair<Float, Float>): PageChange {
        val oldStrokes = ArrayList<StubStroke>()
        val newStrokes = ArrayList<StubStroke>()
        val oldObjects = ArrayList<CanvasObject>()
        val newObjects = ArrayList<CanvasObject>()
        for ((id, b) in boxes) {
            val (dx, dy) = offset(b)
            if (dx == 0f && dy == 0f) continue
            val m = Affine.translate(dx, dy)
            page.strokes[id]?.takeIf(::editable)?.let { s ->
                oldStrokes += s
                newStrokes += page.makeStroke(s.view.style, s.points.map { it.copy(x = it.x + dx, y = it.y + dy) }, id = s.view.id, like = s.view)
            }
            page.objects[id]?.takeIf(::editable)?.let { o ->
                oldObjects += o
                newObjects += transformObject(o, m, 0f)
            }
        }
        return page.apply(StubPage.Step(oldStrokes, newStrokes, oldObjects, newObjects))
    }

    override fun straighten(sel: CanvasSelection): PageChange = synchronized(page) {
        val strokes = sel.strokes.mapNotNull { page.strokes[it] }.filter(::editable)
        val pts = strokes.flatMap { it.points }
        if (pts.size < 2) return PageChange.None
        // Least squares baseline through every point; rotate it level around its centre.
        val mx = pts.map { it.x }.average().toFloat()
        val my = pts.map { it.y }.average().toFloat()
        var sxx = 0.0
        var sxy = 0.0
        pts.forEach { sxx += (it.x - mx) * (it.x - mx).toDouble(); sxy += (it.x - mx) * (it.y - my).toDouble() }
        if (sxx == 0.0) return PageChange.None
        val angle = atan2(sxy, sxx).toFloat()
        if (abs(Math.toDegrees(angle.toDouble())) > 15.0) return PageChange.None
        val c = cos(-angle)
        val s = sin(-angle)
        val m = Affine(a = c, b = s, c = -s, d = c, tx = mx - c * mx + s * my, ty = my - s * mx - c * my)
        transformItems(CanvasSelection(strokes.map { it.view.id }, emptyList()), m)
    }

    override fun reflow(sel: CanvasSelection, width: Float, rtl: Boolean?): PageChange = synchronized(page) {
        // Words are strokes that overlap horizontally; lay them out again within [width].
        val strokes = sel.strokes.mapNotNull { page.strokes[it] }.filter(::editable)
        if (strokes.isEmpty()) return PageChange.None
        val words = StubCanvasReflow.words(strokes.map { it.view.id to it.view.bbox })
        val box = InkRect.unionOf(strokes.map { it.view.bbox })!!
        val placed = StubCanvasReflow.layout(words, box.x, box.y, width, rtl == true)
        val old = ArrayList<StubStroke>()
        val new = ArrayList<StubStroke>()
        for ((ids, offset) in placed) {
            for (id in ids) {
                val s = page.strokes.getValue(id)
                if (offset.first == 0f && offset.second == 0f) continue
                old += s
                new += page.makeStroke(s.view.style, s.points.map { it.copy(x = it.x + offset.first, y = it.y + offset.second) }, id = id, like = s.view)
            }
        }
        page.apply(StubPage.Step(old, new))
    }

    private fun smoothed(s: StubStroke, amount: Float): List<InkPoint> {
        val k = amount.coerceIn(0f, 1f)
        if (s.points.size < 3 || k == 0f) return s.points
        return s.points.mapIndexed { i, p ->
            if (i == 0 || i == s.points.lastIndex) {
                p
            } else {
                val a = s.points[i - 1]
                val b = s.points[i + 1]
                p.copy(x = p.x + k * ((a.x + b.x) / 2 - p.x), y = p.y + k * ((a.y + b.y) / 2 - p.y))
            }
        }
    }

    override fun restyle(sel: CanvasSelection, amount: Float): PageChange = synchronized(page) {
        val strokes = sel.strokes.mapNotNull { page.strokes[it] }.filter(::editable)
        strokes.forEach { originals.putIfAbsent(it.view.id, it) }
        page.apply(StubPage.Step(strokes, strokes.map { page.makeStroke(it.view.style, smoothed(it, amount), id = it.view.id, like = it.view) }))
    }

    override fun restoreOriginal(sel: CanvasSelection): PageChange = synchronized(page) {
        val current = sel.strokes.mapNotNull { id -> page.strokes[id]?.takeIf { originals.containsKey(id) } }
        val restored = current.map { originals.remove(it.view.id)!! }
        page.apply(StubPage.Step(current, restored))
    }

    override fun restylePreview(sel: CanvasSelection, amount: Float): List<StrokeView> = synchronized(page) {
        sel.strokes.mapNotNull { page.strokes[it] }.map { page.makeStroke(it.view.style, smoothed(it, amount), id = it.view.id, like = it.view).view }
    }

    // Erasing

    private fun matches(v: StrokeView, f: EraseFilter): Boolean {
        if (!f.isActive) return true
        if (f.layer != null && v.layer != f.layer && !(v.layer.isEmpty() && f.layer == layers.list.first().id)) return false
        if (f.color != null && !sameColor(v.style.color, f.color)) return false
        val kinds = f.ink || f.highlights || f.shapes || f.tape
        if (!kinds) return true
        return when {
            v.style.tool == PenTool.Tape -> f.tape
            v.style.tool == PenTool.Highlighter -> f.highlights
            v.shape != null -> f.shapes
            else -> f.ink
        }
    }

    /** Colors within a small distance count as the same (PEN-11 asks ΔE 5; RGB distance here). */
    private fun sameColor(a: String, b: String): Boolean {
        val x = InkColor.toArgb(a)
        val y = InkColor.toArgb(b)
        val d = abs(((x shr 16) and 255) - ((y shr 16) and 255)) + abs(((x shr 8) and 255) - ((y shr 8) and 255)) + abs((x and 255) - (y and 255))
        return d <= 24
    }

    override fun eraseStrokesFiltered(path: List<InkPoint>, radius: Float, filter: EraseFilter): PageChange = synchronized(page) {
        val hit = strokeList().filter { editable(it) && matches(it.view, filter) && Geometry.pathTouchesOutline(path, radius, it.view.outline, it.view.bbox) }
        page.apply(StubPage.Step(hit, emptyList()))
    }

    override fun erasePartialFiltered(path: List<InkPoint>, radius: Float, filter: EraseFilter): PageChange = synchronized(page) {
        // The stub cuts whole strokes for filtered erasing, and uses the M1 cut otherwise.
        if (!filter.isActive) return page.erasePartial(path, radius)
        eraseStrokesFiltered(path, radius, filter)
    }

    override fun eraseAll(filter: EraseFilter): PageChange = synchronized(page) {
        page.apply(StubPage.Step(strokeList().filter { editable(it) && matches(it.view, filter) }, emptyList()))
    }

    override fun countMatching(filter: EraseFilter): Int = synchronized(page) {
        strokeList().count { editable(it) && matches(it.view, filter) }
    }

    // Clipboard

    override fun copy(sel: CanvasSelection): String = synchronized(page) {
        val strokes = sel.strokes.mapNotNull { page.strokes[it] }.map { s ->
            linkedMapOf(
                "tool" to s.view.style.tool.name.lowercase(), "color" to s.view.style.color, "width" to s.view.style.width,
                "shape" to s.view.shape?.let { Json.parse(it) }, "pts" to s.points.flatMap { listOf(it.x, it.y, it.pressure.takeIf { p -> !p.isNaN() } ?: 0.5f) },
            )
        }
        val objects = sel.objects.mapNotNull { page.objects[it] }.map { Json.parse(it.json) }
        Json.write(linkedMapOf("format" to "org.inkstead.inkj", "version" to 1, "strokes" to strokes, "objects" to objects))
    }

    override fun paste(fragment: String, x: Float, y: Float): PageChange = synchronized(page) {
        val m = Json.obj(fragment)
        val strokes = m.list("strokes").orEmpty().mapNotNull { it as? Map<*, *> }.mapNotNull { s ->
            @Suppress("UNCHECKED_CAST")
            val sm = s as Map<String, Any?>
            val tool = PenTool.entries.firstOrNull { it.name.equals(sm.str("tool"), ignoreCase = true) } ?: PenTool.Ballpoint
            val pts = sm.list("pts").orEmpty().map { (it as Number).toFloat() }.chunked(3).mapIndexed { i, c -> InkPoint(c[0], c[1], c.getOrElse(2) { 0.5f }, Float.NaN, Float.NaN, i) }
            if (pts.isEmpty()) null else Triple(StrokeStyle(tool, sm.str("color") ?: "#1A1A1AFF", sm.num("width") ?: 1f), pts, (sm["shape"])?.let { Json.write(it) })
        }
        @Suppress("UNCHECKED_CAST")
        val objects = m.list("objects").orEmpty().mapNotNull { it as? Map<String, Any?> }
        val boxes = strokes.flatMap { it.second }.map { InkRect(it.x, it.y, 0f, 0f) } + objects.map { StubCanvasObjects.fromMap(it).bounds }
        val box = InkRect.unionOf(boxes) ?: return PageChange.None
        var dx = x - (box.x + box.width / 2)
        var dy = y - (box.y + box.height / 2)
        // Keep pasted content on a fixed page (PAG-14).
        if (page.kind != "whiteboard") {
            dx = dx.coerceIn(-box.x, max(-box.x, page.width - box.right))
            dy = dy.coerceIn(-box.y, max(-box.y, page.height - box.bottom))
        }
        val group = HashMap<String, String>()
        val added = strokes.map { (style, pts, shape) ->
            val like = StrokeView("", style, InkRect(0f, 0f, 0f, 0f), FloatArray(0), 1f, layer = layers.active, shape = shape)
            page.makeStroke(style, pts.map { it.copy(x = it.x + dx, y = it.y + dy) }, like = like)
        }
        val addedObjects = objects.map { o ->
            val mm = LinkedHashMap(o)
            mm["id"] = StubCore.newId("o")
            mm["layer"] = layers.active
            mm["z"] = page.nextZ()
            (o["group"] as? String)?.let { g -> mm["group"] = group.getOrPut(g) { StubCore.newId("g") } }
            val b = StubCanvasObjects.fromMap(o)
            mm["x"] = b.x + dx
            mm["y"] = b.y + dy
            withPath(StubCanvasObjects.fromMap(mm))
        }
        page.apply(StubPage.Step(emptyList(), added, emptyList(), addedObjects))
    }

    override fun fragmentSvg(fragment: String): String {
        val tmp = StubPage("p-fragment", "blank")
        val canvas = StubCanvasPage(tmp, StubLayers())
        canvas.paste(fragment, PenDefaults.A4_WIDTH / 2, PenDefaults.A4_HEIGHT / 2)
        val box = canvas.contentBounds()
        val body = tmp.svg().substringAfter('>').substringBeforeLast("</svg>")
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"${box.x} ${box.y} ${max(box.width, 1f)} ${max(box.height, 1f)}\">$body</svg>"
    }

    override fun contentBounds(): InkRect = synchronized(page) {
        InkRect.unionOf(strokeList().map { it.view.bbox } + page.objects.values.map { it.bounds }) ?: InkRect(0f, 0f, 0f, 0f)
    }

    override fun minimapSvg(): String = synchronized(page) {
        val box = contentBounds()
        val rects = (strokeList().map { it.view.bbox } + page.objects.values.map { it.bounds })
            .joinToString("") { "<rect x=\"${it.x}\" y=\"${it.y}\" width=\"${it.width}\" height=\"${it.height}\"/>" }
        "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"${box.x} ${box.y} ${max(box.width, 1f)} ${max(box.height, 1f)}\">$rects</svg>"
    }
}

/** Word grouping and line layout for the stub's reflow (PEN-25). */
object StubCanvasReflow {
    /** Groups items whose boxes overlap or nearly touch horizontally on the same line into words. */
    fun words(items: List<Pair<String, InkRect>>): List<Pair<List<String>, InkRect>> {
        val sorted = items.sortedWith(compareBy({ it.second.y }, { it.second.x }))
        val words = ArrayList<Pair<MutableList<String>, InkRect>>()
        for ((id, b) in sorted) {
            val i = words.indexOfFirst { (_, w) ->
                val gap = max(4f, w.height * 0.25f)
                b.x <= w.right + gap && b.right >= w.x - gap && b.y <= w.bottom && b.bottom >= w.y
            }
            if (i < 0) {
                words += mutableListOf(id) to b
            } else {
                val (ids, w) = words[i]
                ids += id
                words[i] = ids to w.union(b)
            }
        }
        return words
    }

    /** Places words left to right (or right to left) in lines no wider than [width]; returns offsets. */
    fun layout(words: List<Pair<List<String>, InkRect>>, left: Float, top: Float, width: Float, rtl: Boolean): List<Pair<List<String>, Pair<Float, Float>>> {
        if (words.isEmpty()) return emptyList()
        val lineHeight = words.maxOf { it.second.height } * 1.4f
        val space = words.map { it.second.height }.average().toFloat() * 0.5f
        val ordered = words.sortedWith(compareBy({ (it.second.y / lineHeight).toInt() }, { if (rtl) -it.second.right else it.second.x }))
        val out = ArrayList<Pair<List<String>, Pair<Float, Float>>>()
        var x = 0f
        var line = 0
        for ((ids, b) in ordered) {
            if (x > 0f && x + b.width > width) {
                line++
                x = 0f
            }
            val targetX = if (rtl) left + width - x - b.width else left + x
            val targetY = top + line * lineHeight
            out += ids to ((targetX - b.x) to (targetY - b.y))
            x += b.width + space
        }
        return out
    }
}

internal class StubCanvasNotebook(private val nb: StubNotebook) : CanvasNotebook {
    val layers = StubLayers()
    private val outline = ArrayList<OutlineItem>()
    private var openInRead = false
    private val assets = HashMap<String, File>()

    override fun pages(): List<PageSummary> = nb.pages()

    override fun layers(pageId: String): List<LayerInfo> = synchronized(layers) {
        val now = System.currentTimeMillis()
        // Deleted layers stay restorable for 30 days (PEN-20).
        layers.list.removeAll { it.deletedAt != null && now - it.deletedAt!! > 30L * DAY_MS }
        layers.list.map { layers.info(it, pageId) }.sortedWith(compareBy({ it.isDeleted }, { -it.order }))
    }

    override fun addLayer(name: String, above: String?): LayerInfo = synchronized(layers) {
        require(layers.live().size < 64) { "A notebook has at most 64 layers" }
        val layer = StubLayer(StubCore.newId("l"), name)
        val at = above?.let { id -> layers.list.indexOfFirst { it.id == id } + 1 }?.takeIf { it > 0 } ?: layers.list.size
        layers.list.add(at, layer)
        layers.info(layer, "")
    }

    override fun updateLayer(info: LayerInfo): Unit = synchronized(layers) {
        val l = layers.find(info.id) ?: return
        l.name = info.name
        l.visible = info.visible
        l.locked = info.locked
        l.opacity = info.opacity.coerceIn(0f, 1f)
    }

    override fun setLayerHiddenOn(id: String, pageId: String, hidden: Boolean): Unit = synchronized(layers) {
        val l = layers.find(id) ?: return
        if (hidden) l.hiddenOn += pageId else l.hiddenOn -= pageId
    }

    override fun moveLayer(id: String, to: Int): Unit = synchronized(layers) {
        val l = layers.find(id) ?: return
        val live = layers.live().toMutableList()
        live.remove(l)
        live.add(to.coerceIn(0, live.size), l)
        val deleted = layers.list.filter { it.deletedAt != null }
        layers.list.clear()
        layers.list += live
        layers.list += deleted
    }

    override fun duplicateLayer(id: String): LayerInfo = synchronized(layers) {
        val l = layers.find(id) ?: throw NoSuchElementException("No layer $id")
        val copy = StubLayer(StubCore.newId("l"), l.name + " 2", l.visible, false, l.opacity)
        layers.list.add(layers.list.indexOf(l) + 1, copy)
        for (page in nb.pages) {
            val strokes = page.strokes.values.filter { it.view.layer == id }
            strokes.forEach { s ->
                val like = StrokeView("", s.view.style, s.view.bbox, s.view.outline, s.view.opacity, copy.id, "", s.view.shape, s.view.fillOutline, s.view.fillColor, s.view.pattern, null, null)
                val c = page.makeStroke(s.view.style, s.points, like = like)
                page.strokes[c.view.id] = c
            }
        }
        layers.info(copy, "")
    }

    override fun deleteLayer(id: String): Unit = synchronized(layers) {
        val l = layers.find(id) ?: return
        require(layers.live().size > 1) { "A notebook keeps at least one layer" }
        l.deletedAt = System.currentTimeMillis()
        if (layers.active == id) layers.active = layers.live().last().id
    }

    override fun restoreLayer(id: String): Unit = synchronized(layers) {
        layers.find(id)?.deletedAt = null
    }

    override fun mergeLayerDown(id: String): Unit = synchronized(layers) {
        val live = layers.live()
        val i = live.indexOfFirst { it.id == id }
        if (i <= 0) return
        val below = live[i - 1]
        for (page in nb.pages) {
            page.strokes.values.filter { it.view.layer == id }.forEach { s ->
                val v = s.view
                page.strokes[v.id] = StubStroke(StrokeView(v.id, v.style, v.bbox, v.outline, v.opacity, below.id, v.z, v.shape, v.fillOutline, v.fillColor, v.pattern, v.mirrorOf, v.group), s.points)
            }
            page.objects.values.filter { it.layer == id }.forEach { o -> page.objects[o.id] = StubCanvasObjects.patched(o, Json.patch("layer" to below.id)) }
        }
        layers.list.remove(live[i])
    }

    override fun moveItems(fromPage: String, sel: CanvasSelection, toPage: String, m: Affine) {
        synchronized(nb) {
            val from = nb.find(fromPage)
            val to = nb.find(toPage)
            val strokes = sel.strokes.mapNotNull { from.strokes[it] }
            val objects = sel.objects.mapNotNull { from.objects[it] }
            from.apply(StubPage.Step(strokes, emptyList(), objects, emptyList()))
            val moved = strokes.map { s -> to.makeStroke(s.view.style, s.points.map { it.copy(x = m.mapX(it.x, it.y), y = m.mapY(it.x, it.y)) }, id = s.view.id, like = s.view) }
            val movedObjects = objects.map { o -> StubCanvasObjects.patched(o, Json.patch("x" to m.mapX(o.x, o.y), "y" to m.mapY(o.x, o.y))) }
            to.apply(StubPage.Step(emptyList(), moved, emptyList(), movedObjects))
        }
    }

    override fun insertSpace(pageId: String, y: Float, dy: Float, pushToNext: Boolean): List<String> = synchronized(nb) {
        val page = nb.find(pageId)
        val below = page.strokes.values.filter { it.view.bbox.y >= y }
        val belowObjects = page.objects.values.filter { it.y >= y && !it.locked }
        if (below.isEmpty() && belowObjects.isEmpty()) return listOf(pageId)
        val shifted = below.map { s -> page.makeStroke(s.view.style, s.points.map { it.copy(y = it.y + dy) }, id = s.view.id, like = s.view) }
        val shiftedObjects = belowObjects.map { o -> StubCanvasObjects.patched(o, Json.patch("y" to o.y + dy)) }
        val overflow = if (pushToNext && page.kind != "whiteboard") shifted.filter { it.view.bbox.y > page.height } else emptyList()
        val overflowObjects = if (pushToNext && page.kind != "whiteboard") shiftedObjects.filter { it.y > page.height } else emptyList()
        page.apply(StubPage.Step(below, shifted - overflow.toSet(), belowObjects, shiftedObjects - overflowObjects.toSet()))
        if (overflow.isEmpty() && overflowObjects.isEmpty()) return listOf(pageId)
        // Overflow goes to the top of the next page, made if needed (PEN-25).
        val index = nb.pages.indexOf(page)
        val next = nb.pages.getOrNull(index + 1) ?: nb.find(nb.addPage(index + 1, page.template).id)
        val top = (overflow.map { it.view.bbox.y } + overflowObjects.map { it.y }).min() - PenDefaults.mm(15f)
        val moved = overflow.map { s -> next.makeStroke(s.view.style, s.points.map { it.copy(y = it.y - top) }, id = s.view.id, like = s.view) }
        val movedObjects = overflowObjects.map { o -> StubCanvasObjects.patched(o, Json.patch("y" to o.y - top)) }
        next.apply(StubPage.Step(emptyList(), moved, emptyList(), movedObjects))
        listOf(pageId, next.id)
    }

    override fun setPageLocked(pageId: String, locked: Boolean) {
        synchronized(nb) { nb.find(pageId).locked = locked; nb.touch() }
    }

    override fun openInRead(): Boolean = openInRead

    override fun setOpenInRead(read: Boolean) {
        openInRead = read
    }

    override fun addWhiteboardPage(at: Int): PageSummary = synchronized(nb) {
        val s = nb.addPage(at, "dotted")
        val page = nb.find(s.id)
        page.kind = "whiteboard"
        page.summary(nb.pages.indexOf(page))
    }

    override fun outline(): List<OutlineItem> = synchronized(outline) {
        val ids = nb.pages.map { it.id }.toSet()
        outline.map { it.copy(pageDeleted = it.pageId !in ids) }
    }

    override fun addOutline(title: String, pageId: String, y: Float, parent: String): OutlineItem = synchronized(outline) {
        val last = outline.filter { it.parent == parent }.maxOfOrNull { it.order } ?: "a0"
        val item = OutlineItem(StubCore.newId("t"), title, pageId, y, parent, StubCanvasOrder.after(last), false)
        outline += item
        item
    }

    override fun updateOutline(item: OutlineItem): Unit = synchronized(outline) {
        val i = outline.indexOfFirst { it.id == item.id }
        if (i >= 0) outline[i] = item
    }

    override fun deleteOutline(id: String): Unit = synchronized(outline) {
        // Children move up to the deleted item's parent.
        val item = outline.firstOrNull { it.id == id } ?: return
        outline.replaceAll { if (it.parent == id) it.copy(parent = item.parent) else it }
        outline.remove(item)
    }

    override fun sortOutlineByPage(): Unit = synchronized(outline) {
        val index = nb.pages.mapIndexed { i, p -> p.id to i }.toMap()
        val sorted = outline.sortedWith(compareBy({ index[it.pageId] ?: Int.MAX_VALUE }, { it.y }))
        var order = "a0"
        val next = sorted.map { item -> order = StubCanvasOrder.after(order); item.copy(order = order) }
        outline.clear()
        outline += next
    }

    override fun addAsset(bytes: ByteArray, ext: String): String {
        val src = "assets/${StubCanvas.sha16(bytes)}.${ext.lowercase()}"
        synchronized(assets) {
            assets.getOrPut(src) { File(StubCanvas.scratch, src.substringAfter('/')).also { it.writeBytes(bytes) } }
        }
        return src
    }

    override fun assetPath(src: String): String =
        synchronized(assets) { assets[src]?.path } ?: File(StubCanvas.scratch, src.substringAfterLast('/')).path

    override fun exportPdf(dest: String, pageIds: List<String>, layerIds: List<String>, tape: Boolean) {
        // A blank page per page, with the right sizes; the stub has no PDF writer.
        val sizes = pageIds.mapNotNull { id -> nb.pages.firstOrNull { it.id == id } }.map { it.width to it.height }
        File(dest).writeText(StubCanvasPdf.blank(sizes.ifEmpty { listOf(PenDefaults.A4_WIDTH to PenDefaults.A4_HEIGHT) }))
    }

    override fun placeSticker(packId: String, stickerId: String): String {
        val sticker = StubCanvasStickers.find(packId, stickerId)
        val bytes = sticker?.let { File(it.path).takeIf { f -> f.exists() }?.readBytes() } ?: "$packId/$stickerId".toByteArray()
        return addAsset(bytes, sticker?.kind ?: "svg")
    }

    override fun plannerPage(date: String): String? = synchronized(nb) {
        nb.pages.firstOrNull { it.plannerDate == date }?.id
    }

    override fun templateArt(pageId: String): TemplateArt? = synchronized(nb) {
        val page = nb.pages.firstOrNull { it.id == pageId } ?: return null
        val date = page.plannerDate ?: return null
        StubCanvasPlanner.art(nb, page, date)
    }

    private companion object {
        const val DAY_MS = 24L * 60 * 60 * 1000
    }
}

/** Fractional indexes for ordering (PAG-11, PAG-19): short base-36 strings that sort as text. */
object StubCanvasOrder {
    fun after(order: String): String {
        val digits = "0123456789abcdefghijklmnopqrstuvwxyz"
        val chars = order.toCharArray()
        for (i in chars.indices.reversed()) {
            val d = digits.indexOf(chars[i])
            if (d in 0 until digits.length - 1) {
                chars[i] = digits[d + 1]
                return String(chars, 0, i + 1)
            }
        }
        return order + "1"
    }

    /** A key between [a] and [b] (b empty means "at the end"). */
    fun between(a: String, b: String): String {
        if (b.isEmpty() || a < b && after(a) < b) return after(a)
        return a + "i"
    }
}

/** A tiny PDF writer for the stub's export: blank pages of the given sizes. */
object StubCanvasPdf {
    fun blank(sizes: List<Pair<Float, Float>>): String {
        val objects = ArrayList<String>()
        val kids = sizes.indices.joinToString(" ") { "${3 + it} 0 R" }
        objects += "<< /Type /Catalog /Pages 2 0 R >>"
        objects += "<< /Type /Pages /Kids [$kids] /Count ${sizes.size} >>"
        sizes.forEach { (w, h) -> objects += "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] >>" }
        val out = StringBuilder("%PDF-1.7\n")
        val offsets = ArrayList<Int>()
        objects.forEachIndexed { i, o ->
            offsets += out.length
            out.append(i + 1).append(" 0 obj\n").append(o).append("\nendobj\n")
        }
        val xref = out.length
        out.append("xref\n0 ").append(objects.size + 1).append("\n0000000000 65535 f \n")
        offsets.forEach { out.append("%010d 00000 n \n".format(it)) }
        out.append("trailer\n<< /Size ").append(objects.size + 1).append(" /Root 1 0 R >>\nstartxref\n").append(xref).append("\n%%EOF\n")
        return out.toString()
    }
}

internal class StubCanvasLibrary(private val lib: StubLibrary) : CanvasLibrary {
    private val blocks = HashMap<String, StubPage>()

    override fun resolveInkLink(target: String, fromPath: String): LinkTarget = synchronized(lib) {
        val t = target.trim()
        if (t.startsWith("http://") || t.startsWith("https://")) return LinkTarget("web", "", url = t)
        val inner = t.removePrefix("[[").removeSuffix("]]").substringBefore('|')
        val path = inner.substringBefore('#')
        val fragment = inner.substringAfter('#', "")
        // A link inside this notebook has no path, only the page.
        if (path.isEmpty() && fragment.startsWith("p-")) return LinkTarget("page", fromPath, pageId = fragment)
        val resolved = lib.resolveLink(path, fromPath) ?: return LinkTarget("missing", path)
        val item = lib.item(resolved)
        when (item.kind) {
            ItemKind.Notebook -> LinkTarget("page", resolved, pageId = fragment.takeIf { it.isNotEmpty() })
            ItemKind.Note -> LinkTarget("note", resolved, heading = fragment.takeIf { it.isNotEmpty() })
            else -> LinkTarget("document", resolved, page = fragment.removePrefix("page=").toIntOrNull())
        }
    }

    override fun pageBacklinks(notebookPath: String, pageId: String): List<LinkRef> = emptyList()

    override fun createWhiteboard(parent: String, title: String): LibraryItem = synchronized(lib) {
        val item = lib.createNotebookIn(parent, title)
        lib.notebooks[item.notebookId]?.pages?.firstOrNull()?.let { it.kind = "whiteboard"; it.template = "dotted" }
        item
    }

    override fun stickerPacks(): List<StickerPack> = StubCanvasStickers.packs()

    override fun stickers(packId: String, query: String, lang: String): List<Sticker> = StubCanvasStickers.stickers(packId, query, lang)

    override fun setPackHidden(id: String, hidden: Boolean) = StubCanvasStickers.setHidden(id, hidden)

    override fun exportPack(id: String, dest: String) = StubCanvasStickers.export(id, dest)

    override fun importPack(zip: String): StickerPack = StubCanvasStickers.import(zip)

    override fun stickerFromSelection(notebookId: String, pageId: String, sel: CanvasSelection, name: String, packId: String): Sticker {
        val nb = synchronized(lib) { lib.notebooks[notebookId] } ?: throw NoSuchElementException("No notebook $notebookId")
        val page = nb.find(pageId)
        val fragment = StubCanvas.page(page)!!.copy(sel)
        return StubCanvasStickers.add(packId, name, "inkj", fragment.toByteArray())
    }

    override fun stickerFromImage(png: ByteArray, name: String, packId: String): Sticker = StubCanvasStickers.add(packId, name, "png", png)

    override fun createPlanner(parent: String, spec: PlannerSpec): LibraryItem = synchronized(lib) {
        val item = lib.createNotebookIn(parent, spec.title)
        val nb = lib.notebooks.getValue(item.notebookId!!)
        StubCanvasPlanner.fill(nb, spec)
        item
    }

    override fun createInkBlock(notePath: String, width: Float, height: Float, background: String): InkBlockInfo = synchronized(blocks) {
        val stem = notePath.substringAfterLast('/').substringBeforeLast('.')
        val folder = notePath.substringBeforeLast('/', "").let { if (it.isEmpty()) "_ink" else "$it/_ink" }
        val id = StubCore.newId("k").takeLast(6).padStart(6, '0')
        val base = "$folder/$stem-$id"
        val page = StubPage(StubCore.newId("p"), background)
        page.width = width
        page.height = height
        page.kind = "inkblock"
        blocks["$base.inkj"] = page
        val svgName = "_ink/$stem-$id.svg"
        InkBlockInfo("$base.svg", "$base.inkj", "![[$svgName]]", width, height)
    }

    override fun openInkBlock(inkjPath: String): InkPageHandle = synchronized(blocks) {
        blocks[inkjPath] ?: throw NoSuchElementException("No handwriting block $inkjPath")
    }

    override fun setInkBlockSize(inkjPath: String, width: Float, height: Float) {
        synchronized(blocks) {
            val page = blocks[inkjPath] ?: throw NoSuchElementException("No handwriting block $inkjPath")
            page.width = width
            page.height = height
        }
    }
}

/** Built-in sticker packs of the stub (names in three languages) and custom packs in memory. */
internal object StubCanvasStickers {
    private class Entry(val sticker: Sticker, val names: Map<String, String>)
    private class Pack(var info: StickerPack, val entries: MutableList<Entry>)

    private val packs = LinkedHashMap<String, Pack>()

    init {
        fun pack(id: String, name: String, vararg items: Triple<String, String, String>) {
            packs[id] = Pack(
                StickerPack(id, name, builtin = true, hidden = false),
                items.map { (en, nl, ar) ->
                    val sid = en.lowercase().replace(' ', '-')
                    Entry(Sticker(sid, en, listOf(en.lowercase(), nl.lowercase(), ar), "svg", "builtin/$id/$sid.svg"), mapOf("en" to en, "nl" to nl, "ar" to ar))
                }.toMutableList(),
            )
        }
        pack("school", "School", Triple("Star", "Ster", "نجمة"), Triple("Check", "Vinkje", "علامة صح"), Triple("Pencil", "Potlood", "قلم رصاص"))
        pack("planner", "Planner", Triple("Pin", "Punaise", "دبوس"), Triple("Heart", "Hart", "قلب"), Triple("Sun", "Zon", "شمس"))
        pack("arrows", "Arrows and shapes", Triple("Arrow", "Pijl", "سهم"), Triple("Circle", "Cirkel", "دائرة"))
        pack("nature", "Nature", Triple("Leaf", "Blad", "ورقة شجر"), Triple("Flower", "Bloem", "زهرة"))
        pack("emoji", "Emoji", Triple("Smile", "Glimlach", "ابتسامة"), Triple("Thumbs up", "Duim omhoog", "إعجاب"))
    }

    @Synchronized
    fun packs(): List<StickerPack> = packs.values.map { it.info }

    @Synchronized
    fun stickers(packId: String, query: String, lang: String): List<Sticker> {
        val q = query.trim().lowercase()
        val list = if (packId.isEmpty()) packs.values.filterNot { it.info.hidden }.flatMap { it.entries } else packs[packId]?.entries.orEmpty()
        return list.filter { e -> q.isEmpty() || e.sticker.keywords.any { it.contains(q) } || e.names.values.any { it.lowercase().contains(q) } }
            .map { e -> e.sticker.copy(name = e.names[lang] ?: e.sticker.name) }
    }

    @Synchronized
    fun find(packId: String, stickerId: String): Sticker? = packs[packId]?.entries?.firstOrNull { it.sticker.id == stickerId }?.sticker

    @Synchronized
    fun setHidden(id: String, hidden: Boolean) {
        packs[id]?.let { it.info = it.info.copy(hidden = hidden) }
    }

    @Synchronized
    fun add(packId: String, name: String, kind: String, bytes: ByteArray): Sticker {
        val pack = packs.getOrPut(packId) { Pack(StickerPack(packId, "My stickers", builtin = false, hidden = false), ArrayList()) }
        val id = StubCore.newId("st")
        val file = File(StubCanvas.scratch, "$id.$kind").apply { writeBytes(bytes) }
        val sticker = Sticker(id, name, listOf(name.lowercase()), kind, file.path)
        pack.entries += Entry(sticker, mapOf("en" to name))
        return sticker
    }

    @Synchronized
    fun export(id: String, dest: String) {
        val pack = packs[id] ?: throw NoSuchElementException("No pack $id")
        java.util.zip.ZipOutputStream(File(dest).outputStream()).use { zip ->
            val list = pack.entries.map { e ->
                linkedMapOf("id" to e.sticker.id, "name" to e.sticker.name, "keywords" to e.sticker.keywords, "src" to File(e.sticker.path).name)
            }
            zip.putNextEntry(java.util.zip.ZipEntry("stickers.json"))
            zip.write(Json.write(linkedMapOf("id" to pack.info.id, "name" to pack.info.name, "stickers" to list)).toByteArray())
            zip.closeEntry()
            for (e in pack.entries) {
                val f = File(e.sticker.path)
                if (!f.exists()) continue
                zip.putNextEntry(java.util.zip.ZipEntry(f.name))
                zip.write(f.readBytes())
                zip.closeEntry()
            }
        }
    }

    @Synchronized
    fun import(zipPath: String): StickerPack {
        val files = HashMap<String, ByteArray>()
        java.util.zip.ZipInputStream(File(zipPath).inputStream()).use { zip ->
            while (true) {
                val e = zip.nextEntry ?: break
                files[e.name] = zip.readBytes()
            }
        }
        val meta = Json.obj(String(files["stickers.json"] ?: throw IllegalArgumentException("Not a sticker pack")))
        val id = StubCore.newId("pack")
        val pack = Pack(StickerPack(id, meta.str("name") ?: "Stickers", builtin = false, hidden = false), ArrayList())
        packs[id] = pack
        for (s in meta.list("stickers").orEmpty().mapNotNull { it as? Map<*, *> }) {
            val src = s["src"] as? String ?: continue
            val bytes = files[src] ?: continue
            val name = s["name"] as? String ?: src
            val file = File(StubCanvas.scratch, "${StubCore.newId("st")}-$src").apply { writeBytes(bytes) }
            pack.entries += Entry(Sticker(s["id"] as? String ?: src, name, listOf(name.lowercase()), src.substringAfterLast('.'), file.path), mapOf("en" to name))
        }
        return pack.info
    }
}
