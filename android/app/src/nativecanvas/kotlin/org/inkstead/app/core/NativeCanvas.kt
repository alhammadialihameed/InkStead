// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.Anchor
import org.inkstead.app.ink.ArtPath
import org.inkstead.app.ink.ArtText
import org.inkstead.app.ink.CanvasGeometry
import org.inkstead.app.ink.CanvasLibrary
import org.inkstead.app.ink.CanvasNotebook
import org.inkstead.app.ink.CanvasObject
import org.inkstead.app.ink.CanvasPage
import org.inkstead.app.ink.CanvasSelection
import org.inkstead.app.ink.CanvasSupport
import org.inkstead.app.ink.CommitOptions
import org.inkstead.app.ink.CommitResult
import org.inkstead.app.ink.ConnectorEnd
import org.inkstead.app.ink.DaySlot
import org.inkstead.app.ink.EraseFilter
import org.inkstead.app.ink.Hotspot
import org.inkstead.app.ink.InkBlockInfo
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.LayerInfo
import org.inkstead.app.ink.LineStyle
import org.inkstead.app.ink.LinkTarget
import org.inkstead.app.ink.Measurement
import org.inkstead.app.ink.MirrorAxis
import org.inkstead.app.ink.ObjectKind
import org.inkstead.app.ink.OutlineItem
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.PenStyle
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.PlannerSpec
import org.inkstead.app.ink.RulerPose
import org.inkstead.app.ink.SelectKinds
import org.inkstead.app.ink.ShapeFit
import org.inkstead.app.ink.ShapeHandle
import org.inkstead.app.ink.ShapeHandleDrag
import org.inkstead.app.ink.ShapePanelGroup
import org.inkstead.app.ink.PointShape
import org.inkstead.app.ink.WatercolorPaint
import org.inkstead.app.ink.SnapResult
import org.inkstead.app.ink.Sticker
import org.inkstead.app.ink.StickerPack
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.ink.TemplateArt
import org.inkstead.app.library.LibraryItem
import org.inkstead.app.library.LinkRef
import org.inkstead.core.InkLibrary
import org.inkstead.core.InkNotebook
import org.inkstead.core.InkPage
import org.inkstead.core.adjustShape as ffiAdjustShape
import org.inkstead.core.circleToLassoAllowed as ffiCircleToLassoAllowed
import org.inkstead.core.circleToLassoClosePt as ffiCircleToLassoClosePt
import org.inkstead.core.dragShapeHandle as ffiDragShapeHandle
import org.inkstead.core.pointShape as ffiPointShape
import org.inkstead.core.pointShapeTap as ffiPointShapeTap
import org.inkstead.core.shapeHandleAt as ffiShapeHandleAt
import org.inkstead.core.shapeHandles as ffiShapeHandles
import org.inkstead.core.shapeIsPointKind as ffiShapeIsPointKind
import org.inkstead.core.shapeNewKinds as ffiShapeNewKinds
import org.inkstead.core.shapePanelGroups as ffiShapePanelGroups
import org.inkstead.core.watercolorImageDiff as ffiWatercolorImageDiff
import org.inkstead.core.watercolorTile as ffiWatercolorTile
import org.inkstead.core.newStrokeId as ffiNewStrokeId
import org.inkstead.core.watercolorTileCellPt as ffiWatercolorTileCellPt
import org.inkstead.core.watercolorWetnessSteps as ffiWatercolorWetnessSteps
import org.inkstead.core.fragmentSvg as ffiFragmentSvg
import org.inkstead.core.panelShape as ffiPanelShape
import org.inkstead.core.recognizeShape as ffiRecognizeShape
import org.inkstead.core.snapRulerAngle as ffiSnapRulerAngle
import org.inkstead.core.Anchor as FfiAnchor
import org.inkstead.core.CanvasObject as FfiCanvasObject
import org.inkstead.core.CommitOptions as FfiCommitOptions
import org.inkstead.core.ConnectorEnd as FfiConnectorEnd
import org.inkstead.core.EraseFilter as FfiEraseFilter
import org.inkstead.core.LayerInfo as FfiLayerInfo
import org.inkstead.core.LineStyle as FfiLineStyle
import org.inkstead.core.LinkTarget as FfiLinkTarget
import org.inkstead.core.MirrorAxis as FfiMirrorAxis
import org.inkstead.core.ObjectKind as FfiObjectKind
import org.inkstead.core.OutlineItem as FfiOutlineItem
import org.inkstead.core.PageChange as FfiPageChange
import org.inkstead.core.PageSummary as FfiPageSummary
import org.inkstead.core.PenStyle as FfiPenStyle
import org.inkstead.core.PlannerSpec as FfiPlannerSpec
import org.inkstead.core.Rect as FfiRect
import org.inkstead.core.RulerPose as FfiRulerPose
import org.inkstead.core.SelectKinds as FfiSelectKinds
import org.inkstead.core.Selection as FfiSelection
import org.inkstead.core.ShapeFit as FfiShapeFit
import org.inkstead.core.Sticker as FfiSticker
import org.inkstead.core.StickerPack as FfiStickerPack
import org.inkstead.core.StrokeView as FfiStrokeView
import org.inkstead.core.TemplateArt as FfiTemplateArt

/**
 * [CanvasSupport] on top of the M4 UniFFI bindings (advanced pen and canvas). Only translates
 * types; every decision is the core's. CanvasBridge finds this object by name; it is compiled
 * only when the bindings carry the M4 API (see app/build.gradle.kts), and it knows only the
 * handles NativeCore made.
 *
 * Names as in NativeCore: u32 is UInt, u16 is UShort, enums are UPPER_SNAKE_CASE, and the core's
 * `Selection` is the app's [CanvasSelection].
 */
object NativeCanvas : CanvasSupport {
    override val isNative: Boolean = true

    override val geometry: CanvasGeometry = object : CanvasGeometry {
        override fun recognizeShape(style: PenStyle, points: List<InkPoint>, always: Boolean): ShapeFit? =
            ffiRecognizeShape(style.toFfi(), points.map { it.toFfi() }, always)?.toApp()

        override fun adjustShape(fit: ShapeFit, x: Float, y: Float): ShapeFit = ffiAdjustShape(fit.toFfi(), x, y).toApp()

        override fun panelShape(kind: String, rect: InkRect): ShapeFit = ffiPanelShape(kind, rect.toFfi()).toApp()

        override fun snapRulerAngle(deg: Float): Float = ffiSnapRulerAngle(deg)

        override fun shapePanelGroups(): List<ShapePanelGroup> = ffiShapePanelGroups().map { ShapePanelGroup(it.id, it.kinds) }

        override fun shapeNewKinds(): List<String> = ffiShapeNewKinds()

        override fun isPointKind(kind: String): Boolean = ffiShapeIsPointKind(kind)

        override fun pointShape(kind: String, points: FloatArray, closed: Boolean): PointShape? =
            ffiPointShape(kind, points.toList(), closed)?.let { PointShape(it.fit.toApp(), it.thinned) }

        override fun pointShapeTap(points: FloatArray, x: Float, y: Float, doubleTap: Boolean): String =
            ffiPointShapeTap(points.toList(), x, y, doubleTap)

        override fun shapeHandles(params: String): List<ShapeHandle> = ffiShapeHandles(params).map { ShapeHandle(it.id, it.x, it.y) }

        override fun shapeHandleAt(params: String, x: Float, y: Float, radius: Float): String? = ffiShapeHandleAt(params, x, y, radius)

        override fun dragShapeHandle(params: String, id: String, x: Float, y: Float, all: Boolean): ShapeHandleDrag? =
            ffiDragShapeHandle(params, id, x, y, all)?.let { ShapeHandleDrag(it.fit.toApp(), it.valueKind, it.value) }

        override fun watercolorTile(): ByteArray = ffiWatercolorTile()

        override fun watercolorTileCellPt(): Float = ffiWatercolorTileCellPt()

        override fun watercolorWetnessSteps(): List<Float> = ffiWatercolorWetnessSteps()

        override fun watercolorImageDiff(a: ByteArray, b: ByteArray, tolerance: Int): Float =
            ffiWatercolorImageDiff(a, b, tolerance.coerceIn(0, 255).toUByte())

        override fun circleToLassoAllowed(tool: PenTool, fillMode: Boolean): Boolean = ffiCircleToLassoAllowed(tool.toFfi(), fillMode)

        override fun circleToLassoClosePt(): Float = ffiCircleToLassoClosePt()
    }

    override fun page(handle: InkPageHandle): CanvasPage? = (handle as? NativePage)?.let { NativeCanvasPage(it.page) }

    override fun notebook(handle: InkNotebookHandle): CanvasNotebook? = (handle as? NativeNotebook)?.let { NativeCanvasNotebook(it.nb) }

    override fun library(handle: InkLibraryHandle): CanvasLibrary? = (handle as? NativeLibrary)?.let { NativeCanvasLibrary(it.lib) }
}

private class NativeCanvasPage(private val page: InkPage) : CanvasPage {
    override fun strokes(): List<StrokeView> = page.strokes().map { it.toCanvas() }

    override fun objects(): List<CanvasObject> = page.objects().map { it.toApp() }

    override fun objectsIn(rect: InkRect): List<CanvasObject> = page.objectsIn(rect.toFfi()).map { it.toApp() }

    override fun strokesIn(rect: InkRect): List<StrokeView> = page.strokesIn(rect.toFfi()).map { it.toCanvas() }

    override fun undo(): PageChange = page.undo().toCanvas()

    override fun redo(): PageChange = page.redo().toCanvas()

    override fun canUndo(): Boolean = page.canUndo()

    override fun canRedo(): Boolean = page.canRedo()

    override fun takeRemoteChange(): PageChange = page.takeRemoteChange().toCanvas()

    override fun delete(ids: List<String>): PageChange = page.delete(ids).toCanvas()

    // Pen

    override fun newStrokeId(): String = ffiNewStrokeId()

    override fun commit(style: PenStyle, points: List<InkPoint>, opts: CommitOptions): CommitResult =
        page.commit(style.toFfi(), points.map { it.toFfi() }, opts.toFfi()).let {
            CommitResult(change = it.change.toCanvas(), kind = it.kind, lengthPt = it.lengthPt)
        }

    override fun addShape(style: PenStyle, fit: ShapeFit): PageChange = page.addShape(style.toFfi(), fit.toFfi()).toCanvas()

    override fun fitShapeToPage(fit: ShapeFit): ShapeFit = page.fitShapeToPage(fit.toFfi()).toApp()

    override fun reshape(id: String, fit: ShapeFit): PageChange = page.reshape(id, fit.toFfi()).toCanvas()

    override fun watercolorPaint(id: String, darkPage: Boolean, eInk: Boolean): WatercolorPaint? =
        page.watercolorPaint(id, darkPage, eInk)?.let {
            WatercolorPaint(it.color, it.bodyAlpha, it.edgeAlpha, it.edgeWidthPt, it.bleedPt, it.bleedAlpha, it.textureStrength, it.stamps.toFloatArray())
        }

    override fun circleToLasso(tool: PenTool, fillMode: Boolean, points: FloatArray, mostly: Boolean, kinds: SelectKinds): CanvasSelection? =
        page.circleToLasso(tool.toFfi(), fillMode, points.toList(), mostly, kinds.toFfi())?.toApp()

    override fun watercolorReference(id: String, x: Float, y: Float, width: Int, height: Int, scale: Float, darkPage: Boolean): ByteArray? =
        page.watercolorReference(id, x, y, width.toUInt(), height.toUInt(), scale, darkPage)

    override fun measure(ids: List<String>, scale: Float): Measurement? =
        page.measure(ids, scale)?.let { Measurement(kind = it.kind, value = it.value, label = it.label) }

    // Objects

    override fun addObject(json: String): CanvasObject = page.addObject(json).toApp()

    override fun updateObject(id: String, patch: String): PageChange = page.updateObject(id, patch).toCanvas()

    override fun objectText(id: String, cell: String?): String = page.objectText(id, cell)

    override fun editObjectText(id: String, cell: String?, start: Int, len: Int, text: String) {
        // Offsets are UTF-16 units, as in Kotlin strings.
        page.editObjectText(id, cell, start.u(), len.u(), text)
    }

    override fun tableEdit(id: String, op: String, index: Int, to: Int): PageChange =
        page.tableEdit(id, op, index.u(), to.u()).toCanvas()

    override fun toggleCheckbox(id: String): PageChange = page.toggleCheckbox(id).toCanvas()

    override fun ungroupSticky(id: String): PageChange = page.ungroupSticky(id).toCanvas()

    override fun setVideoPlaying(media: String?, atMs: Long) = page.setVideoPlaying(media, atMs.coerceAtLeast(0).toULong())

    override fun videoTimeAt(x: Float, y: Float, r: Float): Pair<String, Long>? =
        page.videoTimeAt(x, y, r)?.let { it.media to it.atMs.toLong() }

    override fun tableMarkdown(id: String): String = page.tableMarkdown(id)

    override fun tableTsv(id: String): String = page.tableTsv(id)

    override fun anchors(id: String): List<Anchor> = page.anchors(id).map { it.toApp() }

    override fun connect(from: ConnectorEnd, to: ConnectorEnd, route: String, heads: String): CanvasObject =
        page.connect(from.toFfi(), to.toFfi(), route, heads).toApp()

    override fun mermaid(sel: CanvasSelection): String = page.mermaid(sel.toFfi())

    // Selection

    override fun select(polygon: FloatArray, mostly: Boolean, kinds: SelectKinds): CanvasSelection =
        page.select(polygon.toList(), mostly, kinds.toFfi()).toApp()

    override fun selectRect(rect: InkRect, mostly: Boolean, kinds: SelectKinds): CanvasSelection =
        page.selectRect(rect.toFfi(), mostly, kinds.toFfi()).toApp()

    override fun hit(x: Float, y: Float, r: Float): CanvasSelection = page.hit(x, y, r).toApp()

    override fun mirrorGroup(id: String): CanvasSelection = page.mirrorGroup(id).toApp()

    override fun transformItems(sel: CanvasSelection, m: Affine): PageChange = page.transformItems(sel.toFfi(), m.toFfi()).toCanvas()

    override fun reorder(sel: CanvasSelection, op: String): PageChange = page.reorder(sel.toFfi(), op).toCanvas()

    override fun group(sel: CanvasSelection): String = page.group(sel.toFfi())

    override fun ungroup(id: String): PageChange = page.ungroup(id).toCanvas()

    override fun setLocked(sel: CanvasSelection, locked: Boolean): PageChange = page.setLocked(sel.toFfi(), locked).toCanvas()

    override fun setStyle(sel: CanvasSelection, color: String?, width: Float?): PageChange =
        page.setStyle(sel.toFfi(), color, width).toCanvas()

    override fun moveToLayer(sel: CanvasSelection, layerId: String): PageChange = page.moveToLayer(sel.toFfi(), layerId).toCanvas()

    override fun setActiveLayer(layerId: String) = page.setActiveLayer(layerId)

    // Tidying

    override fun snap(sel: CanvasSelection, dx: Float, dy: Float, grid: Boolean, objects: Boolean): SnapResult =
        page.snap(sel.toFfi(), dx, dy, grid, objects).let { SnapResult(it.dx, it.dy, it.guides.toFloatArray(), it.spacing) }

    override fun align(sel: CanvasSelection, how: String): PageChange = page.align(sel.toFfi(), how).toCanvas()

    override fun distribute(sel: CanvasSelection, axis: String): PageChange = page.distribute(sel.toFfi(), axis).toCanvas()

    override fun straighten(sel: CanvasSelection): PageChange = page.straighten(sel.toFfi()).toCanvas()

    override fun reflow(sel: CanvasSelection, width: Float, rtl: Boolean?): PageChange = page.reflow(sel.toFfi(), width, rtl).toCanvas()

    override fun restyle(sel: CanvasSelection, amount: Float): PageChange = page.restyle(sel.toFfi(), amount).toCanvas()

    override fun restoreOriginal(sel: CanvasSelection): PageChange = page.restoreOriginal(sel.toFfi()).toCanvas()

    override fun restylePreview(sel: CanvasSelection, amount: Float): List<StrokeView> =
        page.restylePreview(sel.toFfi(), amount).map { it.toCanvas() }

    // Erasing

    override fun eraseStrokesFiltered(path: List<InkPoint>, radius: Float, filter: EraseFilter): PageChange =
        page.eraseStrokesFiltered(path.map { it.toFfi() }, radius, filter.toFfi()).toCanvas()

    override fun erasePartialFiltered(path: List<InkPoint>, radius: Float, filter: EraseFilter): PageChange =
        page.erasePartialFiltered(path.map { it.toFfi() }, radius, filter.toFfi()).toCanvas()

    override fun eraseAll(filter: EraseFilter): PageChange = page.eraseAll(filter.toFfi()).toCanvas()

    override fun countMatching(filter: EraseFilter): Int = page.countMatching(filter.toFfi()).toInt()

    // Clipboard and views

    override fun copy(sel: CanvasSelection): String = page.copy(sel.toFfi())

    override fun paste(fragment: String, x: Float, y: Float): PageChange = page.paste(fragment, x, y).toCanvas()

    override fun fragmentSvg(fragment: String): String = ffiFragmentSvg(fragment)

    override fun contentBounds(): InkRect = page.contentBounds().toApp()

    override fun minimapSvg(): String = page.minimapSvg()
}

private class NativeCanvasNotebook(private val nb: InkNotebook) : CanvasNotebook {
    override fun pages(): List<PageSummary> = nb.pages().map { it.toCanvas() }

    // Layers

    // `order` is the position among live layers, the index moveLayer takes; deleted layers
    // keep the position after the last live one.
    override fun layers(pageId: String): List<LayerInfo> {
        var live = 0
        val all = nb.layers(pageId)
        val liveCount = all.count { it.deletedAtMs == null }
        var deleted = liveCount
        return all.map { l -> l.toApp(if (l.deletedAtMs == null) live++ else deleted++) }
    }

    override fun addLayer(name: String, above: String?): LayerInfo = nb.addLayer(name, above).toApp(0)

    // The core ignores `order` here: layers move with moveLayer.
    override fun updateLayer(info: LayerInfo) = nb.updateLayer(info.toFfi())

    override fun setLayerHiddenOn(id: String, pageId: String, hidden: Boolean) = nb.setLayerHiddenOn(id, pageId, hidden)

    override fun moveLayer(id: String, to: Int) = nb.moveLayer(id, to.u())

    override fun duplicateLayer(id: String): LayerInfo = nb.duplicateLayer(id).toApp(0)

    override fun deleteLayer(id: String) = nb.deleteLayer(id)

    override fun restoreLayer(id: String) = nb.restoreLayer(id)

    override fun mergeLayerDown(id: String) = nb.mergeLayerDown(id)

    // Pages

    override fun moveItems(fromPage: String, sel: CanvasSelection, toPage: String, m: Affine) {
        nb.moveItems(fromPage, sel.toFfi(), toPage, m.toFfi())
    }

    override fun insertSpace(pageId: String, y: Float, dy: Float, pushToNext: Boolean): List<String> =
        nb.insertSpace(pageId, y, dy, pushToNext)

    override fun setPageLocked(pageId: String, locked: Boolean) = nb.setPageLocked(pageId, locked)

    override fun openInRead(): Boolean = nb.openInRead()

    override fun setOpenInRead(read: Boolean) = nb.setOpenInRead(read)

    override fun addWhiteboardPage(at: Int): PageSummary = nb.addWhiteboardPage(at.u()).toCanvas()

    // Outline

    override fun outline(): List<OutlineItem> = nb.outline().map { it.toApp() }

    override fun addOutline(title: String, pageId: String, y: Float, parent: String): OutlineItem =
        nb.addOutline(title, pageId, y, parent).toApp()

    override fun updateOutline(item: OutlineItem) = nb.updateOutline(item.toFfi())

    override fun deleteOutline(id: String) = nb.deleteOutline(id)

    override fun sortOutlineByPage() = nb.sortOutlineByPage()

    // Assets, export, stickers and planners

    override fun addAsset(bytes: ByteArray, ext: String): String = nb.addAsset(bytes, ext)

    override fun assetPath(src: String): String = nb.assetPath(src)

    override fun exportPdf(dest: String, pageIds: List<String>, layerIds: List<String>, tape: Boolean) =
        nb.exportPdf(dest, pageIds, layerIds, tape)

    override fun placeSticker(packId: String, stickerId: String): String = nb.placeSticker(packId, stickerId)

    override fun assetArt(src: String): TemplateArt? = nb.assetArt(src)?.toApp()

    override fun plannerPage(date: String): String? = nb.plannerPage(date)

    override fun templateArt(pageId: String): TemplateArt? = nb.templateArt(pageId)?.toApp()
}

private class NativeCanvasLibrary(private val lib: InkLibrary) : CanvasLibrary {
    override fun resolveInkLink(target: String, fromPath: String): LinkTarget = lib.resolveInkLink(target, fromPath).toApp()

    override fun pageBacklinks(notebookPath: String, pageId: String): List<LinkRef> =
        lib.pageBacklinks(notebookPath, pageId).map { it.toApp() }

    override fun createWhiteboard(parent: String, title: String): LibraryItem = lib.createWhiteboard(parent, title).toApp()

    override fun stickerPacks(): List<StickerPack> = lib.stickerPacks().map { it.toApp() }

    override fun stickers(packId: String, query: String, lang: String): List<Sticker> =
        lib.stickers(packId, query, lang).map { it.toApp() }

    override fun setPackHidden(id: String, hidden: Boolean) = lib.setPackHidden(id, hidden)

    override fun exportPack(id: String, dest: String) = lib.exportPack(id, dest)

    override fun importPack(zip: String): StickerPack = lib.importPack(zip).toApp()

    override fun stickerFromSelection(notebookId: String, pageId: String, sel: CanvasSelection, name: String, packId: String): Sticker =
        lib.stickerFromSelection(notebookId, pageId, sel.toFfi(), name, packId).toApp()

    override fun stickerFromImage(png: ByteArray, name: String, packId: String): Sticker =
        lib.stickerFromImage(png, name, packId).toApp()

    override fun createPlanner(parent: String, spec: PlannerSpec): LibraryItem = lib.createPlanner(parent, spec.toFfi()).toApp()

    override fun createInkBlock(notePath: String, width: Float, height: Float, background: String): InkBlockInfo =
        lib.createInkBlock(notePath, width, height, background).let {
            InkBlockInfo(svgPath = it.svgPath, inkjPath = it.inkjPath, embed = it.embed, width = it.width, height = it.height)
        }

    override fun openInkBlock(inkjPath: String): InkPageHandle = NativePage(lib.openInkBlock(inkjPath))

    override fun setInkBlockSize(inkjPath: String, width: Float, height: Float) = lib.setInkBlockSize(inkjPath, width, height)
}

// Mapping

private fun Int.u(): UInt = coerceAtLeast(0).toUInt()

private fun InkRect.toFfi() = FfiRect(x = x, y = y, width = width, height = height)

private fun LineStyle.toFfi(): FfiLineStyle = when (this) {
    LineStyle.Solid -> FfiLineStyle.SOLID
    LineStyle.Dashed -> FfiLineStyle.DASHED
    LineStyle.Dotted -> FfiLineStyle.DOTTED
}

private fun PenStyle.toFfi() = FfiPenStyle(
    tool = tool.toFfi(),
    color = color,
    width = width,
    lineStyle = lineStyle.toFfi(),
    opacity = opacity,
    nibAngle = nibAngle,
    ratio = ratio,
    fill = fill,
    // The core stores no heads field for "none"; empty means the default of the shape.
    heads = heads.takeUnless { it == "none" }.orEmpty(),
    pattern = pattern,
    wetness = wetness,
    texture = texture,
)

private fun ShapeFit.toFfi() = FfiShapeFit(kind = kind, params = params, outline = outline.toList())

private fun FfiShapeFit.toApp() = ShapeFit(kind = kind, params = params, outline = outline.toFloatArray())

private fun MirrorAxis.toFfi() = FfiMirrorAxis(kind = kind, x = x, y = y, angleDeg = angleDeg)

private fun RulerPose.toFfi() = FfiRulerPose(kind = kind, x = x, y = y, angleDeg = angleDeg, scale = scale)

private fun CommitOptions.toFfi() = FfiCommitOptions(scribble = scribble, mirror = mirror?.toFfi(), ruler = ruler?.toFfi(), id = strokeId)

/** A stroke with the M4 fields (layer, z-order, shape, fill, tape pattern, mirror, group). */
private fun FfiStrokeView.toCanvas() = StrokeView(
    id = id,
    style = style.toApp(),
    bbox = bbox.toApp(),
    outline = outline.toFloatArray(),
    opacity = opacity,
    layer = layer,
    z = z,
    shape = shape,
    fillOutline = fillOutline.toFloatArray(),
    fillColor = fillColor,
    pattern = pattern,
    mirrorOf = mirrorOf,
    group = group,
)

private fun FfiPageChange.toCanvas() = PageChange(
    added = added.map { it.toCanvas() },
    removed = removed,
    addedObjects = addedObjects.map { it.toApp() },
    removedObjects = removedObjects,
)

private fun FfiPageSummary.toCanvas() = PageSummary(
    id = id,
    index = index.toInt(),
    template = template,
    width = width,
    height = height,
    bookmarked = bookmarked,
    modifiedMs = modifiedMs,
    kind = kind,
    locked = locked,
    plannerDate = plannerDate,
    rotation = rotation.toInt(),
)

private fun FfiObjectKind.toApp(): ObjectKind = when (this) {
    FfiObjectKind.TEXT -> ObjectKind.Text
    FfiObjectKind.TABLE -> ObjectKind.Table
    FfiObjectKind.IMAGE -> ObjectKind.Image
    FfiObjectKind.STICKER -> ObjectKind.Sticker
    FfiObjectKind.LINK -> ObjectKind.Link
    FfiObjectKind.LINK_CARD -> ObjectKind.LinkCard
    FfiObjectKind.FRAME -> ObjectKind.Frame
    FfiObjectKind.CONNECTOR -> ObjectKind.Connector
    FfiObjectKind.CHECKBOX -> ObjectKind.Checkbox
    FfiObjectKind.UNKNOWN -> ObjectKind.Unknown
}

private fun FfiCanvasObject.toApp() = CanvasObject(
    id = id,
    kind = kind.toApp(),
    layer = layer,
    z = z,
    x = x,
    y = y,
    w = w,
    h = h,
    rot = rot,
    locked = locked,
    group = group,
    link = link,
    json = json,
    path = path.toFloatArray(),
    pathIsOutline = true,
)

private fun FfiAnchor.toApp() = Anchor(name = name, x = x, y = y)

private fun ConnectorEnd.toFfi() = FfiConnectorEnd(objectId = objectId, anchor = anchor, x = x, y = y)

private fun SelectKinds.toFfi() = FfiSelectKinds(
    ink = ink,
    highlights = highlights,
    shapes = shapes,
    tape = tape,
    images = images,
    text = text,
    stickers = stickers,
)

private fun FfiSelection.toApp() = CanvasSelection(strokes = strokes, objects = objects, lockedSkipped = lockedSkipped.toInt())

private fun CanvasSelection.toFfi() = FfiSelection(strokes = strokes, objects = objects, lockedSkipped = lockedSkipped.u())

private fun EraseFilter.toFfi() = FfiEraseFilter(
    ink = ink,
    highlights = highlights,
    shapes = shapes,
    tape = tape,
    color = color,
    layer = layer,
)

/** The core orders layers by a fractional index; the app by position, bottom first. */
private fun FfiLayerInfo.toApp(position: Int) = LayerInfo(
    id = id,
    name = name,
    order = position,
    visible = visible,
    locked = locked,
    opacity = opacity,
    hiddenOnPage = hiddenOnPage,
    deletedAtMs = deletedAtMs,
)

private fun LayerInfo.toFfi() = FfiLayerInfo(
    id = id,
    name = name,
    order = "",
    visible = visible,
    locked = locked,
    opacity = opacity,
    hiddenOnPage = hiddenOnPage,
    deletedAtMs = deletedAtMs,
)

private fun FfiOutlineItem.toApp() = OutlineItem(
    id = id,
    title = title,
    pageId = pageId,
    y = y,
    parent = parent,
    order = order,
    pageDeleted = pageDeleted,
)

private fun OutlineItem.toFfi() = FfiOutlineItem(
    id = id,
    title = title,
    pageId = pageId,
    y = y,
    parent = parent,
    order = order,
    pageDeleted = pageDeleted,
)

private fun FfiLinkTarget.toApp() = LinkTarget(
    kind = kind,
    path = path,
    pageId = pageId,
    heading = heading,
    page = page?.toInt(),
    url = url,
)

private fun FfiStickerPack.toApp() = StickerPack(id = id, name = name, builtin = builtin, hidden = hidden)

private fun FfiSticker.toApp() = Sticker(id = id, name = name, keywords = keywords, kind = kind, path = path)

private fun PlannerSpec.toFfi() = FfiPlannerSpec(
    title = title,
    from = from,
    to = to,
    pages = pages,
    weekStart = weekStart,
    locale = locale,
    hijri = hijri,
    style = style,
    paper = paper,
    weekLayout = weekLayout,
)

private fun FfiTemplateArt.toApp() = TemplateArt(
    paths = paths.map { ArtPath(outline = it.outline.toFloatArray(), color = it.color, fill = it.fill) },
    texts = texts.map { ArtText(x = it.x, y = it.y, size = it.size, text = it.text, weight = it.weight.toInt(), align = it.align, rtl = it.rtl) },
    hotspots = hotspots.map { Hotspot(rect = it.rect.toApp(), pageId = it.pageId) },
    slots = slots.map { DaySlot(date = it.date, rect = it.rect.toApp()) },
)
