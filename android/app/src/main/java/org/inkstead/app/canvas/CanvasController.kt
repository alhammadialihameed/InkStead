// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.CanvasNotebook
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.CanvasPage
import org.inkstead.app.ink.CanvasSelection
import org.inkstead.app.ink.PageVideo
import org.inkstead.app.ink.StickyNote
import org.inkstead.app.ink.CommitOptions
import org.inkstead.app.ink.CommitResult
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.EraseFilter
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.Json
import org.inkstead.app.ink.LayerInfo
import org.inkstead.app.ink.LineStyle
import org.inkstead.app.ink.LinkTarget
import org.inkstead.app.ink.Measurement
import org.inkstead.app.ink.MirrorAxis
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.OutlineItem
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.PenDefaults
import org.inkstead.app.ink.PenStyle
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.RulerPose
import org.inkstead.app.ink.Selection
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.TemplateArt
import org.inkstead.app.library.LinkRef
import org.inkstead.app.planner.EventBox

/** Short messages the canvas shows after an action (a snackbar on Android). */
enum class CanvasNotice { Copied, Pasted, Erased, NothingToErase, LayerLocked, PageLocked, MovedToPage, Grouped, Locked, Unlocked, Restyled, Restored, SpaceInserted, Exported, Scribbled, ShapesConverted, NoShape, Cut, Duplicated, Straightened, MovedToLayer, SpaceAbove, LockedLeftOut, VideoTooBig, VideoCannotPlay, PointsThinned, CircleSelectTip }

/** The shape panel's styling of one shape kind; the color and width come from the pen (PEN-19). */
data class ShapeStyling(val fill: String? = null, val heads: String = "none", val lineStyle: LineStyle = LineStyle.Solid) {
    companion object {
        /** A shape not drawn before: no fill, no heads, a solid line. */
        val Standard = ShapeStyling()
    }
}

/** How many times circle to lasso explains itself (PEN-35 T15). */
const val CIRCLE_TIPS = 3

/** A new sticker's side in pt, as on iOS. */
const val STICKER_SIZE = 96f

/** The core refuses a layer past this many live ones (PEN-20). */
const val MAX_LAYERS = 64

/** The text box or table cell being typed in. */
data class TextTarget(val objectId: String, val cell: String? = null)

/** What the M4 tools keep between gestures; everything here is per device and in memory. */
data class CanvasState(
    /** The video playing in place (PAG-27), and the ms it starts from when a tap on tied ink started it. */
    val playingVideo: String? = null,
    val playFromMs: Long? = null,
    val layers: List<LayerInfo> = emptyList(),
    val activeLayer: String = "",
    val outline: List<OutlineItem> = emptyList(),
    /** A kind of the 24-shape panel, or "auto" to fit whatever is drawn (PEN-19). */
    val shapeKind: String = "auto",
    val shapeFill: String? = null,
    val lineStyle: LineStyle = LineStyle.Solid,
    val heads: String = "none",
    /** The last styling of each shape kind drawn this session (PEN-19). */
    val shapeStylings: Map<String, ShapeStyling> = emptyMap(),
    /** Opacity per pen from the pen box (flow 2, Pen settings A2), 0.1 to 1; strokes keep it. */
    val penOpacity: Map<PenTool, Float> = emptyMap(),
    /** The ruler, set square or protractor on the page, or null (PEN-21). */
    val ruler: RulerPose? = null,
    val mirror: MirrorAxis? = null,
    val readMode: Boolean = false,
    /** Tape strokes opened by a tap; never saved (PEN-22). */
    val openTape: Set<String> = emptySet(),
    val measurement: Measurement? = null,
    val editing: TextTarget? = null,
    /** The Restyle slider while it is open (PEN-27), 0 to 1. */
    val restyle: Float? = null,
    val restylePreview: List<StrokeView> = emptyList(),
    val zoomWindow: ZoomWindow? = null,
    val art: TemplateArt? = null,
    val events: List<EventBox> = emptyList(),
    val backlinks: List<LinkRef> = emptyList(),
    /**
     * The points of a polyline, closed polyline or curve being made tap by tap (PEN-33), `x0, y0,
     * ...` in page pt on [pointShapePage]; empty when none is being made.
     */
    val pointShape: List<Float> = emptyList(),
    val pointShapePage: String = "",
    val notice: CanvasNotice? = null,
    val noticeCount: Int = 0,
    /** The notice's count is of strokes alone ("14 strokes"), not of mixed items ("3 items"). */
    val noticeStrokes: Boolean = false,
    val prefs: CanvasPrefs = CanvasPrefs(),
)

/**
 * The M4 part of the editor without any Android code: layers, outline, the lasso actions, objects,
 * tidying, links and the per-device tool state. It works on the [EditorController]'s canvas
 * companions and hands every change back to it, so the scene and the undo buttons stay in step.
 * With no canvas (the stub without M4, or an old core) every action does nothing.
 */
class CanvasController(val editor: EditorController, prefs: CanvasPrefs = CanvasPrefs()) {
    var state = CanvasState(prefs = prefs)
        private set
    private val listeners = ArrayList<(CanvasState) -> Unit>()

    /** Asked to open a link target (another page, a note, a document or a web address). */
    var onOpenLink: (LinkTarget) -> Unit = {}

    val isAvailable: Boolean get() = editor.canvasPage != null

    private val page: CanvasPage? get() = editor.canvasPage
    private val notebook: CanvasNotebook? get() = editor.canvasNotebook
    private val pageId: String get() = editor.state.currentPage.id

    init {
        applyPrefs(prefs)
        editor.commitOptions = {
            CommitOptions(scribble = state.prefs.scribbleToErase, mirror = state.mirror, ruler = state.ruler)
        }
        editor.penStyleFor = { penStyle(it) }
        editor.onLockedSkipped = { notify(CanvasNotice.LockedLeftOut, it) }
        val pageWatch = object : (org.inkstead.app.ink.EditorState) -> Unit {
            private var lastPage = ""
            override fun invoke(s: org.inkstead.app.ink.EditorState) {
                val id = s.pages.getOrNull(s.currentIndex)?.id ?: return
                if (id != lastPage) {
                    lastPage = id
                    pageShown()
                }
            }
        }
        editor.addStateListener(pageWatch)
        // Switching tools finishes a point-by-point shape at its last point, never discards it (PEN-33 T10).
        editor.addStateListener { s -> if (state.pointShape.isNotEmpty() && s.tool != EditorTool.Shapes) finishPointShape() }
        // Another page finishes it too, on its own page (T10): before, it was dropped.
        editor.onLeavingPage = { if (state.pointShape.isNotEmpty()) finishPointShape() }
        // The editor can have its page open already; without this the first page of a planner
        // showed no template art until another page was opened.
        pageWatch(editor.state)
    }

    fun addListener(l: (CanvasState) -> Unit) { listeners += l }
    fun removeListener(l: (CanvasState) -> Unit) { listeners -= l }

    private fun update(block: (CanvasState) -> CanvasState) {
        val next = block(state)
        if (next == state) return
        state = next
        listeners.toList().forEach { it(next) }
    }

    fun notify(notice: CanvasNotice, count: Int = 0, strokes: Boolean = false) =
        update { it.copy(notice = notice, noticeCount = count, noticeStrokes = strokes) }
    fun noticeShown() = update { it.copy(notice = null, noticeCount = 0, noticeStrokes = false) }

    // Settings

    fun setPrefs(prefs: CanvasPrefs) {
        applyPrefs(prefs)
        update { it.copy(prefs = prefs) }
    }

    private fun applyPrefs(p: CanvasPrefs) {
        editor.eraseFilter = p.eraseFilter
        editor.lassoMostly = p.lassoMostly
        editor.lassoKinds = p.lassoKinds
        editor.lassoRect = p.lassoRect
    }

    /** The full pen style for a stroke: line style, fill and calligraphy settings (PEN-19, PEN-28). */
    fun penStyle(s: StrokeStyle): PenStyle {
        val p = state.prefs
        val o = opacityOf(s.tool)
        return when (s.tool) {
            PenTool.Tape -> PenStyle(PenTool.Tape, p.tapeColor, p.tapeWidth, pattern = p.tapePattern)
            PenTool.Calligraphy -> PenStyle(s.tool, s.color, s.width, nibAngle = p.nibAngle, ratio = p.nibRatio, opacity = o)
            PenTool.SoftPaint -> PenStyle(s.tool, s.color, s.width, opacity = PenDefaults.opacity(s.tool) * o)
            PenTool.Watercolor -> PenStyle(s.tool, s.color, s.width, opacity = o, wetness = p.watercolorWetness, texture = p.watercolorTexture)
            else -> PenStyle(s.tool, s.color, s.width, lineStyle = state.lineStyle, opacity = o)
        }
    }

    /** The pen box's opacity of [tool]; 1 until it is changed. */
    fun opacityOf(tool: PenTool): Float = state.penOpacity[tool] ?: 1f

    fun setPenOpacity(tool: PenTool, opacity: Float) =
        update { it.copy(penOpacity = it.penOpacity + (tool to opacity.coerceIn(0.1f, 1f))) }

    /** The style the shape tool draws with: the last pen, plus the panel's fill and heads. */
    fun shapeStyle(): PenStyle {
        val pen = editor.state.penStyle
        val base = PenStyle(pen.tool, pen.color, pen.width, lineStyle = state.lineStyle)
        return base.copy(fill = state.shapeFill, heads = state.heads)
    }

    /** Picks a shape kind; its last styling (fill, heads, line style) comes back with it (PEN-19). */
    fun setShapeKind(kind: String) {
        if (kind == state.shapeKind) return
        // Picking another shape finishes a point-by-point one at its last point (PEN-33 T10).
        if (state.pointShape.isNotEmpty()) finishPointShape()
        update { setShapeKindOf(it, kind) }
    }

    private fun setShapeKindOf(it: CanvasState, kind: String): CanvasState {
        val kept = it.shapeStylings + (it.shapeKind to ShapeStyling(it.shapeFill, it.heads, it.lineStyle))
        val next = kept[kind] ?: ShapeStyling.Standard
        return it.copy(shapeKind = kind, shapeStylings = kept, shapeFill = next.fill, heads = next.heads, lineStyle = next.lineStyle)
    }
    fun setShapeFill(fill: String?) = update { it.copy(shapeFill = fill) }
    fun setLineStyle(style: LineStyle) = update { it.copy(lineStyle = style) }
    fun setHeads(heads: String) = update { it.copy(heads = heads) }

    // Circle to lasso (PEN-35)

    /**
     * At the hold of a stroke (PEN-35 T11): when "Circle to select" is on and the stroke is a closed
     * loop around ink or objects, selects what it holds by the lasso's own rule and returns true;
     * the stroke is never committed, so there is nothing to undo. The first [CIRCLE_TIPS] times it
     * says how it works. False: hold to shape goes on as before.
     */
    fun circleToLasso(points: List<org.inkstead.app.ink.InkPoint>, style: PenStyle): Boolean {
        if (!state.prefs.circleToSelect || points.size < 8) return false
        val p = page ?: return false
        val fillMode = style.tool == PenTool.Highlighter && editor.state.highlighterFill
        val flat = FloatArray(points.size * 2).also { a -> points.forEachIndexed { i, pt -> a[2 * i] = pt.x; a[2 * i + 1] = pt.y } }
        val sel = runCatching { p.circleToLasso(style.tool, fillMode, flat, editor.lassoMostly, editor.lassoKinds) }.getOrNull()
        if (sel == null || sel.isEmpty) return false
        if (!editor.select(sel)) return false
        if (state.prefs.circleTipsShown < CIRCLE_TIPS) {
            setPrefs(state.prefs.copy(circleTipsShown = state.prefs.circleTipsShown + 1))
            notify(CanvasNotice.CircleSelectTip)
        }
        return true
    }

    // More shapes (PEN-33)

    /** The shape panel's groups from the core (the stub's copy without it). */
    fun shapePanelGroups(): List<org.inkstead.app.ink.ShapePanelGroup> =
        runCatching { editor.canvas?.geometry?.shapePanelGroups() }.getOrNull()?.takeIf { it.isNotEmpty() }
            ?: org.inkstead.app.ink.StubCanvasGeometry.panelGroups

    /** The shapes the panel rings as new. */
    fun shapeNewKinds(): Set<String> =
        (runCatching { editor.canvas?.geometry?.shapeNewKinds() }.getOrNull() ?: org.inkstead.app.ink.StubCanvasGeometry.newKinds).toSet()

    /** True when the picked shape is made point by point (polyline, closed polyline, curve). */
    val pointKindPicked: Boolean
        get() = runCatching { editor.canvas?.geometry?.isPointKind(state.shapeKind) }.getOrNull() == true

    /**
     * A pen tap while a point-by-point shape is made (PEN-33 T10): adds a point, closes the shape on
     * its first point or finishes it on its last point or with a double tap. Returns what it did.
     */
    fun pointTap(x: Float, y: Float, doubleTap: Boolean): String {
        val g = editor.canvas?.geometry ?: return "add"
        val pts = if (state.pointShapePage == pageId) state.pointShape else emptyList()
        val what = runCatching { g.pointShapeTap(pts.toFloatArray(), x, y, doubleTap) }.getOrDefault("add")
        when (what) {
            "close" -> finishPointShape(closed = true)
            "finish" -> finishPointShape()
            else -> update { it.copy(pointShape = pts + listOf(x, y), pointShapePage = pageId) }
        }
        return what
    }

    /** The shape the points made so far draw, with [extra] (the pen) at the end; null with fewer than two. */
    fun pointShapePreview(extra: Pair<Float, Float>? = null): org.inkstead.app.ink.PointShape? {
        val g = editor.canvas?.geometry ?: return null
        val pts = if (state.pointShapePage == pageId) state.pointShape else emptyList()
        val all = if (extra != null) pts + listOf(extra.first, extra.second) else pts
        if (all.size < 4) return null
        return runCatching { g.pointShape(state.shapeKind, all.toFloatArray(), false) }.getOrNull()
    }

    /**
     * Makes the point-by-point shape at its last point ([closed]: joined to its first). One point
     * makes nothing; over 500 points the core thins them and this says so once.
     */
    private var thinnedSaid = false

    fun finishPointShape(closed: Boolean = false) {
        val pts = state.pointShape
        val onPage = state.pointShapePage == pageId
        update { it.copy(pointShape = emptyList(), pointShapePage = "") }
        if (!onPage || pts.size < 4) return
        val g = editor.canvas?.geometry ?: return
        val p = page ?: return
        if (editor.refuseLocked()) return
        val shape = runCatching { g.pointShape(state.shapeKind, pts.toFloatArray(), closed) }.getOrNull() ?: return
        guarded { apply(p.addShape(shapeStyle(), shape.fit)) } ?: return
        // Said once while the notebook is open, as on iOS and HarmonyOS (T10).
        if (shape.thinned && !thinnedSaid) {
            thinnedSaid = true
            notify(CanvasNotice.PointsThinned)
        }
    }

    /**
     * The selected shape whose handles can be dragged (PEN-33 T11, T12): one shape stroke with
     * handles, unturned and unscaled since it was drawn, with how far it was moved ([ShapeTarget.dx],
     * [ShapeTarget.dy]): the core keeps a shape's fields as drawn and its moves in the stroke's
     * transform, which the stroke view leaves out. Null otherwise; the box handles still work then.
     */
    fun shapeTarget(): ShapeTarget? {
        val sel = editor.state.selection ?: return null
        if (sel.ids.size != 1 || sel.objects.isNotEmpty()) return null
        val view = editor.scene[sel.ids[0]] ?: return null
        val params = view.shape ?: return null
        targetCache?.let { (v, t) -> if (v === view) return t }
        val t = shapeTargetOf(view, params)
        targetCache = view to t
        return t
    }

    private var targetCache: Pair<StrokeView, ShapeTarget?>? = null

    private fun shapeTargetOf(view: StrokeView, params: String): ShapeTarget? {
        val g = editor.canvas?.geometry ?: return null
        val handles = runCatching { g.shapeHandles(params) }.getOrNull().orEmpty()
        if (handles.isEmpty()) return null
        val h = handles[0]
        val drawn = runCatching { g.dragShapeHandle(params, h.id, h.x, h.y, false) }.getOrNull()?.fit ?: return null
        val (dx, dy) = shapeOffset(drawn.outline, view.bbox, view.style.width) ?: return null
        return ShapeTarget(view.id, params, dx, dy, handles, view.style)
    }

    /**
     * Commits a handle drag (PEN-33 T11): the stroke takes [fit] in one undo step and stays
     * selected. False when the core refused it (a locked layer).
     */
    fun reshape(target: ShapeTarget, fit: org.inkstead.app.ink.ShapeFit): Boolean {
        val p = page ?: return false
        if (editor.refuseLocked()) return false
        val change = try {
            p.reshape(target.strokeId, fit)
        } catch (e: Exception) {
            notify(CanvasNotice.LayerLocked)
            return false
        }
        apply(change)
        editor.reselect(Selection(listOf(target.strokeId), InkRect(0f, 0f, 0f, 0f)))
        return true
    }

    // Page changes

    private fun pageShown() {
        refreshLayers()
        val art = notebook?.let { nb -> runCatching { nb.templateArt(pageId) }.getOrNull() }
        update { it.copy(openTape = emptySet(), measurement = null, editing = null, restyle = null, restylePreview = emptyList(), art = art, events = emptyList()) }
        refreshBacklinks()
    }

    private fun apply(change: PageChange?) {
        if (change != null && !change.isEmpty) editor.applyChange(change)
    }

    private inline fun <T> guarded(block: () -> T): T? = try {
        block()
    } catch (e: IllegalStateException) {
        notify(CanvasNotice.LayerLocked)
        null
    }

    private val selection: CanvasSelection? get() = editor.state.selection?.canvas?.takeIf { !it.isEmpty }

    private fun reselect(sel: CanvasSelection) = editor.reselect(Selection(sel.strokes, InkRect(0f, 0f, 0f, 0f), sel.objects))

    // Layers (PEN-20)

    fun refreshLayers() {
        val nb = notebook ?: return
        val list = runCatching { nb.layers(pageId) }.getOrDefault(emptyList())
        editor.scene.setLayers(list)
        val active = state.activeLayer.takeIf { id -> list.any { it.id == id && !it.isDeleted } }
            ?: list.lastOrNull { !it.isDeleted }?.id.orEmpty()
        update { it.copy(layers = list, activeLayer = active) }
        if (active.isNotEmpty()) runCatching { page?.setActiveLayer(active) }
    }

    /** Layers bottom to top that are not deleted, and the deleted ones for "Deleted layers". */
    val liveLayers: List<LayerInfo> get() = state.layers.filter { !it.isDeleted }.sortedBy { it.order }
    val deletedLayers: List<LayerInfo> get() = state.layers.filter { it.isDeleted }

    fun setActiveLayer(id: String) {
        runCatching { page?.setActiveLayer(id) }
        update { it.copy(activeLayer = id) }
    }

    /** False at [MAX_LAYERS] live layers; Add, Duplicate and Restore are off then. */
    val canAddLayer: Boolean get() = liveLayers.size < MAX_LAYERS

    fun addLayer(name: String) {
        val nb = notebook ?: return
        if (!canAddLayer) return
        val above = if (state.prefs.newLayerAbove) state.activeLayer.ifEmpty { null } else null
        val info = runCatching { nb.addLayer(name, above) }.getOrNull() ?: return
        refreshLayers()
        setActiveLayer(info.id)
        layersChanged()
    }

    private fun layersChanged() {
        refreshLayers()
        editor.reloadPage()
    }

    private fun layer(id: String) = state.layers.firstOrNull { it.id == id }

    fun renameLayer(id: String, name: String) {
        val l = layer(id) ?: return
        notebook?.updateLayer(l.copy(name = name.trim().ifEmpty { l.name }))
        refreshLayers()
    }

    fun setLayerVisible(id: String, visible: Boolean) {
        val l = layer(id) ?: return
        notebook?.updateLayer(l.copy(visible = visible))
        layersChanged()
    }

    fun setLayerLocked(id: String, locked: Boolean) {
        val l = layer(id) ?: return
        notebook?.updateLayer(l.copy(locked = locked))
        layersChanged()
    }

    fun setLayerOpacity(id: String, opacity: Float) {
        val l = layer(id) ?: return
        notebook?.updateLayer(l.copy(opacity = opacity.coerceIn(0.1f, 1f)))
        layersChanged()
    }

    fun setLayerHiddenOnPage(id: String, hidden: Boolean) {
        notebook?.setLayerHiddenOn(id, pageId, hidden)
        layersChanged()
    }

    fun moveLayer(id: String, to: Int) {
        notebook?.moveLayer(id, to)
        layersChanged()
    }

    fun duplicateLayer(id: String) {
        if (!canAddLayer) return
        runCatching { notebook?.duplicateLayer(id) }
        layersChanged()
    }

    /** Soft delete for 30 days; the last live layer cannot go (PEN-20). */
    fun deleteLayer(id: String): Boolean {
        if (liveLayers.size <= 1) return false
        notebook?.deleteLayer(id)
        layersChanged()
        return true
    }

    fun restoreLayer(id: String) {
        if (!canAddLayer) return
        runCatching { notebook?.restoreLayer(id) }
        layersChanged()
    }

    fun mergeLayerDown(id: String) {
        if (liveLayers.firstOrNull()?.id == id) return
        notebook?.mergeLayerDown(id)
        layersChanged()
    }

    // Locks and read mode (PAG-20)

    fun setPageLocked(locked: Boolean) {
        notebook?.setPageLocked(pageId, locked) ?: return
        editor.reloadPages()
    }

    val pageLocked: Boolean get() = editor.state.currentPage.locked

    fun setReadMode(read: Boolean) {
        update { it.copy(readMode = read) }
        if (read) editor.clearSelection()
    }

    fun setOpenInRead(read: Boolean) {
        notebook?.setOpenInRead(read)
    }

    fun openInRead(): Boolean = notebook?.let { runCatching { it.openInRead() }.getOrDefault(false) } ?: false

    // Lasso actions (PEN-13, PAG-19, PEN-24)

    fun reorder(op: String) {
        val sel = selection ?: return
        apply(guarded { page?.reorder(sel, op) })
        reselect(sel)
    }

    fun group() {
        val sel = selection ?: return
        guarded { page?.group(sel) } ?: return
        editor.reloadPage()
        reselect(sel)
        notify(CanvasNotice.Grouped)
    }

    fun ungroup() {
        val sel = selection ?: return
        val groups = sel.strokes.mapNotNull { editor.scene[it]?.group } + sel.objects.mapNotNull { editor.scene.objectOf(it)?.group }
        groups.distinct().forEach { g -> apply(guarded { page?.ungroup(g) }) }
        reselect(sel)
    }

    fun setLocked(locked: Boolean) {
        val sel = selection ?: return
        apply(guarded { page?.setLocked(sel, locked) })
        if (locked) editor.clearSelection() else reselect(sel)
        notify(if (locked) CanvasNotice.Locked else CanvasNotice.Unlocked)
    }

    /** Unlocks the locked item under a long press (PAG-19: locked items are skipped by the lasso). */
    fun unlockAt(x: Float, y: Float): Boolean {
        val o = editor.scene.objects().lastOrNull { it.locked && it.visualBounds.contains(x, y) } ?: return false
        apply(guarded { page?.setLocked(CanvasSelection(emptyList(), listOf(o.id)), false) })
        notify(CanvasNotice.Unlocked)
        return true
    }

    fun setStyle(color: String?, width: Float?) {
        val sel = selection ?: return
        apply(guarded { page?.setStyle(sel, color, width) })
        reselect(sel)
    }

    fun moveToLayer(layerId: String) {
        val sel = selection ?: return
        val change = guarded { page?.moveToLayer(sel, layerId) }
        apply(change)
        reselect(sel)
        // "Moved to layer 2": the layer's place from the bottom, as the Layers panel counts.
        val live = state.layers.filter { !it.isDeleted }.sortedBy { it.order }
        val n = live.indexOfFirst { it.id == layerId } + 1
        if (change != null && n > 0) notify(CanvasNotice.MovedToLayer, n)
    }

    /**
     * Moves the selection to another page in one undo step (PEN-13), moved by [m] in that page's
     * points: none from "Move to page", the drag's when it went past the page's edge.
     */
    fun moveToPage(toPageId: String, m: Affine = Affine.Identity) {
        val sel = selection ?: return
        val nb = notebook ?: return
        if (toPageId == pageId) return
        guarded { nb.moveItems(pageId, sel, toPageId, m) } ?: return
        editor.clearSelection()
        editor.reloadPage()
        notify(CanvasNotice.MovedToPage)
    }

    fun align(how: String) {
        val sel = selection ?: return
        apply(guarded { page?.align(sel, how) })
        reselect(sel)
    }

    fun distribute(axis: String) {
        val sel = selection ?: return
        apply(guarded { page?.distribute(sel, axis) })
        reselect(sel)
    }

    fun straighten() {
        val sel = selection ?: return
        val change = guarded { page?.straighten(sel) }
        apply(change)
        reselect(sel)
        if (change != null) notify(CanvasNotice.Straightened)
    }

    /**
     * "Convert to shape" in the lasso menu (PEN-18 rule 6): each selected stroke the core
     * recognizes becomes its clean shape in the stroke's own pen. Shapes and strokes that fit
     * nothing stay as they are.
     */
    fun convertToShapes() {
        val sel = selection ?: return
        val p = page ?: return
        val g = editor.canvas?.geometry ?: return
        if (editor.refuseLocked()) return
        var converted = 0
        for (id in sel.strokes) {
            val view = editor.scene[id] ?: continue
            if (view.shape != null) continue
            val style = PenStyle(view.style.tool, view.style.color, view.style.width, opacity = view.opacity)
            val points = runCatching { fragmentPoints(p.copy(CanvasSelection(listOf(id), emptyList())), view.bbox) }.getOrNull()
            if (points == null || points.size < 2) continue
            val fit = runCatching { g.recognizeShape(style, points, true) }.getOrNull() ?: continue
            val done = guarded {
                apply(p.delete(listOf(id)))
                apply(p.addShape(style, fit))
            }
            if (done == null) break
            converted++
        }
        editor.clearSelection()
        if (converted == 0) notify(CanvasNotice.NoShape) else notify(CanvasNotice.ShapesConverted, converted)
    }

    /** Reflows the selected handwriting to [width]; the direction follows the setting (PEN-25). */
    fun reflow(width: Float) {
        val sel = selection ?: return
        val rtl = when (state.prefs.reflowDirection) {
            "rtl" -> true
            "ltr" -> false
            else -> null
        }
        apply(guarded { page?.reflow(sel, width, rtl) })
        reselect(sel)
    }

    /** Opens the Restyle slider with a first preview (PEN-27 step 3). */
    fun startRestyle(amount: Float = 0.5f) {
        val sel = selection ?: return
        val preview = runCatching { page?.restylePreview(sel, amount) }.getOrNull().orEmpty()
        update { it.copy(restyle = amount, restylePreview = preview) }
    }

    fun previewRestyle(amount: Float) {
        val sel = selection ?: return
        val preview = runCatching { page?.restylePreview(sel, amount) }.getOrNull().orEmpty()
        update { it.copy(restyle = amount, restylePreview = preview) }
    }

    fun applyRestyle() {
        val sel = selection
        val amount = state.restyle
        update { it.copy(restyle = null, restylePreview = emptyList()) }
        if (sel == null || amount == null) return
        apply(guarded { page?.restyle(sel, amount) })
        reselect(sel)
        notify(CanvasNotice.Restyled)
    }

    fun cancelRestyle() = update { it.copy(restyle = null, restylePreview = emptyList()) }

    fun restoreOriginal() {
        val sel = selection ?: return
        apply(guarded { page?.restoreOriginal(sel) })
        reselect(sel)
        notify(CanvasNotice.Restored)
    }

    /** True when some selected stroke was restyled and can go back (PEN-27, Q-PEN-9). */
    val canRestoreOriginal: Boolean
        get() = selection?.strokes?.any { editor.scene[it]?.shape?.contains("\"restyled\"") == true } == true

    fun measureSelection(): Measurement? {
        val sel = selection ?: return null
        val m = runCatching { page?.measure(sel.strokes, state.prefs.rulerScale) }.getOrNull()
        update { it.copy(measurement = m) }
        return m
    }

    fun measureAt(x: Float, y: Float, slop: Float): Measurement? {
        val hit = runCatching { page?.hit(x, y, slop) }.getOrNull() ?: return null
        val m = hit.strokes.takeIf { it.isNotEmpty() }?.let { ids -> runCatching { page?.measure(ids.take(1), state.prefs.rulerScale) }.getOrNull() }
        update { it.copy(measurement = m) }
        return m
    }

    fun clearMeasurement() = update { it.copy(measurement = null) }

    /** Copies the selection: the fragment for Inkstead, plus SVG for other apps (PEN-13). */
    fun copy(): Pair<String, String>? = copy(CanvasNotice.Copied)

    private fun copy(notice: CanvasNotice?): Pair<String, String>? {
        val sel = selection ?: return null
        val p = page ?: return null
        val fragment = p.copy(sel)
        val svg = runCatching { p.fragmentSvg(fragment) }.getOrDefault("")
        // Flow 2 (`e2_lasso_copied`): "14 strokes copied".
        notice?.let { notify(it, sel.size, sel.objects.isEmpty()) }
        return fragment to svg
    }

    fun cut(): Pair<String, String>? {
        val sel = selection ?: return null
        val copied = copy(null) ?: return null
        editor.deleteSelection()
        notify(CanvasNotice.Cut, sel.size, sel.objects.isEmpty())
        return copied
    }

    fun duplicate() {
        val sel = selection ?: return
        val p = page ?: return
        val bounds = editor.state.selection?.bounds ?: return
        val fragment = p.copy(sel)
        val change = guarded { p.paste(fragment, bounds.x + 24f, bounds.y + 24f) }
        apply(change)
        if (change != null) notify(CanvasNotice.Duplicated, sel.size, sel.objects.isEmpty())
    }

    /** Pastes a fragment with its top left at ([x], [y]), and selects what came in. */
    fun paste(fragment: String, x: Float, y: Float): Boolean {
        if (!isFragment(fragment)) return false
        if (refuseLocked()) return false
        val change = guarded { page?.paste(fragment, x, y) } ?: return false
        apply(change)
        editor.select(CanvasSelection(change.added.map { it.id }, change.addedObjects.map { it.id }))
        notify(CanvasNotice.Pasted)
        return true
    }

    fun isFragment(text: String): Boolean = text.trimStart().startsWith("{") && text.contains("org.inkstead.inkj")

    fun mermaid(): String? {
        val sel = selection ?: return null
        return runCatching { page?.mermaid(sel) }.getOrNull()?.also { notify(CanvasNotice.Copied) }
    }

    // Erasing (PEN-11)

    fun countMatching(filter: EraseFilter): Int = runCatching { page?.countMatching(filter) ?: 0 }.getOrDefault(0)

    /** "Erase all of this kind" on the current page: one undo step. */
    fun eraseAll(filter: EraseFilter): Int {
        if (refuseLocked()) return 0
        val change = guarded { page?.eraseAll(filter) } ?: return 0
        val n = change.removed.size + change.removedObjects.size
        apply(change)
        notify(if (n > 0) CanvasNotice.Erased else CanvasNotice.NothingToErase, n)
        return n
    }

    fun setEraseFilter(filter: EraseFilter) = setPrefs(state.prefs.copy(eraseFilter = filter))

    private fun refuseLocked(): Boolean = editor.refuseLocked()

    // Space (PEN-25)

    /** "Insert space above" in the lasso's More (flow 2): room above the selection, as tall as it (48 to 144 pt). */
    fun insertSpaceAbove() {
        val bounds = editor.state.selection?.bounds ?: return
        editor.clearSelection()
        insertSpace(bounds.y, bounds.height.coerceIn(48f, 144f), CanvasNotice.SpaceAbove)
    }

    fun insertSpace(y: Float, dy: Float, notice: CanvasNotice = CanvasNotice.SpaceInserted) {
        val nb = notebook ?: return
        if (refuseLocked()) return
        val changed = guarded { nb.insertSpace(pageId, y, dy, state.prefs.pushSpaceToNext) } ?: return
        if (changed.isEmpty()) return
        editor.reloadPages()
        editor.reloadPage()
        notify(notice)
    }

    // Shapes and pen (PEN-18, PEN-19)

    /** Called after every committed stroke, for the scribble notice. */
    fun committed(result: CommitResult) {
        if (result.kind == "scribble") notify(CanvasNotice.Scribbled)
    }

    fun setRuler(pose: RulerPose?) = update { it.copy(ruler = pose) }

    /** Turns the ruler about its middle to an angle the person typed (ruler T5), as typed: no snap. */
    fun setRulerAngle(deg: Float) {
        val pose = state.ruler ?: return
        val (cx, cy) = RulerMath.center(pose)
        setRuler(RulerMath.rotate(pose, RulerMath.normalize(deg) - pose.angleDeg, cx, cy).copy(angleDeg = RulerMath.normalize(deg)))
    }
    fun setMirror(axis: MirrorAxis?) = update { it.copy(mirror = axis) }

    fun toggleRuler(kind: String, centerX: Float, centerY: Float) {
        val current = state.ruler
        setRuler(if (current?.kind == kind) null else RulerPose(kind, centerX - RulerMath.RULER_LENGTH / 2, centerY, 0f, state.prefs.rulerScale))
    }

    fun toggleMirror(kind: String, pageW: Float, pageH: Float) {
        val current = state.mirror
        setMirror(if (current?.kind == kind) null else MirrorAxis(kind, pageW / 2, pageH / 2))
    }

    // Tape (PEN-22)

    /** A tap on tape opens or closes it, in memory only. */
    fun toggleTape(id: String) = update {
        it.copy(openTape = if (id in it.openTape) it.openTape - id else it.openTape + id)
    }

    fun closeAllTape() = update { it.copy(openTape = emptySet()) }

    fun openAllTape() = update { s -> s.copy(openTape = editor.scene.strokes().filter { it.style.tool == PenTool.Tape }.map { it.id }.toSet()) }

    // Objects (PAG-14 to PAG-18, LRN-01)

    private fun add(json: String): CanvasObject? {
        if (refuseLocked()) return null
        val p = page ?: return null
        val o = guarded { p.addObject(json) } ?: return null
        editor.applyChange(PageChange(emptyList(), emptyList(), addedObjects = listOf(o)))
        return o
    }

    fun textStyle(): Map<String, Any?> = linkedMapOf(
        "font" to state.prefs.textFont, "size" to state.prefs.textSize, "color" to state.prefs.textColor,
        "align" to "start", "dir" to "auto",
    )

    /** A new text box at a page point, ready for typing (PAG-14 tap to type, PAG-15). */
    fun addTextBox(x: Float, y: Float, text: String = "", width: Float = 240f): CanvasObject? {
        val o = add(Json.write(linkedMapOf("type" to "text", "x" to x, "y" to y, "w" to width, "h" to null, "rot" to 0, "md" to text, "style" to textStyle())))
        o?.let { startEditing(it.id) }
        return o
    }

    fun addTable(x: Float, y: Float, rows: Int, cols: Int, rtl: Boolean): CanvasObject? = add(TableLayout.newJson(x, y, rows, cols, rtl))

    fun addCheckbox(x: Float, y: Float): CanvasObject? =
        add(Json.write(linkedMapOf("type" to "checkbox", "x" to x, "y" to y, "w" to 18, "h" to 18, "rot" to 0, "checked" to false, "label" to emptyList<String>())))

    /** An object from the core's JSON (formulas and graphs, M5). */
    fun addObjectJson(json: String): CanvasObject? = add(json)

    // Videos (PAG-27, docs/spec/tools/videos.md).

    /** Copies a video into the notebook with its first image and puts its frame centred at ([x], [y]). */
    fun addVideo(bytes: ByteArray, ext: String, poster: ByteArray?, size: Pair<Float, Float>, duration: Double, title: String, x: Float, y: Float): CanvasObject? {
        val nb = notebook ?: return null
        if (refuseLocked()) return null
        val src = nb.addAsset(bytes, ext)
        val posterSrc = poster?.let { nb.addAsset(it, "jpg") }
        return add(PageVideo.newJson(x - size.first / 2, y - size.second / 2, size, src, posterSrc, Math.round(duration * 10) / 10.0, title))
    }

    /** The file of a video, to play it. */
    fun videoFile(video: PageVideo): String? = notebook?.assetPath(video.src)

    /** A tap on a video frame: plays it in place, or stops it when it was playing. */
    fun toggleVideo(id: String) {
        val next = if (state.playingVideo == id) null else id
        if (next == null) page?.setVideoPlaying(null, 0)
        update { it.copy(playingVideo = next, playFromMs = null) }
    }

    /** The player reports where the video is: ink written meanwhile is tied to that time. */
    fun videoTime(id: String, atMs: Long, playing: Boolean) {
        page?.setVideoPlaying(if (playing) id else null, atMs)
    }

    /** Stops the video playing on the page (leaving it). */
    fun stopVideo() {
        if (state.playingVideo == null) return
        page?.setVideoPlaying(null, 0)
        update { it.copy(playingVideo = null, playFromMs = null) }
    }

    /** Whether the ink at a page point was written while a video played (PAG-27): a finger there is a tap. */
    fun hasVideoTimeAt(x: Float, y: Float, r: Float): Boolean {
        val (id, _) = page?.videoTimeAt(x, y, r) ?: return false
        return editor.scene.objectOf(id) != null
    }

    /** A tap on ink written while a video played: plays the video from there. False when the ink has no video time. */
    fun videoTimeTap(x: Float, y: Float, r: Float): Boolean {
        val (id, at) = page?.videoTimeAt(x, y, r) ?: return false
        if (editor.scene.objectOf(id) == null) return false
        update { it.copy(playingVideo = id, playFromMs = at) }
        return true
    }

    // Sticky notes (PAG-26, docs/spec/tools/sticky-notes.md).

    /** The color of the next note: the last one used, yellow at first. */
    var stickyColor: String = StickyNote.COLORS[0]

    /** "New sticky notes start folded" (off by default). */
    var stickiesStartFolded: Boolean = false

    /** The note a tap opened: the next tap elsewhere folds it back. */
    private var stickyOpenedByTap: String? = null

    /** Insert › Sticky note: a 60 mm note centred at the page point ([x], [y]). */
    fun addStickyNote(x: Float, y: Float): CanvasObject? =
        add(StickyNote.newJson(x - StickyNote.SIDE / 2, y - StickyNote.SIDE / 2, stickyColor, stickiesStartFolded))

    /** "Put on page" from Ask (`f14_ask_the_answer_on_the_page`): an open blue note with [text], its top left at ([x], [y]). */
    fun addAnswerNote(x: Float, y: Float, text: String): CanvasObject? =
        add(StickyNote.newJson(x, y, StickyNote.COLORS[2], folded = false, text = text))

    /** Opens or folds a note; one opened [byTap] folds back on the next tap elsewhere. */
    fun setStickyFolded(id: String, folded: Boolean, byTap: Boolean = false) {
        if (refuseLocked()) return
        stickyOpenedByTap = if (!folded && byTap) id else null
        updateObject(id, "folded" to folded)
    }

    /** A paper color for notes; the next new note takes it too. */
    fun setStickyColor(ids: List<String>, color: String) {
        if (color !in StickyNote.COLORS) return
        stickyColor = color
        ids.forEach { updateObject(it, "color" to color) }
    }

    /** Ungroup (the lasso bar): the note's text and pictures become loose objects, its ink loose ink. */
    fun ungroupSticky(id: String) {
        if (refuseLocked()) return
        editor.clearSelection()
        apply(guarded { page?.ungroupSticky(id) })
    }

    /** The topmost sticky note whose shown box holds the page point. */
    fun stickyAt(x: Float, y: Float): Pair<CanvasObject, StickyNote>? =
        editor.scene.objects().asReversed().firstNotNullOfOrNull { o ->
            StickyNote.of(o)?.takeIf { StickyNote.shownRect(o, it).contains(x, y) }?.let { o to it }
        }

    /**
     * A tap on the page: opens a folded note under it, and folds back the note a tap opened when the
     * tap is elsewhere. Returns whether the tap did something.
     */
    fun stickyTap(x: Float, y: Float): Boolean {
        val hit = stickyAt(x, y)
        stickyOpenedByTap?.let { opened ->
            if (hit?.first?.id != opened) {
                stickyOpenedByTap = null
                val now = editor.scene.objectOf(opened)?.let(StickyNote::of)
                if (now != null && !now.folded) updateObject(opened, "folded" to true)
            }
        }
        val (o, note) = hit ?: return false
        if (!note.folded || o.locked) return false
        setStickyFolded(o.id, folded = false, byTap = true)
        return true
    }

    /** Stores the image once and places it (PAG-17); the caller has already scaled and stripped it. */
    fun addImage(bytes: ByteArray, ext: String, rect: InkRect, alt: String = ""): CanvasObject? {
        val nb = notebook ?: return null
        if (refuseLocked()) return null
        val src = nb.addAsset(bytes, ext)
        return add(
            Json.write(
                linkedMapOf(
                    "type" to "image", "x" to rect.x, "y" to rect.y, "w" to rect.width, "h" to rect.height, "rot" to 0,
                    "src" to src, "alt" to alt, "opacity" to 1, "flipH" to false, "flipV" to false, "locked" to state.prefs.lockImages,
                ),
            ),
        )
    }

    fun placeSticker(packId: String, stickerId: String, x: Float, y: Float, size: Float = STICKER_SIZE): CanvasObject? {
        val nb = notebook ?: return null
        // The core stores the sticker's file and returns its asset src; the object is ours to
        // make (as on iOS). Reading the src as JSON made an empty text box instead.
        val src = runCatching { nb.placeSticker(packId, stickerId) }.getOrNull() ?: return null
        return add(
            Json.write(
                linkedMapOf(
                    "type" to "sticker", "x" to x, "y" to y, "w" to size, "h" to size, "rot" to 0,
                    "src" to src, "pack" to packId, "sticker" to stickerId,
                ),
            ),
        )
    }

    /** A link object around a rectangle of the page (PAG-12). */
    fun addLink(rect: InkRect, target: String, label: String): CanvasObject? =
        add(Json.write(linkedMapOf("type" to "link", "x" to rect.x, "y" to rect.y, "w" to rect.width, "h" to rect.height, "rot" to 0, "target" to target, "label" to label)))

    /** Sets or clears the link of the selected items. */
    fun linkSelection(target: String?) {
        val sel = selection ?: return
        val p = page ?: return
        if (sel.objects.isNotEmpty()) {
            for (id in sel.objects) apply(guarded { p.updateObject(id, Json.patch("link" to target)) })
        } else if (target != null) {
            val b = editor.state.selection?.bounds ?: return
            addLink(b, target, "")
        }
    }

    /** The one image in the selection, for the image actions (PAG-17). */
    fun selectedImage(): CanvasObject? {
        val sel = selection ?: return null
        if (sel.strokes.isNotEmpty() || sel.objects.size != 1) return null
        return editor.scene.objectOf(sel.objects[0])?.takeIf { it.kind == ObjectKind.Image }
    }

    /** Turns the selection by [degrees] around its centre, one undo step (PAG-17 "rotate 90°"). */
    fun rotateSelection(degrees: Float) {
        val b = editor.state.selection?.bounds ?: return
        editor.transformSelection(Affine.rotate(Math.toRadians(degrees.toDouble()).toFloat(), b.x + b.width / 2, b.y + b.height / 2))
    }

    fun flipImage(id: String, horizontal: Boolean) {
        val o = editor.scene.objectOf(id) ?: return
        val key = if (horizontal) "flipH" else "flipV"
        updateObject(id, key to (Json.obj(o.json)[key] != true))
    }

    /**
     * Crops an image to [crop] (x, y, w, h as fractions of the image). The box shrinks or grows
     * with the crop so the picture keeps its scale and stays where it was.
     */
    fun cropImage(id: String, crop: List<Float>) {
        val o = editor.scene.objectOf(id) ?: return
        if (crop.size != 4 || crop[2] <= 0f || crop[3] <= 0f) return
        val old = (Json.obj(o.json)["crop"] as? List<*>)?.mapNotNull { (it as? Number)?.toFloat() }?.takeIf { it.size == 4 && it[2] > 0f && it[3] > 0f }
            ?: listOf(0f, 0f, 1f, 1f)
        val fullW = o.w / old[2]
        val fullH = o.h / old[3]
        updateObject(
            id,
            "crop" to crop,
            "x" to o.x + (crop[0] - old[0]) * fullW,
            "y" to o.y + (crop[1] - old[1]) * fullH,
            "w" to crop[2] * fullW,
            "h" to crop[3] * fullH,
        )
        editor.clearSelection()
    }

    fun updateObject(id: String, vararg fields: Pair<String, Any?>) {
        apply(guarded { page?.updateObject(id, Json.patch(*fields)) })
    }

    /** Removes an object again, such as a new graph whose sheet closed without Save. */
    fun removeObject(id: String) {
        if (editor.scene.objectOf(id) == null) return
        apply(guarded { page?.delete(listOf(id)) })
    }

    /** The strokes a formula object was read from that are still on the page (Formula T6). */
    fun formulaStrokes(id: String): List<String> {
        val o = editor.scene.objectOf(id) ?: return emptyList()
        val m = Json.obj(o.json)
        if (m["type"] != "math") return emptyList()
        return (m["fromStrokes"] as? List<*>).orEmpty().filterIsInstance<String>().filter { editor.scene[it] != null }
    }

    /**
     * "Back to handwriting" (Formula T6): the formula object goes and the strokes it was read
     * from, which stayed on the page, are selected. One undo brings the formula back. False
     * when it has no strokes to go back to.
     */
    fun formulaBackToInk(id: String): Boolean {
        val strokes = formulaStrokes(id)
        if (strokes.isEmpty() || refuseLocked()) return false
        removeObject(id)
        editor.select(org.inkstead.app.ink.CanvasSelection(strokes, emptyList()))
        return true
    }

    fun toggleCheckbox(id: String) {
        if (editor.scene.objectOf(id) == null) return
        apply(guarded { page?.toggleCheckbox(id) })
    }

    /** A drawn check mark over a checkbox ticks it instead of staying as ink (LRN-01 step 10). */
    fun checkMarkTarget(points: List<org.inkstead.app.ink.InkPoint>): String? =
        editor.scene.objects().firstOrNull { it.kind == ObjectKind.Checkbox && CheckMark.isCheck(points, it.bounds) }?.id

    fun startEditing(objectId: String, cell: String? = null) = update { it.copy(editing = TextTarget(objectId, cell)) }

    fun stopEditing() {
        val target = state.editing ?: return
        update { it.copy(editing = null) }
        val o = editor.scene.objectOf(target.objectId) ?: return
        // An empty new text box goes away when you leave it.
        if (o.kind == ObjectKind.Text && objectText(o.id, null).isBlank()) {
            apply(guarded { page?.delete(listOf(o.id)) })
        }
    }

    fun objectText(id: String, cell: String?): String = runCatching { page?.objectText(id, cell) }.getOrNull().orEmpty()

    /** Sends a typed change as the smallest splice, so edits on two devices merge per character (Q-PAG-5). */
    fun editText(id: String, cell: String?, old: String, new: String) {
        val splice = TextEdits.diff(old, new) ?: return
        val p = page ?: return
        guarded { p.editObjectText(id, cell, splice.start, splice.len, splice.text) } ?: return
        p.objects().firstOrNull { it.id == id }?.let { o ->
            editor.applyChange(PageChange(emptyList(), emptyList(), addedObjects = listOf(o)))
        }
    }

    fun tableEdit(id: String, op: String, index: Int, to: Int = 0) {
        // A refused edit (an unknown op, an index past the end) must not take the editor down.
        val change = try {
            guarded { page?.tableEdit(id, op, index, to) }
        } catch (e: RuntimeException) {
            null
        }
        apply(change)
    }

    /**
     * A row or column action while a cell is open (PAG-16): the edit, then typing goes on in the
     * cell it leaves you in, so a finger alone can build the table (Table T2, #173).
     */
    fun tableAction(target: TextTarget, op: String, index: Int, to: Int = 0) {
        val at = editor.scene.objectOf(target.objectId)?.let { TableLayout.of(it).indexOf(target.cell) }
        tableEdit(target.objectId, op, index, to)
        val after = editor.scene.objectOf(target.objectId)?.let { TableLayout.of(it) }
        if (at == null || after == null || after.rows.isEmpty() || after.cols.isEmpty()) return stopEditing()
        val (r, c) = TableLayout.cellAfter(op, at.first, at.second, to)
        startEditing(target.objectId, after.key(r.coerceIn(0, after.rows.size - 1), c.coerceIn(0, after.cols.size - 1)))
    }

    /**
     * Tab in a cell (Table T4): the next cell, Shift+Tab the one before. Tab in the last cell adds
     * a row and goes on in its first cell. False when [target] is not a table cell.
     */
    fun tableTab(target: TextTarget, back: Boolean): Boolean {
        val t = editor.scene.objectOf(target.objectId)?.let { TableLayout.of(it) } ?: return false
        val (r, c) = t.indexOf(target.cell) ?: return false
        val next = t.next(r, c, back)
        if (next != null) {
            startEditing(target.objectId, t.key(next.first, next.second))
        } else if (!back) {
            tableEdit(target.objectId, "insertRow", t.rows.size)
            val after = editor.scene.objectOf(target.objectId)?.let { TableLayout.of(it) } ?: return true
            if (after.rows.size > t.rows.size) startEditing(target.objectId, after.key(after.rows.size - 1, 0))
        }
        return true
    }

    fun tableMarkdown(id: String): String = runCatching { page?.tableMarkdown(id) }.getOrNull().orEmpty()
    fun tableTsv(id: String): String = runCatching { page?.tableTsv(id) }.getOrNull().orEmpty()

    /** Connects two points or anchors with the route and heads of the settings (PAG-21). */
    fun connect(fromObject: String?, fromAnchor: String, fx: Float, fy: Float, toObject: String?, toAnchor: String, tx: Float, ty: Float): CanvasObject? {
        if (refuseLocked()) return null
        val p = page ?: return null
        val from = org.inkstead.app.ink.ConnectorEnd(fromObject, fromAnchor, fx, fy)
        val to = org.inkstead.app.ink.ConnectorEnd(toObject, toAnchor, tx, ty)
        val o = guarded { p.connect(from, to, state.prefs.connectorRoute, state.prefs.connectorHeads) } ?: return null
        editor.applyChange(PageChange(emptyList(), emptyList(), addedObjects = listOf(o)))
        return o
    }

    // Links (PAG-12)

    fun followLink(target: String) {
        val lib = editor.canvasLibrary ?: return
        val resolved = runCatching { lib.resolveInkLink(target, editor.notebookPath) }.getOrNull() ?: return
        if (resolved.kind == "page" && resolved.path == editor.notebookPath && resolved.pageId != null) {
            editor.goToPageId(resolved.pageId)
        } else {
            onOpenLink(resolved)
        }
    }

    /** The link under a tap: a link object, or any object with a link. */
    fun linkAt(x: Float, y: Float): String? =
        editor.scene.objects().lastOrNull { it.visualBounds.contains(x, y) && (it.link != null || it.kind == ObjectKind.Link) }?.let { o ->
            o.link ?: (Json.obj(o.json)["target"] as? String)
        }

    fun refreshBacklinks() {
        val lib = editor.canvasLibrary
        val list = if (lib == null || editor.notebookPath.isEmpty()) emptyList() else runCatching { lib.pageBacklinks(editor.notebookPath, pageId) }.getOrDefault(emptyList())
        update { it.copy(backlinks = list) }
    }

    // Planner pages (PAG-22)

    /** A tap on a template hotspot (tab, day, week) goes to its page. */
    fun hotspotAt(x: Float, y: Float): String? = state.art?.hotspots?.lastOrNull { it.rect.contains(x, y) }?.pageId

    fun setEvents(events: List<EventBox>) = update { it.copy(events = events) }

    /** "Put on page": the event becomes a stored text box (Q-PAG-13). */
    fun putEventOnPage(box: EventBox) {
        add(org.inkstead.app.planner.PlannerEvents.textBoxJson(box, state.prefs.textColor))
        update { s -> s.copy(events = s.events - box) }
    }

    /** "Today" (LRN-15): the most precise planner page for the date. */
    fun goToToday(today: java.time.LocalDate): Boolean {
        val nb = notebook ?: return false
        for (key in org.inkstead.app.planner.PlannerEvents.todayKeys(today)) {
            val id = runCatching { nb.plannerPage(key) }.getOrNull() ?: continue
            return editor.goToPageId(id)
        }
        return false
    }

    val isPlanner: Boolean get() = editor.state.pages.any { it.plannerDate != null }

    // Outline (PAG-11)

    fun refreshOutline() {
        val list = notebook?.let { runCatching { it.outline() }.getOrNull() } ?: return
        update { it.copy(outline = list) }
    }

    fun addOutline(title: String, y: Float, parent: String = "") {
        notebook?.addOutline(title, pageId, y, parent) ?: return
        refreshOutline()
    }

    fun renameOutline(id: String, title: String) {
        val item = state.outline.firstOrNull { it.id == id } ?: return
        notebook?.updateOutline(item.copy(title = title))
        refreshOutline()
    }

    fun deleteOutline(id: String) {
        notebook?.deleteOutline(id)
        refreshOutline()
    }

    fun indentOutline(id: String) {
        OutlineTree.indent(state.outline, id)?.let { notebook?.updateOutline(it) }
        refreshOutline()
    }

    fun outdentOutline(id: String) {
        OutlineTree.outdent(state.outline, id)?.let { notebook?.updateOutline(it) }
        refreshOutline()
    }

    fun moveOutline(id: String, up: Boolean) {
        val before = state.outline.associateBy { it.id }
        OutlineTree.move(state.outline, id, up).filter { before[it.id] != it }.forEach { notebook?.updateOutline(it) }
        refreshOutline()
    }

    fun sortOutline() {
        notebook?.sortOutlineByPage()
        refreshOutline()
    }

    fun openOutline(item: OutlineItem) {
        if (item.pageDeleted) return
        editor.goToPageId(item.pageId)
    }

    // Zoom window (PEN-26)

    fun setZoomWindow(z: ZoomWindow?) = update { it.copy(zoomWindow = z) }

    // Export (PEN-20)

    fun exportPdf(dest: String, pageIds: List<String>, layerIds: List<String>, tape: Boolean): Boolean {
        val nb = notebook ?: return false
        return runCatching { nb.exportPdf(dest, pageIds, layerIds, tape) }.isSuccess.also { if (it) notify(CanvasNotice.Exported) }
    }

    // Whiteboard (PAG-13)

    val isWhiteboard: Boolean get() = editor.state.currentPage.isWhiteboard

    fun addWhiteboardPage(lumenWhiteboard: Boolean = false) {
        val nb = notebook ?: return
        val added = nb.addWhiteboardPage(editor.state.currentIndex + 1)
        initializeWhiteboard(lumenWhiteboard, added.id) { editor.notebookHandle }
        editor.reloadPages(added.id)
    }

    // Tools

    /** The tools of the tray when the canvas is there; the M1 six otherwise. */
    val tools: List<EditorTool>
        get() = if (isAvailable) EditorTool.entries.toList() else EditorTool.basic
}

/**
 * The points of the one stroke in a copied fragment, in page points. The core writes an `.inkj`
 * fragment whose origin is the stroke's box (`layout`, delta encoded, 1/100 pt, optional
 * `transform`); the stub writes absolute x, y, pressure triples.
 */
internal fun fragmentPoints(fragment: String, box: InkRect): List<org.inkstead.app.ink.InkPoint>? {
    val stroke = (Json.obj(fragment)["strokes"] as? List<*>)?.firstOrNull() as? Map<*, *> ?: return null
    val pts = (stroke["pts"] as? List<*>)?.map { (it as? Number)?.toDouble() ?: return null } ?: return null
    val layout = (stroke["layout"] as? List<*>)?.map { it as? String }
    if (layout == null) {
        if (pts.size % 3 != 0) return null
        return (0 until pts.size / 3).map { i ->
            org.inkstead.app.ink.InkPoint(pts[3 * i].toFloat(), pts[3 * i + 1].toFloat(), pts[3 * i + 2].toFloat(), -1f, -1f, i * 8)
        }
    }
    val n = layout.size
    if (n == 0 || pts.size % n != 0) return null
    val xi = layout.indexOf("x").takeIf { it >= 0 } ?: return null
    val yi = layout.indexOf("y").takeIf { it >= 0 } ?: return null
    val pi = layout.indexOf("p")
    val ti = layout.indexOf("t")
    val delta = (stroke["encoding"] as? String ?: "delta") == "delta"
    val m = (stroke["transform"] as? List<*>)?.map { (it as? Number)?.toDouble() ?: return null } ?: listOf(1.0, 0.0, 0.0, 1.0, 0.0, 0.0)
    if (m.size != 6) return null
    val acc = DoubleArray(n)
    val out = ArrayList<org.inkstead.app.ink.InkPoint>(pts.size / n)
    var i = 0
    while (i < pts.size) {
        for (c in 0 until n) acc[c] = if (delta) acc[c] + pts[i + c] else pts[i + c]
        i += n
        val x = acc[xi] / 100
        val y = acc[yi] / 100
        val px = m[0] * x + m[2] * y + m[4] + box.x
        val py = m[1] * x + m[3] * y + m[5] + box.y
        val pressure = if (pi >= 0 && acc[pi] >= 0) (acc[pi] / 1000).toFloat() else 0.5f
        val t = if (ti >= 0) acc[ti].toInt().coerceAtLeast(0) else out.size * 8
        out += org.inkstead.app.ink.InkPoint(px.toFloat(), py.toFloat(), pressure, -1f, -1f, t)
    }
    return out
}

/**
 * A selected shape whose handles can be dragged (PEN-33): its stroke, its `.inkj` shape fields,
 * how far it moved since it was drawn and its handles in the shape's own coordinates.
 */
data class ShapeTarget(
    val strokeId: String,
    val params: String,
    val dx: Float,
    val dy: Float,
    val handles: List<org.inkstead.app.ink.ShapeHandle>,
    val style: StrokeStyle,
)

/**
 * Whether a pen-down takes the selected shape's own handle ([shape] pt away, null when none is in
 * reach) rather than the selection box's ([box] pt): the nearest wins, so a corner-radius handle next
 * to the box's corner never hides it (PEN-33 T12).
 */
fun shapeHandleWins(shape: Float?, box: Float?): Boolean = shape != null && (box == null || shape <= box)

/**
 * How far a shape stroke moved since it was drawn: its drawn centre line [outline] against the box
 * of the stroke on the page ([bbox], [width] wide). Null when the stroke was scaled (or turned off
 * its box), where the handles would not sit on the shape.
 */
internal fun shapeOffset(outline: FloatArray, bbox: InkRect, width: Float): Pair<Float, Float>? {
    val drawn = org.inkstead.app.ink.Geometry.boundsOf(outline) ?: return null
    val tolerance = maxOf(width, 1f) + 2f
    val w = drawn.width + width
    val h = drawn.height + width
    if (kotlin.math.abs(w - bbox.width) > tolerance || kotlin.math.abs(h - bbox.height) > tolerance) return null
    return (bbox.x + bbox.width / 2 - (drawn.x + drawn.width / 2)) to (bbox.y + bbox.height / 2 - (drawn.y + drawn.height / 2))
}
