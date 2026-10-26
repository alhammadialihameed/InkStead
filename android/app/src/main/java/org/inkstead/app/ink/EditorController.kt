// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ScheduledFuture
import java.util.concurrent.TimeUnit

/** Tools in the pen tray. */
enum class EditorTool(val pen: PenTool?) {
    Ballpoint(PenTool.Ballpoint),
    Fountain(PenTool.Fountain),
    Pencil(PenTool.Pencil),
    Highlighter(PenTool.Highlighter),
    Eraser(null),
    Lasso(null),
    ;

    companion object {
        fun of(pen: PenTool): EditorTool = entries.first { it.pen == pen }
    }
}

enum class EraserMode { Precise, WholeStroke }

/** Where a new page goes (PAG-07). */
enum class AddPosition { BeforeCurrent, AfterCurrent, AtEnd }

data class Selection(val ids: List<String>, val bounds: InkRect)

/** Short notices the editor shows as a toast. */
enum class EditorMessage { Undone, Redone, NothingToUndo, EraserPrecise, EraserWholeStroke, PageAdded, PageDeleted, Bookmarked, BookmarkRemoved, SaveFailed }

data class EditorState(
    val notebookTitle: String,
    val pages: List<PageSummary>,
    val currentIndex: Int,
    val tool: EditorTool,
    /** The last style of each pen, restored when the pen is picked again (PEN-07). */
    val styles: Map<PenTool, StrokeStyle>,
    /** The pen the tray colors and widths apply to: the current tool, or the last pen used. */
    val lastPen: PenTool,
    val presets: List<PenPreset>,
    val activePresetId: String?,
    val eraserMode: EraserMode,
    val eraserSize: Float,
    val selection: Selection?,
    val canUndo: Boolean,
    val canRedo: Boolean,
    val templates: List<String>,
    /** Bumped for a page each time it is saved, so its thumbnail reloads. */
    val savedVersions: Map<String, Int>,
) {
    val currentPage: PageSummary get() = pages[currentIndex]
    val penStyle: StrokeStyle get() = styles.getValue(lastPen)
}

/**
 * Runs page saves off the main thread, at most one pending save per key. The default waits
 * [delayMs] after the last edit (PEN-01: 500 ms).
 */
interface SaveScheduler {
    fun schedule(key: String, delayMs: Long, task: () -> Unit)
    fun flush()
    fun shutdown()
}

class ExecutorSaveScheduler(
    private val executor: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor { r ->
        Thread(r, "inkstead-save").apply { priority = Thread.MIN_PRIORITY; isDaemon = true }
    },
) : SaveScheduler {
    private val pending = HashMap<String, Pair<ScheduledFuture<*>, () -> Unit>>()

    @Synchronized
    override fun schedule(key: String, delayMs: Long, task: () -> Unit) {
        pending.remove(key)?.first?.cancel(false)
        val future = executor.schedule({
            synchronized(this) { pending.remove(key) }
            task()
        }, delayMs, TimeUnit.MILLISECONDS)
        pending[key] = future to task
    }

    /** Runs every pending save now, still on the save thread. */
    @Synchronized
    override fun flush() {
        val tasks = pending.values.toList()
        pending.clear()
        for ((future, task) in tasks) {
            if (future.cancel(false)) executor.execute(task)
        }
    }

    override fun shutdown() {
        flush()
        executor.shutdown()
    }
}

/**
 * The notebook editor's state and actions, without any Android code. The view feeds it finished
 * strokes, eraser motions and lasso loops; it calls the core, keeps [scene] in step and tells
 * listeners what changed. Call it from the main thread.
 */
class EditorController(
    private val core: InkCore,
    private val library: InkLibraryHandle,
    private val notebook: InkNotebookHandle,
    private val saver: SaveScheduler,
    /** Where save results are reported; the main thread in the app. */
    private val callbackExecutor: Executor,
    private val saveDelayMs: Long = 500,
) {
    val scene = PageScene()

    var state: EditorState
        private set

    private val openPages = HashMap<String, InkPageHandle>()
    private val stateListeners = ArrayList<(EditorState) -> Unit>()
    private val sceneListeners = ArrayList<() -> Unit>()
    var onMessage: (EditorMessage) -> Unit = {}

    /** Called with the page id each time a page comes on screen, for "continue where you left off". */
    var onPageShown: (String) -> Unit = {}

    init {
        val presets = runCatching { library.penPresets() }.getOrDefault(PenDefaults.presets)
        state = EditorState(
            notebookTitle = notebook.title,
            pages = notebook.pages().ifEmpty { listOf(notebook.addPage(0, "lined")) },
            currentIndex = 0,
            tool = EditorTool.Ballpoint,
            styles = PenTool.entries.associateWith { PenDefaults.defaultStyle(it) },
            lastPen = PenTool.Ballpoint,
            presets = presets,
            activePresetId = null,
            eraserMode = EraserMode.Precise,
            eraserSize = PenDefaults.eraserSizes[1],
            selection = null,
            canUndo = false,
            canRedo = false,
            templates = Templates.pickerList(runCatching { core.builtinTemplates() }.getOrDefault(listOf("blank", "lined", "dotted", "grid"))),
            savedVersions = emptyMap(),
        )
        loadPage(0)
    }

    fun addStateListener(l: (EditorState) -> Unit) { stateListeners += l }
    fun removeStateListener(l: (EditorState) -> Unit) { stateListeners -= l }
    fun addSceneListener(l: () -> Unit) { sceneListeners += l }
    fun removeSceneListener(l: () -> Unit) { sceneListeners -= l }

    private fun update(block: (EditorState) -> EditorState) {
        val next = block(state)
        if (next != state) {
            state = next
            stateListeners.toList().forEach { it(next) }
        }
    }

    private fun sceneChanged() = sceneListeners.toList().forEach { it() }

    private val page: InkPageHandle get() = pageHandle(state.currentPage.id)

    private fun pageHandle(id: String): InkPageHandle = openPages.getOrPut(id) { notebook.openPage(id) }

    private fun loadPage(index: Int) {
        val summary = state.pages[index]
        val handle = pageHandle(summary.id)
        // The strokes read below already hold what other devices sent; drop it from the queue so
        // it is not applied a second time.
        runCatching { handle.takeRemoteChange() }
        scene.reset(handle.summary(), handle.strokes())
        update { it.copy(currentIndex = index, selection = null, canUndo = handle.canUndo(), canRedo = handle.canRedo()) }
        sceneChanged()
        onPageShown(summary.id)
    }

    // Tools and pens

    fun selectTool(tool: EditorTool) {
        update {
            it.copy(
                tool = tool,
                lastPen = tool.pen ?: it.lastPen,
                selection = if (tool == EditorTool.Lasso) it.selection else null,
            )
        }
    }

    /** Tapping the active eraser switches between precise and whole stroke (PEN-10). */
    fun toggleEraserMode() {
        val next = if (state.eraserMode == EraserMode.Precise) EraserMode.WholeStroke else EraserMode.Precise
        update { it.copy(eraserMode = next) }
        onMessage(if (next == EraserMode.Precise) EditorMessage.EraserPrecise else EditorMessage.EraserWholeStroke)
    }

    fun setEraserSize(size: Float) = update { it.copy(eraserSize = size) }

    /** Sets the color of the current pen; picks the last pen if the eraser or lasso is active. */
    fun setColor(color: String) {
        val pen = state.lastPen
        update {
            it.copy(
                tool = EditorTool.of(pen),
                styles = it.styles + (pen to it.styles.getValue(pen).copy(color = InkColor.normalize(color))),
                activePresetId = null,
            )
        }
    }

    fun setWidth(width: Float) {
        val pen = state.lastPen
        val range = PenDefaults.widthRange(pen)
        update {
            it.copy(
                styles = it.styles + (pen to it.styles.getValue(pen).copy(width = width.coerceIn(range))),
                activePresetId = null,
            )
        }
    }

    /** Switches the pen type and keeps the color and width of that pen. */
    fun setPenType(pen: PenTool) = update { it.copy(tool = EditorTool.of(pen), lastPen = pen, activePresetId = null) }

    fun applyPreset(preset: PenPreset) {
        val pen = preset.style.tool
        update {
            it.copy(
                tool = EditorTool.of(pen),
                lastPen = pen,
                styles = it.styles + (pen to preset.style),
                activePresetId = preset.id,
                selection = null,
            )
        }
    }

    /** Saves the current pen as a preset (the plus button in the pen box). */
    fun saveCurrentAsPreset(name: String): PenPreset? {
        if (state.presets.size >= PenDefaults.MAX_PRESETS) return null
        val preset = PenPreset("p-${System.currentTimeMillis().toString(36)}", name, state.penStyle)
        storePresets(state.presets + preset)
        update { it.copy(activePresetId = preset.id) }
        return preset
    }

    fun deletePreset(id: String) {
        storePresets(state.presets.filterNot { it.id == id })
        if (state.activePresetId == id) update { it.copy(activePresetId = null) }
    }

    private fun storePresets(presets: List<PenPreset>) {
        update { it.copy(presets = presets) }
        runCatching { library.setPenPresets(presets) }
    }

    // Ink

    /** The outline of the stroke being written, for the wet layer. */
    fun liveOutline(points: List<InkPoint>): FloatArray =
        if (points.isEmpty()) FloatArray(0) else core.strokeOutline(state.penStyle, points)

    fun commitStroke(points: List<InkPoint>): StrokeView? {
        if (points.isEmpty()) return null
        val view = page.addStroke(state.penStyle, points)
        applyChange(PageChange(added = listOf(view), removed = emptyList()))
        return view
    }

    /** One eraser motion, down to up: one undo step (PEN-10). */
    fun erase(path: List<InkPoint>) {
        if (path.isEmpty()) return
        val radius = state.eraserSize / 2
        val change = when (state.eraserMode) {
            EraserMode.Precise -> page.erasePartial(path, radius)
            EraserMode.WholeStroke -> page.eraseStrokesAt(path, radius)
        }
        applyChange(change)
    }

    /** Selects what the closed loop [polygon] encloses. Returns true when something was picked. */
    fun lasso(polygon: FloatArray): Boolean {
        if (polygon.size < 6) {
            clearSelection()
            return false
        }
        val ids = page.selectLasso(polygon)
        val bounds = scene.boundsOf(ids)
        update { it.copy(selection = if (ids.isEmpty() || bounds == null) null else Selection(ids, bounds)) }
        return state.selection != null
    }

    fun clearSelection() = update { it.copy(selection = null) }

    /** Moves or scales the selection; the whole drag is one undo step. */
    fun transformSelection(m: Affine) {
        val sel = state.selection ?: return
        if (m.isIdentity) return
        val change = page.transform(sel.ids, m)
        applyChange(change)
        val ids = change.added.map { it.id }.ifEmpty { sel.ids }
        val bounds = scene.boundsOf(ids)
        update { it.copy(selection = bounds?.let { b -> Selection(ids, b) }) }
    }

    fun deleteSelection() {
        val sel = state.selection ?: return
        applyChange(page.delete(sel.ids))
    }

    fun undo() {
        // Undo during a lasso selection clears the selection first (PEN-14).
        clearSelection()
        if (!page.canUndo()) {
            onMessage(EditorMessage.NothingToUndo)
            return
        }
        applyChange(page.undo())
        onMessage(EditorMessage.Undone)
    }

    fun redo() {
        clearSelection()
        if (!page.canRedo()) return
        applyChange(page.redo())
        onMessage(EditorMessage.Redone)
    }

    private fun applyChange(change: PageChange) {
        scene.apply(change)
        val handle = page
        update {
            it.copy(
                selection = null,
                canUndo = handle.canUndo(),
                canRedo = handle.canRedo(),
            )
        }
        sceneChanged()
        if (!change.isEmpty) scheduleSave(state.currentPage.id)
    }

    // Pages

    /** Opens the page with [pageId], as when continuing from another device. False when it is gone. */
    fun goToPageId(pageId: String): Boolean {
        val index = state.pages.indexOfFirst { it.id == pageId }
        if (index < 0) return false
        goToPage(index)
        return true
    }

    fun goToPage(index: Int) {
        if (index !in state.pages.indices || index == state.currentIndex) return
        scheduleSave(state.currentPage.id, now = true)
        loadPage(index)
    }

    fun addPage(template: String, position: AddPosition = AddPosition.AfterCurrent) {
        val at = when (position) {
            AddPosition.BeforeCurrent -> state.currentIndex
            AddPosition.AfterCurrent -> state.currentIndex + 1
            AddPosition.AtEnd -> state.pages.size
        }
        val added = notebook.addPage(at, template)
        refreshPages(selectId = added.id)
        onMessage(EditorMessage.PageAdded)
    }

    fun duplicatePage(index: Int) {
        val id = state.pages.getOrNull(index)?.id ?: return
        // The copy is made from the saved file, so write pending strokes first.
        openPages[id]?.let { runCatching { it.save() } }
        val copy = notebook.duplicatePage(id)
        refreshPages(selectId = copy.id)
    }

    fun deletePage(index: Int) {
        val id = state.pages.getOrNull(index)?.id ?: return
        notebook.deletePage(id)
        openPages.remove(id)
        val next = state.pages.getOrNull(index + 1)?.id ?: state.pages.getOrNull(index - 1)?.id
        refreshPages(selectId = next)
        onMessage(EditorMessage.PageDeleted)
    }

    fun movePage(from: Int, to: Int) {
        if (from !in state.pages.indices || to !in state.pages.indices || from == to) return
        val current = state.currentPage.id
        notebook.movePage(from, to)
        refreshPages(selectId = current)
    }

    /** Changes the paper of one page; ink stays where it is (PAG-04). */
    fun setTemplate(index: Int, template: String) {
        val id = state.pages.getOrNull(index)?.id ?: return
        notebook.setTemplate(id, template)
        refreshPages(selectId = state.currentPage.id)
    }

    fun toggleBookmark(index: Int = state.currentIndex) {
        val p = state.pages.getOrNull(index) ?: return
        notebook.setBookmark(p.id, !p.bookmarked)
        refreshPages(selectId = state.currentPage.id)
        onMessage(if (p.bookmarked) EditorMessage.BookmarkRemoved else EditorMessage.Bookmarked)
    }

    private fun refreshPages(selectId: String?) {
        val pages = notebook.pages()
        val index = pages.indexOfFirst { it.id == selectId }.takeIf { it >= 0 }
            ?: state.currentIndex.coerceAtMost(pages.lastIndex)
        val pageChanged = pages[index].id != state.currentPage.id
        update { it.copy(pages = pages, currentIndex = index) }
        if (pageChanged) {
            loadPage(index)
        } else {
            scene.updateSummary(pages[index])
            sceneChanged()
        }
    }

    // Other devices

    /**
     * Brings in what other devices changed in this notebook: added, moved or deleted pages, and
     * strokes on the open pages. Local undo history stays; the core keeps it consistent.
     */
    fun remoteChanged() {
        val pages = runCatching { notebook.pages() }.getOrNull()?.takeIf { it.isNotEmpty() } ?: return
        val currentId = state.currentPage.id
        if (pages != state.pages) {
            val index = pages.indexOfFirst { it.id == currentId }
            openPages.keys.retainAll(pages.map { it.id }.toSet())
            if (index < 0) {
                // The page on screen was deleted on another device: show its neighbour.
                val next = state.currentIndex.coerceAtMost(pages.lastIndex)
                update { it.copy(pages = pages, currentIndex = next) }
                loadPage(next)
                return
            }
            update { it.copy(pages = pages, currentIndex = index) }
            scene.updateSummary(pages[index])
        }
        val touched = ArrayList<String>()
        for ((id, handle) in openPages.toList()) {
            val change = runCatching { handle.takeRemoteChange() }.getOrNull() ?: continue
            if (change.isEmpty) continue
            touched += id
            if (id == currentId) {
                scene.apply(change)
                val selection = state.selection?.takeUnless { sel -> sel.ids.any { it in change.removed } }
                update { it.copy(selection = selection, canUndo = handle.canUndo(), canRedo = handle.canRedo()) }
            }
        }
        if (touched.isNotEmpty()) {
            update { st -> st.copy(savedVersions = st.savedVersions + touched.associateWith { (st.savedVersions[it] ?: 0) + 1 }) }
        }
        sceneChanged()
    }

    /** Reloads the pen box after another device changed the presets (SYN-10). */
    fun presetsChanged() {
        val presets = runCatching { library.penPresets() }.getOrNull() ?: return
        update { it.copy(presets = presets, activePresetId = it.activePresetId?.takeIf { id -> presets.any { p -> p.id == id } }) }
    }

    fun pageSvg(pageId: String): String = runCatching { notebook.pageSvg(pageId) }.getOrDefault("")

    // Saving

    private fun scheduleSave(pageId: String, now: Boolean = false) {
        val handle = openPages[pageId] ?: return
        saver.schedule(pageId, if (now) 0 else saveDelayMs) {
            val ok = runCatching { handle.save() }.isSuccess
            callbackExecutor.execute {
                if (ok) {
                    update { it.copy(savedVersions = it.savedVersions + (pageId to (it.savedVersions[pageId] ?: 0) + 1)) }
                } else {
                    onMessage(EditorMessage.SaveFailed)
                }
            }
        }
    }

    /** Writes every open page now, for example when the app goes to the background. */
    fun saveAll() {
        openPages.keys.forEach { scheduleSave(it, now = true) }
        saver.flush()
    }

    fun close() {
        saveAll()
        stateListeners.clear()
        sceneListeners.clear()
    }
}
