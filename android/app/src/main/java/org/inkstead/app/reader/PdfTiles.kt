// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.app.ActivityManager
import android.content.ComponentCallbacks2
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BlendMode
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocSize
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.FieldKind
import org.inkstead.app.document.FormField
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.RenderQueue
import org.inkstead.app.document.SizedLru
import org.inkstead.app.document.TileGrid
import org.inkstead.app.ink.InkColor
import org.inkstead.app.ink.ViewTransform

/**
 * Renders PDF pages through the core (pdfium) in 512-pixel tiles (DOC-14). A low-resolution
 * preview of the whole page comes first, then the visible tiles at the zoom on screen. Bitmaps
 * live in an LRU cache with a byte budget of a quarter of the available memory (at most
 * 512 MB), halved on a low-memory warning.
 *
 * Requests run on one background thread in a [RenderQueue]: the preview of the page on screen
 * first, then its tiles, then the previews of the pages before and after it, so a page turn
 * usually finds its preview ready. Sharp tiles wait until a page has been on screen for
 * [SETTLE_MS], so quick page turns do not queue tiles for pages already left behind (each
 * render holds PDFium's lock, which every other core call on the document waits for). Requests
 * for pages no longer wanted are dropped. Nothing here renders or decodes on the main thread.
 */
class PdfTiles(
    context: Context,
    private val doc: DocumentHandle,
    private val pageCount: Int = Int.MAX_VALUE,
    /** Page sizes known without a core call, for previews of the neighbouring pages. */
    private val knownSize: (Int) -> DocSize? = { null },
) : ComponentCallbacks2 {
    private val app = context.applicationContext
    private val main = Handler(Looper.getMainLooper())

    private sealed interface Key {
        val page: Int

        data class Preview(override val page: Int) : Key
        data class Part(val tile: TileGrid.Tile) : Key {
            override val page: Int get() = tile.page
        }
    }

    // All guarded by `this`.
    private val cache = SizedLru<Key, Bitmap>(budget(app)) { it.allocationByteCount.toLong() }
    private val queue = RenderQueue<Key>()
    private val dims = HashMap<Key, DocSize>()
    private var wanted: Set<Key> = emptySet()
    private var prefetchWanted: Set<Key> = emptySet()
    private var shownPage = -1
    private var shownAt = 0L

    @Volatile
    private var closed = false

    private val settleCheck = Runnable { onReady() }

    private val worker = Thread(::loop, "inkstead-pdf-tiles").apply {
        priority = Thread.NORM_PRIORITY - 1
        isDaemon = true
    }

    /** Called on the main thread when new bitmaps are ready. */
    var onReady: () -> Unit = {}

    init {
        app.registerComponentCallbacks(this)
        worker.start()
    }

    /**
     * What to draw for [page] (of [pdfWidth] by [pdfHeight] points) under the ink. Asks for the
     * bitmaps that are missing; [onReady] says when they arrive.
     */
    fun frame(
        page: Int,
        pdfWidth: Float,
        pdfHeight: Float,
        transform: ViewTransform,
        viewWidth: Int,
        viewHeight: Int,
        look: PageLook,
    ): (Canvas) -> Unit {
        val visible = DocRect.spanning(
            transform.toPageX(0f), transform.toPageY(0f),
            transform.toPageX(viewWidth.toFloat()), transform.toPageY(viewHeight.toFloat()),
        )
        val level = TileGrid.levelFor(transform.scale)
        val tiles = TileGrid.visibleTiles(page, level, pdfWidth, pdfHeight, visible)
        val previewKey = Key.Preview(page)
        val size = DocSize(pdfWidth, pdfHeight)
        val now = SystemClock.uptimeMillis()
        val preview: Bitmap?
        val ready = ArrayList<Pair<DocRect, Bitmap>>()
        var waitMs = 0L
        synchronized(this) {
            if (page != shownPage) {
                shownPage = page
                shownAt = now
            }
            val want = LinkedHashSet<Key>()
            want += previewKey
            tiles.mapTo(want) { Key.Part(it) }
            wanted = want
            prefetchWanted = listOf(page + 1, page - 1).filter { it in 0 until pageCount }.mapTo(LinkedHashSet()) { Key.Preview(it) }
            // Jobs for pages left behind would only hold up the ones on screen.
            queue.retain { it in wanted || it in prefetchWanted }
            preview = cache[previewKey]
            for (t in tiles) {
                val b = cache[Key.Part(t)]
                if (b != null) ready += TileGrid.clipped(t, pdfWidth, pdfHeight) to b
            }
            // The preview first, so a jump shows something within a moment (DOC-14).
            if (preview == null) request(previewKey, size, RenderQueue.Priority.Preview)
            // A level is only worth tiles when it is sharper than the preview, and only once the
            // page stays on screen.
            if (preview == null || TileGrid.scaleOf(level) > previewScale(pdfWidth, pdfHeight)) {
                val settledIn = SETTLE_MS - (now - shownAt)
                if (settledIn <= 0) {
                    for (t in tiles) if (!cache.containsKey(Key.Part(t))) request(Key.Part(t), size, RenderQueue.Priority.Tile)
                } else {
                    waitMs = settledIn
                }
            }
            for (k in prefetchWanted) {
                if (!cache.containsKey(k)) request(k, knownSize(k.page), RenderQueue.Priority.Prefetch)
            }
        }
        main.removeCallbacks(settleCheck)
        if (waitMs > 0) main.postDelayed(settleCheck, waitMs)
        return { canvas -> draw(canvas, pdfWidth, pdfHeight, preview, ready, look) }
    }

    private fun previewScale(w: Float, h: Float) = TileGrid.previewScale(w, h, PREVIEW_PX)

    /** Queues [key]; [size] is the page size when known (else the worker asks the core). Under the lock. */
    private fun request(key: Key, size: DocSize?, priority: RenderQueue.Priority) {
        if (size != null) dims[key] = size
        queue.push(key, priority)
        (this as Object).notifyAll()
    }

    private fun loop() {
        while (!closed) {
            var key: Key? = null
            var size: DocSize? = null
            synchronized(this) {
                while (!closed && queue.isEmpty()) {
                    try {
                        (this as Object).wait()
                    } catch (e: InterruptedException) {
                        return
                    }
                }
                if (closed) return
                val next = queue.pop()
                size = next?.let { dims.remove(it) }
                if (next != null && (next in wanted || next in prefetchWanted) && !cache.containsKey(next)) key = next
            }
            val job = key ?: continue
            render(job, size)
        }
    }

    private fun render(key: Key, size: DocSize?) {
        val tr = ReaderTrace.now()
        val bitmap = runCatching {
            val (w, h) = (size ?: doc.pageSize(key.page)).let { it.width to it.height }
            val png = when (key) {
                is Key.Preview -> doc.renderPage(key.page, previewScale(w, h))
                is Key.Part -> doc.renderTile(key.tile.page, key.tile.scale, TileGrid.clipped(key.tile, w, h))
            }
            BitmapFactory.decodeByteArray(png, 0, png.size)
        }.getOrNull()
        if (key is Key.Preview) ReaderTrace.log("preview ${key.page} ms=${ReaderTrace.now() - tr}")
        val show: Boolean
        synchronized(this) {
            if (bitmap != null && !closed) cache.put(key, bitmap)
            show = bitmap != null && key in wanted
        }
        if (show) main.post {
            if (key is Key.Preview) ReaderTrace.firstPage()
            onReady()
        }
    }

    private val paint = ThreadLocal.withInitial { Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG) }

    private fun draw(canvas: Canvas, w: Float, h: Float, preview: Bitmap?, tiles: List<Pair<DocRect, Bitmap>>, look: PageLook) {
        val p = paint.get()!!
        p.blendMode = null
        p.style = Paint.Style.FILL
        p.color = look.paper
        canvas.drawRect(0f, 0f, w, h, p)
        if (preview != null) canvas.drawBitmap(preview, null, RectF(0f, 0f, w, h), p)
        for ((r, b) in tiles) canvas.drawBitmap(b, null, RectF(r.x, r.y, r.right, r.bottom), p)
        look.drawMargin(canvas, w, h, p)
        // Highlights sit on the text like a marker: multiplied, so the text stays dark (DOC-03).
        for (hl in look.highlights) {
            val c = InkColor.toArgb(hl.color)
            if (hl.isLine) {
                // Mark A1: an underline or strikethrough is a line in its own color, at full strength.
                p.color = (0xF2 shl 24) or (c and 0xFFFFFF)
                for (r in hl.rects) {
                    val l = org.inkstead.app.document.MarkKinds.line(r, hl.kind)
                    canvas.drawRect(l.x, l.y, l.right, l.bottom, p)
                }
                if (hl.note.isNotBlank()) look.drawNoteMark(canvas, hl, w, p)
                continue
            }
            p.color = (HIGHLIGHT_ALPHA shl 24) or (c and 0xFFFFFF)
            p.blendMode = BlendMode.MULTIPLY
            for (r in hl.rects) canvas.drawRect(r.x, r.y, r.right, r.bottom, p)
            p.blendMode = null
            if (hl.note.isNotBlank()) look.drawNoteMark(canvas, hl, w, p)
        }
        if (look.hits.isNotEmpty()) {
            p.style = Paint.Style.STROKE
            p.strokeWidth = 1.5f / look.scale
            p.color = look.hitColor
            for (r in look.hits) canvas.drawRect(r.x - 1, r.y - 1, r.right + 1, r.bottom + 1, p)
            p.style = Paint.Style.FILL
            p.color = (0x40 shl 24) or (look.hitColor and 0xFFFFFF)
            for (r in look.hits) canvas.drawRect(r.x - 1, r.y - 1, r.right + 1, r.bottom + 1, p)
        }
        if (look.fields.isNotEmpty()) {
            p.style = Paint.Style.FILL
            p.color = look.fieldColor
            for (r in look.fields) canvas.drawRect(r.x, r.y, r.right, r.bottom, p)
        }
        look.drawFieldValues(canvas, p)
    }

    /** A small thumbnail of a page, for the Pages tab and the library (blocking; not on main). */
    fun thumbnail(page: Int, targetPx: Int): Bitmap? = runCatching {
        val size = doc.pageSize(page)
        val png = doc.renderPage(page, TileGrid.previewScale(size.width, size.height, targetPx))
        BitmapFactory.decodeByteArray(png, 0, png.size)
    }.getOrNull()

    fun close() {
        app.unregisterComponentCallbacks(this)
        main.removeCallbacks(settleCheck)
        synchronized(this) {
            closed = true
            queue.clear()
            dims.clear()
            cache.clear()
            (this as Object).notifyAll()
        }
    }

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onTrimMemory(level: Int) {
        if (level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW) synchronized(this) { cache.shrink() }
    }

    override fun onConfigurationChanged(newConfig: Configuration) = Unit

    @Suppress("OVERRIDE_DEPRECATION")
    override fun onLowMemory() {
        synchronized(this) { cache.shrink() }
    }

    companion object {
        private const val PREVIEW_PX = 900

        /** How long a page stays on screen before its sharp tiles are rendered. */
        const val SETTLE_MS = 180L
        private const val HIGHLIGHT_ALPHA = 0x8C

        private fun budget(context: Context): Long {
            val am = context.getSystemService(ActivityManager::class.java)
            val info = ActivityManager.MemoryInfo().also { am?.getMemoryInfo(it) }
            return TileGrid.cacheBudget(info.availMem.takeIf { it > 0 } ?: (256L shl 20))
        }
    }
}

/** What goes on a PDF page besides the PDF itself: margin, highlights, search hits, fields. */
class PageLook(
    val paper: Int,
    val marginWidth: Float,
    val marginLine: Int,
    val highlights: List<Highlight>,
    val hits: List<DocRect>,
    val hitColor: Int,
    val fields: List<DocRect>,
    val fieldColor: Int,
    val noteColor: Int,
    /** Pixels per point, for hairlines. */
    val scale: Float,
    /**
     * Filled-in form fields to draw on the page while they are not being edited, so values
     * stay visible after Done (DOC-15). The PDF itself does not have them.
     */
    val formValues: List<FormField> = emptyList(),
) {
    /** Text values, checkmarks and radio dots of [formValues], in black like the form overlay. */
    fun drawFieldValues(canvas: Canvas, p: Paint) {
        if (formValues.isEmpty()) return
        p.color = android.graphics.Color.BLACK // ink-content: page content in black, as the PDF draws it
        for (f in formValues) {
            val r = f.rect
            when (f.kind) {
                FieldKind.Text -> if (f.value.isNotEmpty()) {
                    p.style = Paint.Style.FILL
                    p.textSize = (r.height * 0.62f).coerceIn(4f, 48f)
                    canvas.save()
                    canvas.clipRect(r.x, r.y, r.right, r.bottom)
                    canvas.drawText(f.value, r.x + 2f, r.y + (r.height + p.textSize * 0.7f) / 2f, p)
                    canvas.restore()
                }
                FieldKind.Checkbox -> if (PdfSession.isOn(f)) {
                    p.style = Paint.Style.STROKE
                    p.strokeWidth = minOf(r.width, r.height) * 0.12f
                    val path = android.graphics.Path().apply {
                        moveTo(r.x + r.width * 0.2f, r.y + r.height * 0.55f)
                        lineTo(r.x + r.width * 0.42f, r.y + r.height * 0.78f)
                        lineTo(r.x + r.width * 0.82f, r.y + r.height * 0.25f)
                    }
                    canvas.drawPath(path, p)
                }
                FieldKind.Radio -> if (PdfSession.isOn(f)) {
                    p.style = Paint.Style.FILL
                    canvas.drawCircle(r.x + r.width / 2f, r.y + r.height / 2f, minOf(r.width, r.height) / 4f, p)
                }
            }
        }
        p.style = Paint.Style.FILL
    }

    /** The extra margin (DOC-05): paper with lines, right of the page. */
    fun drawMargin(canvas: Canvas, w: Float, h: Float, p: Paint) {
        if (marginWidth <= 0f) return
        p.style = Paint.Style.FILL
        p.color = paper
        canvas.drawRect(w, 0f, w + marginWidth, h, p)
        p.color = marginLine
        p.strokeWidth = 0.75f
        p.style = Paint.Style.STROKE
        canvas.drawLine(w, 0f, w, h, p)
        var y = MARGIN_TOP
        while (y < h - MARGIN_BOTTOM) {
            canvas.drawLine(w + LINE_INSET, y, w + marginWidth - LINE_INSET, y, p)
            y += LINE_SPACING
        }
        p.style = Paint.Style.FILL
    }

    /** A small square in the right margin of the page marks a highlight with a note (DOC-03). */
    fun drawNoteMark(canvas: Canvas, h: Highlight, pageWidth: Float, p: Paint) {
        val top = h.rects.minOfOrNull { it.y } ?: return
        p.color = noteColor
        // Taps find it with the same numbers (hitTestTap).
        val x = pageWidth - org.inkstead.app.document.NOTE_MARK_SIZE - org.inkstead.app.document.NOTE_MARK_INSET
        val size = org.inkstead.app.document.NOTE_MARK_SIZE
        canvas.drawRoundRect(x, top, x + size, top + size, 2f, 2f, p)
    }

    private companion object {
        const val MARGIN_TOP = 72f
        const val MARGIN_BOTTOM = 36f
        const val LINE_SPACING = 24f
        const val LINE_INSET = 12f
    }
}
