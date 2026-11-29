// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.scan

import android.graphics.BitmapFactory
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.mutableStateMapOf
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.core.DocumentBridge
import org.inkstead.app.document.DocHit
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.TextRun
import org.inkstead.app.ink.InkLibraryHandle
import org.inkstead.app.recognize.PictureReaders
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import kotlin.math.roundToInt

/** A recognized word on a page, its box in the file's unit (pt for a PDF), top left origin. */
data class OcrWord(val text: String, val rect: DocRect, val line: Int, val lowConfidence: Boolean)

/** The recognized text of one page (`<file>.ocr.json`). */
data class OcrPageText(val page: Int, val words: List<OcrWord>, val text: String)

/** The core's OCR (DOC-13) for one library, with the platform's picture reader. */
interface OcrApi {
    /** Recognizes [page] of the file at [path] from a [imageWidth] by [imageHeight] grey rendering and stores it. */
    fun ocrPage(path: String, page: Int, unit: String, width: Double, height: Double, imageWidth: Int, imageHeight: Int, gray: ByteArray, langs: List<String>): OcrPageText

    /** Pages still to recognize, [openPage] first; [textLayer] lists the pages with text of their own. */
    fun ocrPlan(path: String, pageCount: Int, openPage: Int, textLayer: List<Int>): List<Int>

    /** Pages done and pages to do in all. */
    fun ocrProgress(path: String, pageCount: Int, textLayer: List<Int>): Pair<Int, Int>

    fun ocrText(path: String, page: Int): OcrPageText?
}

/** Makes [OcrApi] for a library; null when the bindings or the picture reader are missing. */
interface OcrFactory {
    fun forLibrary(library: InkLibraryHandle): OcrApi?
}

/**
 * Finds the OCR: NativeOcr in src/nativeocr (bindings with `ocrPage`) together with a picture
 * reader (ML Kit in the Play build). Without either, scans save without text and nothing offers
 * to recognize it.
 */
object OcrBridge {
    internal const val NATIVE_OCR_CLASS = "org.inkstead.app.scan.NativeOcr"

    private val factory: OcrFactory? by lazy { load() }

    /** True when this build can recognize text in scans. */
    val available: Boolean get() = factory != null && PictureReaders.platform != null

    fun of(library: InkLibraryHandle): OcrApi? = if (PictureReaders.platform == null) null else factory?.forLibrary(library)

    internal fun load(className: String = NATIVE_OCR_CLASS, coreIsNative: Boolean = CoreBridge.core.isNative): OcrFactory? {
        if (!coreIsNative) return null
        return try {
            Class.forName(className).getField("INSTANCE").get(null) as OcrFactory
        } catch (e: ReflectiveOperationException) {
            null
        } catch (e: LinkageError) {
            null
        } catch (e: ClassCastException) {
            null
        }
    }

    /**
     * Settings › PDF and ePub › Recognition languages (owner-kept rows, flow 8): the languages picked there, set from the
     * app's settings; empty means automatic (the app's and the device's languages).
     */
    @Volatile
    var chosen: List<String> = emptyList()

    /** The languages the reader can read text in, for the Settings row. */
    fun known(): List<String> = PictureReaders.platform?.languages().orEmpty().map { it.substringBefore('-') }.distinct()

    /**
     * The languages the reader is asked for: the ones picked in Settings, or else the app's, then the device's, that
     * the reader knows; else its first.
     */
    fun languages(preferred: List<String>): List<String> {
        val known = PictureReaders.platform?.languages().orEmpty()
        val base = known.map { it.substringBefore('-') }.toSet()
        val picked = chosen.ifEmpty { preferred }.filter { it.substringBefore('-') in base }.map { it.substringBefore('-') }.distinct()
        return picked.ifEmpty { known.take(1) }
    }
}

/** OCR words as text runs and hits, so the reader selects and finds them like a text layer. */
object OcrText {
    /**
     * One run per line: the words joined by spaces, a box per character (each word's box split
     * evenly, the gap between words for the space), so selection works by character.
     */
    fun runs(page: OcrPageText): List<TextRun> =
        page.words.groupBy { it.line }.toSortedMap().values.map { line ->
            val text = StringBuilder()
            val rects = ArrayList<DocRect>()
            line.forEachIndexed { i, w ->
                if (i > 0) {
                    val prev = line[i - 1].rect
                    val gapX = prev.right
                    text.append(' ')
                    rects += DocRect(gapX, minOf(prev.y, w.rect.y), (w.rect.x - gapX).coerceAtLeast(0f), maxOf(prev.height, w.rect.height))
                }
                val n = w.text.length.coerceAtLeast(1)
                val cw = w.rect.width / n
                w.text.forEachIndexed { c, ch ->
                    text.append(ch)
                    rects += DocRect(w.rect.x + c * cw, w.rect.y, cw, w.rect.height)
                }
            }
            TextRun(text.toString(), rects)
        }

    /** Every place [query] occurs in the recognized lines, case and accents aside. */
    fun hits(page: OcrPageText, query: String): List<DocHit> {
        val q = fold(query.trim())
        if (q.isEmpty()) return emptyList()
        val out = ArrayList<DocHit>()
        for (run in runs(page)) {
            val text = fold(run.text)
            var at = text.indexOf(q)
            while (at >= 0) {
                val rects = run.rects.subList(at, minOf(run.rects.size, at + q.length))
                DocRect.unionOf(rects)?.let { out += DocHit(page.page, null, listOf(it), run.text) }
                at = text.indexOf(q, at + 1)
            }
        }
        return out
    }

    /** Lower case without accents, keeping the length so positions stay the same. */
    internal fun fold(s: String): String = s.map { c ->
        val base = java.text.Normalizer.normalize(c.toString(), java.text.Normalizer.Form.NFD).firstOrNull() ?: c
        base.lowercaseChar()
    }.joinToString("")
}

/**
 * A PDF as the reader sees it, with the recognized text of pages that have no text of their own:
 * selection, copy and Find in the document then work on scans (Result A3).
 */
class OcrDocument(private val base: DocumentHandle, private val ocr: OcrApi) : DocumentHandle by base {
    private val cache = ConcurrentHashMap<Int, OcrPageText>()

    /** Forgets the cached text of [page] after it was recognized again. */
    fun forget(page: Int) {
        cache.remove(page)
    }

    /** True when [page] has text of its own (a text layer), not from recognition. */
    fun hasOwnText(page: Int): Boolean = runCatching { base.pageText(page).isNotEmpty() }.getOrDefault(false)

    private fun ocrOf(page: Int): OcrPageText? = cache[page] ?: runCatching { ocr.ocrText(base.path, page) }.getOrNull()?.also { cache[page] = it }

    override fun pageText(page: Int): List<TextRun> {
        val own = runCatching { base.pageText(page) }.getOrDefault(emptyList())
        if (own.isNotEmpty()) return own
        return ocrOf(page)?.let(OcrText::runs).orEmpty()
    }

    override fun search(query: String, limit: Int): List<DocHit> {
        // A PDF of pictures may have nothing for the core to search; the recognized text still counts.
        val own = runCatching { base.search(query, limit) }.getOrDefault(emptyList())
        val withText = own.mapNotNull { it.page }.toSet()
        val extra = ArrayList<DocHit>()
        for (p in 0 until base.pageCount()) {
            if (own.size + extra.size >= limit) break
            if (p in withText) continue
            val text = ocrOf(p) ?: continue
            extra += OcrText.hits(text, query)
        }
        return (own + extra).sortedBy { it.page ?: 0 }.take(limit)
    }
}

/**
 * Recognizes the text of scanned PDFs page by page in the background, the open page first, and
 * keeps how far each file is (Result A2). One file at a time; the reader shows the state of its
 * file and can pause it. [listeners] hear about each page that is done.
 */
object ScanOcr {
    /** Progress per library path, read by the reader's bar. */
    val states = mutableStateMapOf<String, OcrState>()

    private val worker = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-ocr").apply { isDaemon = true; priority = Thread.NORM_PRIORITY - 1 } }
    private val main = Handler(Looper.getMainLooper())
    private val paused = ConcurrentHashMap.newKeySet<String>()
    private val queued = ConcurrentHashMap.newKeySet<String>()
    private val listeners = ArrayList<(String, Int) -> Unit>()

    fun addListener(l: (String, Int) -> Unit) { synchronized(listeners) { listeners += l } }
    fun removeListener(l: (String, Int) -> Unit) { synchronized(listeners) { listeners -= l } }

    fun pause(path: String) {
        paused += path
        states[path]?.let { states[path] = it.copy(paused = true) }
    }

    fun resume(path: String) {
        paused -= path
        states[path]?.let { states[path] = it.copy(paused = false) }
    }

    /**
     * Starts recognizing the PDF at [path] unless it is already queued. [onDone] runs on the main
     * thread with the number of pages recognized, or null when it failed.
     */
    fun start(library: InkLibraryHandle, path: String, openPage: Int, langs: List<String>, onDone: (Int?) -> Unit = {}) {
        val api = OcrBridge.of(library) ?: run { onDone(null); return }
        if (!queued.add(path)) return
        paused -= path
        states[path] = OcrState(done = 0, total = states[path]?.total ?: 0, running = true)
        worker.execute {
            val result = runCatching { run(library, api, path, openPage, langs) }
            queued -= path
            main.post {
                val s = states[path]
                if (s != null) states[path] = s.copy(running = false, paused = false)
                onDone(result.getOrNull())
            }
        }
    }

    private fun run(library: InkLibraryHandle, api: OcrApi, path: String, openPage: Int, langs: List<String>): Int {
        val doc = DocumentBridge.documents.openDocument(library, path)
        try {
            val count = doc.pageCount()
            val textLayer = (0 until count).filter { p -> runCatching { doc.pageText(p).isNotEmpty() }.getOrDefault(false) }
            val plan = api.ocrPlan(path, count, openPage, textLayer)
            var (done, total) = api.ocrProgress(path, count, textLayer)
            post(path, OcrState(done, total, running = true))
            // Flow 10 bug: one page that can't be read (a broken picture, a recognizer error) is skipped and counted;
            // the others go on.
            var skipped = 0
            for (page in plan) {
                while (path in paused) Thread.sleep(PAUSE_POLL_MS)
                val read = runCatching {
                    val size = doc.pageSize(page)
                    val scale = (RENDER_LONG_SIDE / maxOf(size.width, size.height)).coerceIn(1f, 4f)
                    val png = doc.renderPage(page, scale)
                    val bitmap = BitmapFactory.decodeByteArray(png, 0, png.size) ?: error("Page ${page + 1} has no picture")
                    try {
                        val gray = ScanImages.grayPixels(bitmap)
                        api.ocrPage(path, page, "pt", size.width.toDouble(), size.height.toDouble(), bitmap.width, bitmap.height, gray, langs)
                    } finally {
                        bitmap.recycle()
                    }
                }
                if (read.isFailure) {
                    android.util.Log.w("ScanOcr", "Page ${page + 1} of a scan could not be read", read.exceptionOrNull())
                    skipped++
                    post(path, OcrState(done, total - skipped, running = done < total - skipped, skipped = skipped))
                    continue
                }
                done++
                post(path, OcrState(done, total - skipped, running = done < total - skipped, skipped = skipped))
                val l = synchronized(listeners) { listeners.toList() }
                main.post { l.forEach { it(path, page) } }
            }
            // Library search finds the words now (flow 5, the Scans tab).
            runCatching { org.inkstead.app.math.SearchMathBridge.search?.search(library)?.refreshSearchSources(path) }
            return plan.size
        } finally {
            runCatching { doc.close() }
        }
    }

    private fun post(path: String, state: OcrState) {
        main.post { states[path] = state.copy(paused = path in paused) }
    }

    /** Pages are rendered about this long for the recognizer (about 250 dpi on a letter page). */
    private const val RENDER_LONG_SIDE = 2800f
    private const val PAUSE_POLL_MS = 250L

    /** The pixel size a page of [widthPt] by [heightPt] is rendered at for recognition. */
    fun renderSize(widthPt: Float, heightPt: Float): Pair<Int, Int> {
        val scale = (RENDER_LONG_SIDE / maxOf(widthPt, heightPt)).coerceIn(1f, 4f)
        return (widthPt * scale).roundToInt() to (heightPt * scale).roundToInt()
    }
}
