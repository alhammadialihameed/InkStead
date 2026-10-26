// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

/**
 * The core API as the app sees it. [org.inkstead.app.core.CoreBridge] picks the native
 * implementation (the Rust core through UniFFI) when it is packaged, and [StubCore] otherwise.
 *
 * Calls can throw when a file cannot be read or written. Handles are safe to use from any
 * thread, but the editor makes all edits from the main thread and only saves elsewhere.
 */
interface InkCore {
    /** True for the Rust core, false for the in-memory stub. */
    val isNative: Boolean

    val version: String

    /** Opens (and if needed creates) the library folder at [path], as the device [deviceId]. */
    fun openLibrary(path: String, deviceId: String?): InkLibraryHandle

    fun newDeviceId(): String

    /** The outline polygon for a stroke in progress, `x0, y0, x1, y1, ...` in pt. */
    fun strokeOutline(style: StrokeStyle, points: List<InkPoint>): FloatArray

    /** Template names the core knows: at least "blank", "lined", "dotted" and "grid". */
    fun builtinTemplates(): List<String>
}

interface InkLibraryHandle {
    /** Handwritten notebooks, newest first. */
    fun listNotebooks(): List<NotebookInfo>

    fun createNotebook(title: String): NotebookInfo

    fun openNotebook(id: String): InkNotebookHandle

    /** The pen box. The core stores it in the library and fills in defaults on first run. */
    fun penPresets(): List<PenPreset>

    fun setPenPresets(presets: List<PenPreset>)
}

interface InkNotebookHandle {
    val id: String
    val title: String

    fun pages(): List<PageSummary>

    fun addPage(at: Int, template: String): PageSummary

    fun movePage(from: Int, to: Int)

    fun duplicatePage(pageId: String): PageSummary

    fun deletePage(pageId: String)

    fun setTemplate(pageId: String, template: String)

    fun setBookmark(pageId: String, bookmarked: Boolean)

    fun openPage(pageId: String): InkPageHandle

    /** The saved SVG preview of a page, for thumbnails. Empty when there is none yet. */
    fun pageSvg(pageId: String): String
}

/** One open page. Each edit is one undo step; the history lives as long as this handle. */
interface InkPageHandle {
    fun summary(): PageSummary

    fun strokes(): List<StrokeView>

    fun addStroke(style: StrokeStyle, points: List<InkPoint>): StrokeView

    /** Whole-stroke eraser: removes every stroke within [radius] of [path]. */
    fun eraseStrokesAt(path: List<InkPoint>, radius: Float): PageChange

    /** Precise eraser: cuts away what lies within [radius] of [path], splitting strokes. */
    fun erasePartial(path: List<InkPoint>, radius: Float): PageChange

    /** Ids of the strokes (mostly) inside [polygon], given as `x0, y0, x1, y1, ...`. */
    fun selectLasso(polygon: FloatArray): List<String>

    fun transform(ids: List<String>, m: Affine): PageChange

    fun delete(ids: List<String>): PageChange

    fun undo(): PageChange

    fun redo(): PageChange

    fun canUndo(): Boolean

    fun canRedo(): Boolean

    /** Writes the `.inkj` and the SVG preview. */
    fun save()
}
