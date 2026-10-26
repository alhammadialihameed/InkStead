// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.core

import org.inkstead.app.ink.Affine
import org.inkstead.app.ink.InkCore
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.ink.InkNotebookHandle
import org.inkstead.app.ink.InkPageHandle
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.NotebookInfo
import org.inkstead.app.ink.PageChange
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.PenPreset
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeStyle
import org.inkstead.app.ink.StrokeView
import org.inkstead.core.InkLibrary
import org.inkstead.core.InkNotebook
import org.inkstead.core.InkPage
import org.inkstead.core.NotebookKind
import org.inkstead.core.builtinTemplates as ffiBuiltinTemplates
import org.inkstead.core.coreVersion as ffiCoreVersion
import org.inkstead.core.newDeviceId as ffiNewDeviceId
import org.inkstead.core.openLibrary as ffiOpenLibrary
import org.inkstead.core.openLibraryAsDevice as ffiOpenLibraryAsDevice
import org.inkstead.core.strokeOutline as ffiStrokeOutline
import org.inkstead.core.Affine as FfiAffine
import org.inkstead.core.InkPoint as FfiInkPoint
import org.inkstead.core.PageChange as FfiPageChange
import org.inkstead.core.PageSummary as FfiPageSummary
import org.inkstead.core.PenPreset as FfiPenPreset
import org.inkstead.core.PenTool as FfiPenTool
import org.inkstead.core.Rect as FfiRect
import org.inkstead.core.StrokeStyle as FfiStrokeStyle
import org.inkstead.core.StrokeView as FfiStrokeView

/**
 * [InkCore] on top of the UniFFI bindings of inkstead-ffi. Only translates types; every decision
 * is the core's. CoreBridge finds this object by name, so it is only compiled when the bindings
 * exist (see app/build.gradle.kts).
 */
object NativeCore : InkCore {
    override val isNative: Boolean = true

    override val version: String by lazy { ffiCoreVersion() }

    override fun openLibrary(path: String, deviceId: String?): InkLibraryHandle =
        NativeLibrary(if (deviceId != null) ffiOpenLibraryAsDevice(path, deviceId) else ffiOpenLibrary(path))

    override fun newDeviceId(): String = ffiNewDeviceId()

    override fun strokeOutline(style: StrokeStyle, points: List<InkPoint>): FloatArray =
        ffiStrokeOutline(style.toFfi(), points.map { it.toFfi() }).toFloatArray()

    override fun builtinTemplates(): List<String> = ffiBuiltinTemplates()
}

private class NativeLibrary(private val lib: InkLibrary) : InkLibraryHandle {
    override fun listNotebooks(): List<NotebookInfo> =
        lib.listNotebooks().filter { it.kind == NotebookKind.INK }.map { NotebookInfo(it.id, it.title, it.modifiedMs) }

    override fun createNotebook(title: String): NotebookInfo =
        lib.createNotebook(title).let { NotebookInfo(it.id, it.title, it.modifiedMs) }

    override fun openNotebook(id: String): InkNotebookHandle = NativeNotebook(lib.openNotebook(id))

    override fun penPresets(): List<PenPreset> = lib.penPresets().map { it.toApp() }

    override fun setPenPresets(presets: List<PenPreset>) = lib.setPenPresets(presets.map { it.toFfi() })
}

private class NativeNotebook(private val nb: InkNotebook) : InkNotebookHandle {
    override val id: String = nb.id()
    override val title: String = nb.title()

    override fun pages(): List<PageSummary> = nb.pages().map { it.toApp() }

    override fun addPage(at: Int, template: String): PageSummary = nb.addPage(at.toUInt(), template).toApp()

    override fun movePage(from: Int, to: Int) = nb.movePage(from.toUInt(), to.toUInt())

    override fun duplicatePage(pageId: String): PageSummary = nb.duplicatePage(pageId).toApp()

    override fun deletePage(pageId: String) = nb.deletePage(pageId)

    override fun setTemplate(pageId: String, template: String) = nb.setTemplate(pageId, template)

    override fun setBookmark(pageId: String, bookmarked: Boolean) = nb.setBookmark(pageId, bookmarked)

    override fun openPage(pageId: String): InkPageHandle = NativePage(nb.openPage(pageId))

    override fun pageSvg(pageId: String): String = nb.pageSvg(pageId)
}

private class NativePage(private val page: InkPage) : InkPageHandle {
    override fun summary(): PageSummary = page.summary().toApp()

    override fun strokes(): List<StrokeView> = page.strokes().map { it.toApp() }

    override fun addStroke(style: StrokeStyle, points: List<InkPoint>): StrokeView =
        page.addStroke(style.toFfi(), points.map { it.toFfi() }).toApp()

    override fun eraseStrokesAt(path: List<InkPoint>, radius: Float): PageChange =
        page.eraseStrokesAt(path.map { it.toFfi() }, radius).toApp()

    override fun erasePartial(path: List<InkPoint>, radius: Float): PageChange =
        page.erasePartial(path.map { it.toFfi() }, radius).toApp()

    override fun selectLasso(polygon: FloatArray): List<String> = page.selectLasso(polygon.toList())

    override fun transform(ids: List<String>, m: Affine): PageChange = page.transform(ids, m.toFfi()).toApp()

    override fun delete(ids: List<String>): PageChange = page.delete(ids).toApp()

    override fun undo(): PageChange = page.undo().toApp()

    override fun redo(): PageChange = page.redo().toApp()

    override fun canUndo(): Boolean = page.canUndo()

    override fun canRedo(): Boolean = page.canRedo()

    override fun save() = page.save()
}

private fun PenTool.toFfi(): FfiPenTool = when (this) {
    PenTool.Ballpoint -> FfiPenTool.BALLPOINT
    PenTool.Fountain -> FfiPenTool.FOUNTAIN
    PenTool.Pencil -> FfiPenTool.PENCIL
    PenTool.Highlighter -> FfiPenTool.HIGHLIGHTER
}

private fun FfiPenTool.toApp(): PenTool = when (this) {
    FfiPenTool.BALLPOINT -> PenTool.Ballpoint
    FfiPenTool.FOUNTAIN -> PenTool.Fountain
    FfiPenTool.PENCIL -> PenTool.Pencil
    FfiPenTool.HIGHLIGHTER -> PenTool.Highlighter
}

private fun StrokeStyle.toFfi() = FfiStrokeStyle(tool = tool.toFfi(), color = color, width = width)

private fun FfiStrokeStyle.toApp() = StrokeStyle(tool = tool.toApp(), color = color, width = width)

private fun InkPoint.toFfi() = FfiInkPoint(
    x = x,
    y = y,
    pressure = pressure,
    altitude = altitude,
    azimuth = azimuth,
    tMs = tMs.coerceAtLeast(0).toUInt(),
)

private fun FfiRect.toApp() = InkRect(x = x, y = y, width = width, height = height)

private fun FfiStrokeView.toApp() = StrokeView(
    id = id,
    style = style.toApp(),
    bbox = bbox.toApp(),
    outline = outline.toFloatArray(),
    opacity = opacity,
)

private fun FfiPageChange.toApp() = PageChange(added = added.map { it.toApp() }, removed = removed)

private fun FfiPageSummary.toApp() = PageSummary(
    id = id,
    index = index.toInt(),
    template = template,
    width = width,
    height = height,
    bookmarked = bookmarked,
    modifiedMs = modifiedMs,
)

private fun FfiPenPreset.toApp() = PenPreset(id = id, name = name, style = style.toApp())

private fun PenPreset.toFfi() = FfiPenPreset(id = id, name = name, style = style.toFfi())

private fun Affine.toFfi() = FfiAffine(a = a, b = b, c = c, d = d, tx = tx, ty = ty)
