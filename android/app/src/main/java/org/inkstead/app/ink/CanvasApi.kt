// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LinkRef

/*
 * The M4 part of the core API (advanced pen and canvas) as the app sees it. The M1 handles keep
 * their interfaces; the canvas calls live on these companions, which [CanvasSupport] hands out
 * for a handle. The native adapter (src/nativecanvas) wraps the generated bindings, and
 * [StubCanvas] fakes them for the stub core. A null companion means the core cannot do M4, and
 * the editor falls back to the M1 tools.
 */

/** Geometry that needs no page: shape fitting and ruler angles (PEN-18, PEN-19, PEN-21). */
interface CanvasGeometry {
    /** Fits a shape to a held stroke, or to any stroke when [always] (the shape tool). */
    fun recognizeShape(style: PenStyle, points: List<InkPoint>, always: Boolean): ShapeFit?

    /** The shape with its size or end point moved to ([x], [y]) while the pen is still down. */
    fun adjustShape(fit: ShapeFit, x: Float, y: Float): ShapeFit

    /** A shape from the 24-shape panel, filling [rect]. */
    fun panelShape(kind: String, rect: InkRect): ShapeFit

    /** Snaps to 0, 15, 30, 45, 60 and 90 degrees (and their mirrors) when close. */
    fun snapRulerAngle(deg: Float): Float

    // More shapes (PEN-33)

    /** The shape panel's groups, in the core's order. */
    fun shapePanelGroups(): List<ShapePanelGroup>

    /** The shapes new in M12, which the panel rings. */
    fun shapeNewKinds(): List<String>

    /** Polyline, closed polyline and curve are made point by point. */
    fun isPointKind(kind: String): Boolean

    /** A point-by-point shape through [points] (`x0, y0, ...` pt); null for fewer than two different points. */
    fun pointShape(kind: String, points: FloatArray, closed: Boolean): PointShape?

    /** What a tap does while a point-by-point shape is made: `add`, `close` or `finish`. */
    fun pointShapeTap(points: FloatArray, x: Float, y: Float, doubleTap: Boolean): String

    /** The handles of a shape (its `.inkj` shape JSON), in the shape's own coordinates. */
    fun shapeHandles(params: String): List<ShapeHandle>

    /** The handle within [radius] pt of a point, nearest first. */
    fun shapeHandleAt(params: String, x: Float, y: Float, radius: Float): String?

    /** The shape with handle [id] moved to ([x], [y]); [all] is a held finger on a corner (every corner). */
    fun dragShapeHandle(params: String, id: String, x: Float, y: Float, all: Boolean): ShapeHandleDrag?

    // Watercolor (PEN-34)

    /** The paper tile: 64 × 64 values 0 to 255, row by row, repeating from the page's corner. */
    fun watercolorTile(): ByteArray

    /** One tile cell on the paper, in pt. */
    fun watercolorTileCellPt(): Float

    /** The wetness steps of the pen's panel: Dry, Medium, Wet. */
    fun watercolorWetnessSteps(): List<Float>

    /** The share of pixels (0 to 1) that differ by more than [tolerance] between two RGBA images. */
    fun watercolorImageDiff(a: ByteArray, b: ByteArray, tolerance: Int): Float

    // Circle to lasso (PEN-35)

    /** Whether circle to lasso works with [tool] (not tape; not the highlighter while it fills within lines). */
    fun circleToLassoAllowed(tool: PenTool, fillMode: Boolean): Boolean

    /** How far (pt) a loop may end from where it started and still close. */
    fun circleToLassoClosePt(): Float
}

/**
 * The canvas side of one open page. With a canvas, the editor uses these for every stroke edit,
 * so the changes it gets back carry objects and the M4 stroke fields; [InkPageHandle] keeps the
 * summary and saving. Mutating calls are one undo step each.
 */
interface CanvasPage {
    /**
     * A fresh id for the stroke the pen starts (pencil T3): the wet pencil draws its grain from it
     * and the commit gives the stroke the same id, so the grain does not change when the pen lifts.
     */
    fun newStrokeId(): String = "s-" + java.util.UUID.randomUUID().toString().replace("-", "")

    fun strokes(): List<StrokeView>
    fun objects(): List<CanvasObject>
    fun objectsIn(rect: InkRect): List<CanvasObject>
    fun strokesIn(rect: InkRect): List<StrokeView>

    fun undo(): PageChange
    fun redo(): PageChange
    fun canUndo(): Boolean
    fun canRedo(): Boolean
    fun takeRemoteChange(): PageChange

    /** Deletes strokes and objects by id. */
    fun delete(ids: List<String>): PageChange

    // Pen

    /** Commits a finished stroke: scribble to erase, mirroring and ruled lines happen here. */
    fun commit(style: PenStyle, points: List<InkPoint>, opts: CommitOptions): CommitResult
    fun addShape(style: PenStyle, fit: ShapeFit): PageChange

    /** A panel shape fitted to this page: a wave started on coordinate axes lies on them (PEN-33). */
    fun fitShapeToPage(fit: ShapeFit): ShapeFit

    /** Replaces a shape stroke's shape after a handle drag (PEN-33). One undo step. */
    fun reshape(id: String, fit: ShapeFit): PageChange

    /** How to draw watercolor stroke [id] (PEN-34); null for any other stroke. */
    fun watercolorPaint(id: String, darkPage: Boolean, eInk: Boolean): WatercolorPaint?

    /**
     * The core's reference render of watercolor stroke [id] on white paper: RGBA, [width] × [height]
     * pixels, [scale] pixels per pt, the top left corner at page point ([x], [y]). Null without one.
     */
    fun watercolorReference(id: String, x: Float, y: Float, width: Int, height: Int, scale: Float, darkPage: Boolean): ByteArray?

    /**
     * At the hold of a stroke (PEN-35): what the stroke's loop ([points], `x0, y0, ...` page pt)
     * holds, by the lasso's rule ([mostly], [kinds]), when it is a closed loop drawn with a tool
     * that allows it. Null: hold to shape goes on as before. Nothing is committed.
     */
    fun circleToLasso(tool: PenTool, fillMode: Boolean, points: FloatArray, mostly: Boolean, kinds: SelectKinds): CanvasSelection?
    fun measure(ids: List<String>, scale: Float): Measurement?

    // Objects

    fun addObject(json: String): CanvasObject

    /** Applies an RFC 7386 merge patch to one object. */
    fun updateObject(id: String, patch: String): PageChange
    fun objectText(id: String, cell: String?): String
    fun editObjectText(id: String, cell: String?, start: Int, len: Int, text: String)
    fun tableEdit(id: String, op: String, index: Int, to: Int): PageChange

    /** Ticks or clears a checkbox object (LRN-01 step 10). */
    fun toggleCheckbox(id: String): PageChange

    /** Ungroup on a sticky note (PAG-26): its text and pictures become loose objects, its ink loose ink. One undo step. */
    fun ungroupSticky(id: String): PageChange

    /** A video on the page plays from [atMs], or none plays (null): ink written meanwhile is tied to its time (PAG-27). */
    fun setVideoPlaying(media: String?, atMs: Long)

    /** The video time of the ink at a page point: the video's id and the ms to play from (PAG-27). */
    fun videoTimeAt(x: Float, y: Float, r: Float): Pair<String, Long>?
    fun tableMarkdown(id: String): String
    fun tableTsv(id: String): String
    fun anchors(id: String): List<Anchor>
    fun connect(from: ConnectorEnd, to: ConnectorEnd, route: String, heads: String): CanvasObject
    fun mermaid(sel: CanvasSelection): String

    // Selection

    fun select(polygon: FloatArray, mostly: Boolean, kinds: SelectKinds): CanvasSelection
    fun selectRect(rect: InkRect, mostly: Boolean, kinds: SelectKinds): CanvasSelection
    fun hit(x: Float, y: Float, r: Float): CanvasSelection
    fun mirrorGroup(id: String): CanvasSelection
    fun transformItems(sel: CanvasSelection, m: Affine): PageChange

    /** [op]: forward, backward, front or back. */
    fun reorder(sel: CanvasSelection, op: String): PageChange
    fun group(sel: CanvasSelection): String
    fun ungroup(id: String): PageChange
    fun setLocked(sel: CanvasSelection, locked: Boolean): PageChange
    fun setStyle(sel: CanvasSelection, color: String?, width: Float?): PageChange
    fun moveToLayer(sel: CanvasSelection, layerId: String): PageChange
    fun setActiveLayer(layerId: String)

    // Tidying

    fun snap(sel: CanvasSelection, dx: Float, dy: Float, grid: Boolean, objects: Boolean): SnapResult

    /** [how]: left, center, right, top, middle or bottom. */
    fun align(sel: CanvasSelection, how: String): PageChange

    /** [axis]: horizontal or vertical. */
    fun distribute(sel: CanvasSelection, axis: String): PageChange
    fun straighten(sel: CanvasSelection): PageChange
    fun reflow(sel: CanvasSelection, width: Float, rtl: Boolean?): PageChange
    fun restyle(sel: CanvasSelection, amount: Float): PageChange
    fun restoreOriginal(sel: CanvasSelection): PageChange
    fun restylePreview(sel: CanvasSelection, amount: Float): List<StrokeView>

    // Erasing

    fun eraseStrokesFiltered(path: List<InkPoint>, radius: Float, filter: EraseFilter): PageChange
    fun erasePartialFiltered(path: List<InkPoint>, radius: Float, filter: EraseFilter): PageChange
    fun eraseAll(filter: EraseFilter): PageChange
    fun countMatching(filter: EraseFilter): Int

    // Clipboard and views

    /** An `org.inkstead.inkj` fragment of the selection. */
    fun copy(sel: CanvasSelection): String
    fun paste(fragment: String, x: Float, y: Float): PageChange
    fun fragmentSvg(fragment: String): String
    fun contentBounds(): InkRect
    fun minimapSvg(): String
}

/** The canvas side of a notebook: layers, outline, assets, export and planners. */
interface CanvasNotebook {
    /** Pages with the M4 summary fields filled in. */
    fun pages(): List<PageSummary>

    // Layers (PEN-20)

    fun layers(pageId: String): List<LayerInfo>
    fun addLayer(name: String, above: String?): LayerInfo
    fun updateLayer(info: LayerInfo)
    fun setLayerHiddenOn(id: String, pageId: String, hidden: Boolean)
    fun moveLayer(id: String, to: Int)
    fun duplicateLayer(id: String): LayerInfo
    fun deleteLayer(id: String)
    fun restoreLayer(id: String)
    fun mergeLayerDown(id: String)

    // Pages

    /** Moves items to another page in one undo step, keeping their ids. */
    fun moveItems(fromPage: String, sel: CanvasSelection, toPage: String, m: Affine)

    /** Inserts (or removes, for a negative [dy]) space at [y]; returns the pages that changed. */
    fun insertSpace(pageId: String, y: Float, dy: Float, pushToNext: Boolean): List<String>
    fun setPageLocked(pageId: String, locked: Boolean)
    fun openInRead(): Boolean
    fun setOpenInRead(read: Boolean)
    fun addWhiteboardPage(at: Int): PageSummary

    // Outline (PAG-11)

    fun outline(): List<OutlineItem>
    fun addOutline(title: String, pageId: String, y: Float, parent: String): OutlineItem
    fun updateOutline(item: OutlineItem)
    fun deleteOutline(id: String)
    fun sortOutlineByPage()

    // Assets, export, stickers and planners

    /** Stores the bytes once and returns the `assets/...` source for an object. */
    fun addAsset(bytes: ByteArray, ext: String): String

    /** The file of an asset source, to load it from disk. */
    fun assetPath(src: String): String
    fun exportPdf(dest: String, pageIds: List<String>, layerIds: List<String>, tape: Boolean)
    /** Stores a sticker's file as an asset and returns its `src` (not an object). */
    fun placeSticker(packId: String, stickerId: String): String

    /** Vector art of an `.inkj` or SVG asset in its own size; null for pictures. */
    fun assetArt(src: String): TemplateArt? = null
    fun plannerPage(date: String): String?
    fun templateArt(pageId: String): TemplateArt?
}

/** The canvas side of the library: links, whiteboards, stickers, planners and ink blocks. */
interface CanvasLibrary {
    fun resolveInkLink(target: String, fromPath: String): LinkTarget
    fun pageBacklinks(notebookPath: String, pageId: String): List<LinkRef>
    fun createWhiteboard(parent: String, title: String): LibraryItem

    fun stickerPacks(): List<StickerPack>
    fun stickers(packId: String, query: String, lang: String): List<Sticker>
    fun setPackHidden(id: String, hidden: Boolean)
    fun exportPack(id: String, dest: String)
    fun importPack(zip: String): StickerPack
    fun stickerFromSelection(notebookId: String, pageId: String, sel: CanvasSelection, name: String, packId: String): Sticker
    fun stickerFromImage(png: ByteArray, name: String, packId: String): Sticker

    fun createPlanner(parent: String, spec: PlannerSpec): LibraryItem

    // Handwriting blocks in Markdown (MD-18)

    fun createInkBlock(notePath: String, width: Float, height: Float, background: String): InkBlockInfo

    /** The block's single page; its save() also rewrites the `.svg`. */
    fun openInkBlock(inkjPath: String): InkPageHandle
    fun setInkBlockSize(inkjPath: String, width: Float, height: Float)
}

/**
 * Hands out the canvas companions for the handles of one core. Each returns null for a handle it
 * does not know (for example a stub handle given to the native support).
 */
interface CanvasSupport {
    val isNative: Boolean
    val geometry: CanvasGeometry

    fun page(handle: InkPageHandle): CanvasPage?
    fun notebook(handle: InkNotebookHandle): CanvasNotebook?
    fun library(handle: InkLibraryHandle): CanvasLibrary?
}
