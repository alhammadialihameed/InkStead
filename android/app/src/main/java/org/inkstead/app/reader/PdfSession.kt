// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.reader

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.inkstead.app.document.DocHit
import org.inkstead.app.document.DocRect
import org.inkstead.app.document.DocumentHandle
import org.inkstead.app.document.DocumentNotebook
import org.inkstead.app.document.FieldKind
import org.inkstead.app.document.FormField
import org.inkstead.app.document.Highlight
import org.inkstead.app.document.OutlineEntry
import org.inkstead.app.document.PageText
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorState
import org.inkstead.app.ink.ExecutorSaveScheduler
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
) {
    private val main: Executor = context.mainExecutor
    private val worker = Executors.newSingleThreadExecutor { r -> Thread(r, "inkstead-document").apply { isDaemon = true } }

    val pageCount: Int = notebook.pages().size
    val controller = EditorController(repository.core, repository.library, notebook, ExecutorSaveScheduler(), main)
    val tiles = PdfTiles(context, doc)

    var tool by mutableStateOf(ReaderTool.Ink)
    var outline by mutableStateOf<List<OutlineEntry>>(emptyList())
        private set
    var highlights by mutableStateOf<List<Highlight>>(emptyList())
        private set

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
            currentPage = st.currentIndex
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
        reloadHighlights()
        loadPage(currentPage)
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
        val p = page.coerceIn(0, pageCount - 1)
        if (p == currentPage) return
        controller.goToPage(p)
    }

    private fun changed() {
        lookRevision++
    }

    fun reloadHighlights() = run({ doc.highlights() }) {
        highlights = it
        changed()
    }

    fun addHighlight(page: Int, rects: List<DocRect>, quote: String, color: String, note: String = "", done: (Highlight) -> Unit = {}) =
        run({ doc.addHighlight(page, rects, null, quote, color, note).also { doc.save() } }) { h ->
            highlights = highlights + h
            changed()
            done(h)
        }

    fun updateHighlight(h: Highlight, color: String, note: String) = run({ doc.updateHighlight(h.id, color, note) }) {
        highlights = highlights.map { if (it.id == h.id) it.copy(color = color, note = note) else it }
        changed()
    }

    fun deleteHighlight(h: Highlight) = run({ doc.deleteHighlight(h.id) }) {
        highlights = highlights.filterNot { it.id == h.id }
        changed()
    }

    fun search(query: String) {
        val q = query.trim()
        if (q.isEmpty()) {
            hits = emptyList()
            activeHit = null
            changed()
            return
        }
        searching = true
        run({ doc.search(q, SEARCH_LIMIT) }, failed = { searching = false }) {
            searching = false
            hits = it
            activeHit = null
            changed()
        }
    }

    fun showHit(hit: DocHit) {
        activeHit = hit
        hit.page?.let(::goToPage)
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

    fun setMargin(pages: Iterable<Int>, fraction: Float) {
        val list = pages.toList()
        run({ notebook.setMargin(list, fraction) }) {
            controller.remoteChanged()
            changed()
        }
    }

    /** Saves ink now and the `.md` on the document thread; for pause and close. */
    fun save() {
        controller.saveAll()
        run({ doc.save() })
    }

    fun close() {
        controller.removeStateListener(stateListener)
        controller.close()
        tiles.close()
        worker.execute { runCatching { doc.close() } }
        worker.shutdown()
    }

    companion object {
        const val SEARCH_LIMIT = 500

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
