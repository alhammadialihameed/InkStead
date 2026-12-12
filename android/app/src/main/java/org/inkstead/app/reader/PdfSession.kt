// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.inkstead.app.document.DocBookmark
import org.inkstead.app.document.DocHit
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.DocumentNotebook
import org.inkstead.app.document.FieldKind
import org.inkstead.app.document.FormField
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.HighlightEdits
import org.inkstead.app.document.MarkKinds
import org.inkstead.app.document.OutlineEntry
import org.inkstead.app.document.OwnOutlineEntry
import org.inkstead.app.document.ReaderPages
import org.inkstead.app.document.ReadingPage
import org.inkstead.app.document.PageText
import org.inkstead.app.document.SearchStages
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.library.LibraryItem
import java.util.concurrent.Executor
import java.util.concurrent.Executors

/** What a finger does on the page in the PDF reader. Pens always write in [Ink]. */
enum class ReaderTool { Ink, Select, Excerpt, Form }

/**
 * One open PDF in the reader: the document, the ink controller that works on its pages, the
 * tile renderer and the state the panels show. Calls into the document run on one background
 * thread ([run]) and report back on the main thread. Create on the main thread, [close] when
 * the reader leaves.
 */
class PdfSession(
    context: Context,
    val repository: InkRepository,
    val doc: DocumentHandle,
    /** Made off the main thread: reading every page size of a long PDF takes a moment. */
    val notebook: DocumentNotebook,
    startPage: Int,
    /** The PDF in the library, for the page size cache; null for one that is not a file there. */
    private val cacheItem: LibraryItem? = null,
) {
    private val main: Executor = context.mainExecutor
    private val worker = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-document").apply { isDaemon = true } }

    /** Search has a thread of its own, so a long search does not hold up page text and fields. */
    private val searchExecutor = Executors.newSingleThreadExecutor { r ->
        Thread(r, "inkstead-search").apply { isDaemon = true; priority = Thread.NORM_PRIORITY - 1 }
    }
    private val searchDispatcher = searchExecutor.asCoroutineDispatcher()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var searchJob: Job? = null

    private val appContext = context.applicationContext

    /** Opens the ink page the reader turns to next before it is needed (DocumentNotebook.prefetchPage). */
    private val prefetcher = Executors.newSingleThreadExecutor { r ->
        Thread(r, "inkstead-prefetch").apply { isDaemon = true; priority = Thread.MIN_PRIORITY }
    }

    @Volatile
    private var closed = false

    val pageCount: Int = notebook.pageCount
    val controller = EditorController(repository.core, repository.library, notebook, ExecutorSaveScheduler(), main)
    val tiles = PdfTiles(context, doc, pageCount, notebook::knownSize)

    var tool by mutableStateOf(ReaderTool.Ink)

    /**
     * P1 (Ali, 2026-11-26): a PDF opens for reading: no pen tray until Annotate, a finger never draws, and the stylus
     * still writes. A finger long press on words selects them in either state.
     */
    var reading by mutableStateOf(true)

    /** Where a finger long press on words landed (page pt); [SelectionOverlay] starts its selection there. */
    var selectAt by mutableStateOf<Pair<Float, Float>?>(null)
    var outline by mutableStateOf<List<OutlineEntry>>(emptyList())
        private set
    var highlights by mutableStateOf<List<Highlight>>(emptyList())
        private set

    /** The reader's own headings, in page order. */
    var ownOutline by mutableStateOf<List<OwnOutlineEntry>>(emptyList())
        private set

    /** PDF pages and inserted pages in reading order. */
    var readingOrder by mutableStateOf<List<ReadingPage>>(emptyList())
        private set

    /** The inserted page on screen over the PDF, by its ink page id; null for the PDF. */
    var insertedShown by mutableStateOf<String?>(null)

    /** Fields on the page on screen; [hasForm] once any page with fields was seen. */
    var fields by mutableStateOf<List<FormField>>(emptyList())
        private set
    var hasForm by mutableStateOf(false)
        private set
    var showFields by mutableStateOf(true)

    /** Text of the page on screen; null while it loads. */
    var pageText by mutableStateOf<PageText?>(null)
        private set

    var hits by mutableStateOf<List<DocHit>>(emptyList())
        private set

    /** Bookmarked pages (DOC-04), from the `.md` next to the PDF. */
    var bookmarks by mutableStateOf<List<DocBookmark>>(emptyList())
        private set

    /** The page a jump left from, for "Back to page N"; null when there is nothing to go back to. */
    var returnPage by mutableStateOf<Int?>(null)
    var searching by mutableStateOf(false)
        private set
    var activeHit by mutableStateOf<DocHit?>(null)

    /** Bumped when the look of the page changed (highlights, hits, fields), to redraw it. */
    var lookRevision by mutableIntStateOf(0)
        private set

    /** The editor state, for the tool tray and pen box. */
    var editorState by mutableStateOf(controller.state)
        private set

    /** The page on screen, counted from 0. */
    var currentPage by mutableIntStateOf(controller.state.currentIndex)
        private set

    private val stateListener: (EditorState) -> Unit = { st ->
        editorState = st
        if (st.currentIndex != currentPage) {
            val step = if (st.currentIndex < currentPage) -1 else 1
            currentPage = st.currentIndex
            prefetch(st.currentIndex + step)
            loadPage(st.currentIndex)
            changed()
            // The reading position (DOC-01), so the PDF opens here next time and on other devices.
            val page = st.currentIndex
            run({ doc.setReadingPage(page) })
        }
    }

    init {
        controller.addStateListener(stateListener)
        if (startPage in 0 until pageCount) controller.goToPage(startPage)
        currentPage = controller.state.currentIndex
        editorState = controller.state
        run({ doc.outline() }) { outline = it }
        reloadOwnPages()
        reloadHighlights()
        run({ doc.bookmarks() }) { bookmarks = it }
        loadPage(currentPage)
        prefetch(currentPage + 1)
        if (!notebook.allSizesKnown) readAllSizes()
    }

    /** Opens [page]'s ink ahead of time, off the main thread. */
    private fun prefetch(page: Int) {
        if (page !in 0 until pageCount || closed) return
        runCatching { prefetcher.execute { if (!closed) notebook.prefetchPage(page) } }
    }

    /**
     * Reads every page size in the background after the first page is up, and keeps them for
     * the next time this PDF opens (PageSizeCache).
     */
    private fun readAllSizes() {
        val item = cacheItem
        Thread({
            try {
                Thread.sleep(SIZES_DELAY_MS)
            } catch (e: InterruptedException) {
                return@Thread
            }
            val t = ReaderTrace.now()
            notebook.fillAll { closed }
            val sizes = notebook.sizesInOrder() ?: return@Thread
            ReaderTrace.log("sizes read ms=${ReaderTrace.now() - t}")
            if (item != null) PageSizeCache.write(appContext, item, sizes)
        }, "inkstead-page-sizes").apply {
            isDaemon = true
            priority = Thread.MIN_PRIORITY
            start()
        }
    }

    /** Runs [work] on the document thread and hands its result to [done] on the main thread. */
    fun <T> run(work: () -> T, failed: (Throwable) -> Unit = {}, done: (T) -> Unit = {}) {
        worker.execute {
            val result = runCatching(work)
            main.execute { result.fold(done, failed) }
        }
    }

    /** Loads what belongs to the page on screen: its text and its form fields. */
    fun loadPage(page: Int) {
        pageText = null
        run({ PageText(doc.pageText(page)) }) { if (page == currentPage) pageText = it }
        run({ doc.formFields(page) }) {
            if (page == currentPage) {
                fields = it
                if (it.isNotEmpty()) hasForm = true
                changed()
            }
        }
    }

    fun goToPage(page: Int) {
        // A PDF page leaves the inserted page that was over it.
        insertedShown = null
        val p = page.coerceIn(0, pageCount - 1)
        if (p == currentPage) return
        val t = ReaderTrace.now()
        controller.goToPage(p)
        ReaderTrace.log("goToPage $p main ms=${ReaderTrace.now() - t}")
    }

    /**
     * Goes to [page] from a list, search or the page field and remembers where the reader was,
     * so the "Back to page N" pill can return there.
     */
    fun jumpTo(page: Int) {
        insertedShown = null
        val p = page.coerceIn(0, pageCount - 1)
        if (p == currentPage) return
        // A run of jumps (search hits one after the other) goes back to where it began.
        if (returnPage == null) returnPage = currentPage
        goToPage(p)
    }

    /** Back to where the last jump left from. */
    fun jumpBack() {
        val back = returnPage ?: return
        returnPage = null
        goToPage(back)
    }

    fun isBookmarked(page: Int): Boolean = bookmarks.any { it.page == page }

    /** Bookmarks [page], or removes its bookmark. */
    fun toggleBookmark(page: Int, title: String) {
        val existing = bookmarks.filter { it.page == page }
        if (existing.isNotEmpty()) {
            bookmarks = bookmarks - existing.toSet()
            run({ existing.forEach { doc.removeBookmark(it.id) }; doc.save() })
        } else {
            run({ doc.addBookmark(page, null, title).also { doc.save() } }) { id ->
                bookmarks = bookmarks + DocBookmark(id, page, null, title, System.currentTimeMillis())
            }
        }
    }

    /** The top-level outline entry [page] is in ("4 Oscillations"), or null without an outline. */
    fun chapterOf(page: Int): OutlineEntry? = outline.lastOrNull { it.level == 0 && it.page != null && it.page <= page }

    /** The deepest outline entry [page] is in ("4.2 The simple pendulum"). */
    fun sectionOf(page: Int): OutlineEntry? = outline.lastOrNull { it.page != null && it.page <= page }

    /** Pages of the chapter [page] is in: from its entry to the next top-level one. */
    fun chapterPages(page: Int): IntRange {
        val start = chapterOf(page)?.page ?: return 0 until pageCount
        val next = outline.firstOrNull { it.level == 0 && it.page != null && it.page > start }?.page ?: pageCount
        return start until next
    }

    /** The pages of the section [page] is in, at any level ("This section" in search, `f4_pdf_search`). */
    fun sectionPages(page: Int): IntRange {
        val start = sectionOf(page)?.page ?: return 0 until pageCount
        val next = outline.firstOrNull { it.page != null && it.page > start }?.page ?: pageCount
        return start until next
    }

    private fun changed() {
        lookRevision++
    }

    fun reloadHighlights() = run({ doc.highlights() }) {
        highlights = it
        changed()
    }

    /** Underline or Strikethrough on the selection (flow 4, Mark A1), in its line color. */
    fun addMark(kind: String, page: Int, rects: List<DocRect>, quote: String) =
        run({ doc.addAnnotation(kind, page, rects, null, quote, MarkKinds.colorOf(kind), "").also { doc.save() } }) { h ->
            highlights = highlights + h
            changed()
        }

    /**
     * Mark A2: turns [h] into a highlight, an underline or a strikethrough; a line takes its own
     * color, a highlight the yellow marker. Calls [done] with the mark as stored.
     */
    fun setKind(h: Highlight, kind: String, done: (Highlight) -> Unit = {}) {
        val color = MarkKinds.colorFor(kind, h.color)
        run({
            doc.setHighlightKind(h.id, kind)
            if (color != h.color) HighlightEdits.save(doc, h, color, h.note)
            doc.save()
            h.copy(kind = kind, color = color)
        }) { saved ->
            highlights = highlights.map { if (it.id == h.id) saved else it }
            changed()
            done(saved)
        }
    }

    // "Your outline" (flow 4, Nav A1) and "Insert page after" (Main, Nav A2).

    /** The page strip and page grid entries in reading order. */
    val pageEntries: List<ReaderPages.Entry> get() = ReaderPages.entries(readingOrder, pageCount)

    private fun reloadOwnPages() = run({ doc.ownOutline() to doc.readingOrder() }) { (own, order) ->
        ownOutline = own
        readingOrder = order
    }

    /** Adds the page on screen (or the page an inserted page follows) to your outline. */
    fun addOwnOutline(title: String, done: (Boolean) -> Unit = {}) {
        val page = insertedShown?.let { ReaderPages.after(readingOrder, it) } ?: currentPage
        run({ doc.setOwnOutlineEntry(null, title, 1, page, null).also { doc.save() }; doc.ownOutline() }, failed = { done(false) }) {
            ownOutline = it
            done(true)
        }
    }

    /** Renames [entry] or makes it a (sub)heading. */
    fun updateOwnOutline(entry: OwnOutlineEntry, title: String = entry.title, level: Int = entry.level) =
        run({ doc.setOwnOutlineEntry(entry.id, title, level, entry.page, entry.href).also { doc.save() }; doc.ownOutline() }) { ownOutline = it }

    fun removeOwnOutline(entry: OwnOutlineEntry, done: () -> Unit = {}) =
        run({ doc.removeOwnOutlineEntry(entry.id); doc.save(); doc.ownOutline() }) {
            ownOutline = it
            done()
        }

    /** "Insert page after": a lined page after PDF page [page], shown at once. */
    fun insertPageAfter(page: Int, paper: String = ReaderPages.PAPER, done: (Boolean) -> Unit = {}) =
        run({ val id = doc.insertPageAfter(page, paper); doc.save(); id to doc.readingOrder() }, failed = { done(false) }) { (id, order) ->
            readingOrder = order
            insertedShown = id
            done(true)
        }

    fun deleteInsertedPage(id: String, done: () -> Unit = {}) =
        run({ doc.deleteInsertedPage(id); doc.save(); doc.readingOrder() }) {
            readingOrder = it
            if (insertedShown == id) insertedShown = null
            done()
        }

    fun addHighlight(page: Int, rects: List<DocRect>, quote: String, color: String, note: String = "", done: (Highlight) -> Unit = {}) =
        run({ doc.addHighlight(page, rects, null, quote, color, note).also { doc.save() } }) { h ->
            highlights = highlights + h
            changed()
            done(h)
        }

    /**
     * Saves an edit from the highlight dialog. The highlight is read again first and only the
     * fields the user changed are written, so a note changed on another device is not put back.
     */
    fun updateHighlight(h: Highlight, color: String, note: String) = run({ HighlightEdits.save(doc, h, color, note) }) { saved ->
        highlights = highlights.map { if (it.id == h.id) saved else it }
        changed()
    }

    /** Calls [done] on the main thread with [h] as the document has it now, for the dialog. */
    fun freshHighlight(h: Highlight, done: (Highlight) -> Unit) = run({ HighlightEdits.fresh(doc, h) }, failed = { done(h) }, done = done)

    fun deleteHighlight(h: Highlight) = run({ doc.deleteHighlight(h.id) }) {
        highlights = highlights.filterNot { it.id == h.id }
        changed()
    }

    /**
     * Searches the document off the main thread, on a thread of its own, in stages
     * ([SearchStages]): the first hits show as soon as the core finds them, more follow, and a
     * new query (or an empty one) stops the search that is running (DOC-04).
     */
    fun search(query: String) {
        searchJob?.cancel()
        val q = query.trim()
        hits = emptyList()
        activeHit = null
        if (q.isEmpty()) {
            searching = false
            changed()
            return
        }
        searching = true
        changed()
        val started = ReaderTrace.now()
        searchJob = scope.launch {
            try {
                for (limit in SearchStages.limits(SEARCH_LIMIT)) {
                    val found = withContext(searchDispatcher) {
                        ensureActive()
                        runCatching { doc.search(q, limit) }.getOrDefault(emptyList())
                    }
                    ensureActive()
                    if (found.size > hits.size) {
                        if (hits.isEmpty()) ReaderTrace.log("search q=$q firstHit ms=${ReaderTrace.now() - started}")
                        // Hits come in page order, so a stage's hits begin with the ones shown.
                        hits = found
                        changed()
                    }
                    if (SearchStages.isComplete(limit, found.size, SEARCH_LIMIT)) break
                }
                ReaderTrace.log("search q=$q hits=${hits.size} done ms=${ReaderTrace.now() - started}")
            } finally {
                if (searchJob === coroutineContext[Job]) searching = false
            }
        }
    }

    fun showHit(hit: DocHit) {
        activeHit = hit
        hit.page?.let(::jumpTo)
        changed()
    }

    /** Hit rectangles on [page]: every hit there, so all matches show (DOC-04). */
    fun hitRects(page: Int): List<DocRect> = hits.filter { it.page == page }.flatMap { it.rects }

    /**
     * Sets a field's value. Fields that share a name share a value (DOC-15), and a radio button
     * clears the others in its group.
     */
    fun setField(field: FormField, value: String) {
        fields = fields.map { f ->
            when {
                f.id == field.id -> f.copy(value = value)
                f.name == field.name && f.kind == field.kind -> f.copy(value = value)
                else -> f
            }
        }
        changed()
        run({ doc.setFormValue(field.id, value) })
    }

    fun setMargin(pages: Iterable<Int>, fraction: Float, done: () -> Unit = {}) {
        val list = pages.toList()
        run({ notebook.setMargin(list, fraction) }) {
            controller.remoteChanged()
            changed()
            done()
        }
    }

    /** Version history of the annotations and the ink (ORG-12), when the core has it. */
    val versionHistory: org.inkstead.app.history.VersionSource? by lazy {
        org.inkstead.app.history.PageHistoryBridge.forDocument(doc)
    }

    /** A version was restored: takes the ink and the highlights again. */
    fun versionRestored() {
        controller.pollRemote()
        reloadHighlights()
    }

    /** Saves ink now and the `.md` on the document thread; for pause and close. */
    fun save() {
        controller.saveAll()
        run({ doc.save() })
    }

    fun close() {
        closed = true
        prefetcher.shutdownNow()
        scope.cancel()
        searchExecutor.shutdownNow()
        controller.removeStateListener(stateListener)
        controller.close()
        tiles.close()
        worker.execute { runCatching { doc.close() } }
        worker.shutdown()
    }

    companion object {
        const val SEARCH_LIMIT = 500

        /** Reading all page sizes waits this long, so it does not slow down the first page. */
        private const val SIZES_DELAY_MS = 1500L

        /** True when a checkbox or radio button is on. */
        fun isOn(field: FormField): Boolean = when (field.kind) {
            FieldKind.Checkbox -> field.value.equals("true", true) || field.value.equals("yes", true) ||
                field.value.equals("on", true) || (field.options.firstOrNull()?.let { it == field.value } == true)
            FieldKind.Radio -> field.options.firstOrNull()?.let { it == field.value } == true
            FieldKind.Text -> false
        }

        /** The value that turns a checkbox or radio button on. */
        fun onValue(field: FormField): String = when (field.kind) {
            FieldKind.Radio -> field.options.firstOrNull() ?: "true"
            else -> "true"
        }
    }
}
