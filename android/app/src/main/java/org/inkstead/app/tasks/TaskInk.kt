// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.tasks

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import org.inkstead.app.canvas.CanvasBridge
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.SceneRenderer
import org.inkstead.app.ink.InkRect
import org.inkstead.app.ink.PenTool
import org.inkstead.app.ink.StrokeView
import org.inkstead.app.knowledge.TaskItem
import java.util.Collections

/**
 * A handwritten task as ink (flow 9): the strokes written beside a notebook checkbox, cut from
 * its page, so the Tasks list shows the line as it was written with "Read as “…”" under it.
 */
object TaskInk {
    /** The ink of one task: its picture (null when only typed text sits beside the box) and page number. */
    class Crop(val bitmap: Bitmap?, val page: Int?, val book: String)

    /** How far from the box the line may run, pt: as far as the core looks for the task's words. */
    private const val REACH = 640f

    private val cache = Collections.synchronizedMap(HashMap<String, Crop?>())

    /** The page number of each notebook task seen, for the picker's note. */
    private val pages = Collections.synchronizedMap(HashMap<String, Int>())

    fun pageOf(task: TaskItem): Int? = pages[task.id]

    /** The cached crop for [task] as it was at [revision], if one was made. */
    fun cached(task: TaskItem, revision: Int, darkInk: Int?): Crop? = cache[key(task, revision) + "/" + darkInk]

    private fun key(task: TaskItem, revision: Int) = "${task.id}@$revision"

    /**
     * The strokes on the line of [box]: their bounds overlap the box's band and they start to its
     * reading side, each within [REACH] of it (pure, for tests).
     */
    fun lineStrokes(box: InkRect, strokes: List<InkRect>, rtl: Boolean = false): List<Int> {
        val mid = box.y + box.height / 2f
        val pad = maxOf(box.height * 0.5f, 4f)
        return strokes.indices.filter { i ->
            val r = strokes[i]
            val onLine = r.y - pad <= mid && mid <= r.bottom + pad
            val beside = if (rtl) r.right <= box.x + 2f && r.right >= box.x - REACH else r.x >= box.right - 2f && r.x <= box.right + REACH
            onLine && beside
        }
    }

    /**
     * Cuts the ink of [task] from its page, at [heightPx] high. Dark ink is drawn in [darkInk]
     * when set (the dark theme), as the dark pages show it. Runs on a background thread.
     */
    fun crop(repository: InkRepository, task: TaskItem, revision: Int, heightPx: Int, rtl: Boolean, darkInk: Int?): Crop? {
        val k = key(task, revision) + "/" + darkInk
        if (cache.containsKey(k)) return cache[k]
        val made = runCatching { make(repository, task, heightPx, rtl, darkInk) }.getOrNull()
        cache[k] = made
        return made
    }

    private fun make(repository: InkRepository, task: TaskItem, heightPx: Int, rtl: Boolean, darkInk: Int?): Crop? {
        val pageId = task.pageId ?: return null
        val objectId = task.objectId ?: return null
        val library = repository.library
        val item = library.item(task.path)
        val notebook = library.openNotebook(item.notebookId ?: return null)
        val pageNumber = notebook.pages().indexOfFirst { it.id == pageId }.takeIf { it >= 0 }?.plus(1)
        if (pageNumber != null) pages[task.id] = pageNumber
        val handle = notebook.openPage(pageId)
        val page = CanvasBridge.support.page(handle) ?: return Crop(null, pageNumber, notebook.title)
        val box = page.objects().firstOrNull { it.id == objectId }?.bounds ?: return Crop(null, pageNumber, notebook.title)
        val all: List<StrokeView> = handle.strokes().filter { it.style.tool != PenTool.Highlighter }
        // The page's own direction decides the side, not the app's: the words beside the box
        // on the side [rtl] prefers, else on the other.
        val rects = all.map { it.bbox }
        val picked = lineStrokes(box, rects, rtl).ifEmpty { lineStrokes(box, rects, !rtl) }.map { all[it] }
        if (picked.isEmpty()) return Crop(null, pageNumber, notebook.title)
        val bounds = picked.map { it.bbox }.reduce { a, b -> a.union(b) }
        val margin = 2f
        val scale = heightPx / (bounds.height + 2 * margin).coerceAtLeast(1f)
        val w = ((bounds.width + 2 * margin) * scale).toInt().coerceIn(1, 4096)
        val bitmap = Bitmap.createBitmap(w, heightPx.coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        canvas.scale(scale, scale)
        canvas.translate(margin - bounds.x, margin - bounds.y)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply { style = Paint.Style.FILL }
        for (s in picked) {
            val argb = SceneRenderer.argbOf(s)
            paint.color = if (darkInk != null && luminance(argb) < 0.3f) (argb and 0xFF000000.toInt()) or (darkInk and 0xFFFFFF) else argb
            canvas.drawPath(SceneRenderer.pathOf(s.outline), paint)
        }
        return Crop(bitmap, pageNumber, notebook.title)
    }

    private fun luminance(argb: Int): Float =
        (0.2126f * ((argb shr 16) and 0xFF) + 0.7152f * ((argb shr 8) and 0xFF) + 0.0722f * (argb and 0xFF)) / 255f
}
