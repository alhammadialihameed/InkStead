// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.inkstead.app.editor.FlowDirection
import org.inkstead.app.editor.PageFlows
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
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

    // M4. Pens of PEN-28 and the tape of PEN-22 write like the others.
    Calligraphy(PenTool.Calligraphy),
    SoftPaint(PenTool.SoftPaint),
    Brush(PenTool.Brush),
    Tape(PenTool.Tape),

    /** M12: the watercolor brush (PEN-34). */
    Watercolor(PenTool.Watercolor),

    /** Shape panel and connectors (PEN-19, PAG-21). */
    Shapes(null),

    /** Text boxes: tap to type (PAG-14, PAG-15). */
    Text(null),

    /** Laser pointer, never stored (PEN-23). */
    Laser(null),

    /** Tap lines and shapes to measure them (PEN-21). */
    Measure(null),

    /** Draw a line, then drag to insert or remove space (PEN-25). */
    Space(null),
    ;

    companion object {
        fun of(pen: PenTool): EditorTool = entries.first { it.pen == pen }

        /** The M1 tray: what the PDF reader keeps (M4 leaves documents as they are). */
        val basic: List<EditorTool> = listOf(Ballpoint, Fountain, Pencil, Highlighter, Eraser, Lasso)
    }
}

/** How far a lasso tap reaches, and how small a loop still counts as a tap, in pt. */
private const val LASSO_TAP_PT = 6f

/** A fill keeps this much of the highlighter's color (the format's example, PEN-32). */
private const val FILL_OPACITY = 0.6f

enum class EraserMode { Precise, WholeStroke }

/** Where a new page goes (PAG-07). */
enum class AddPosition { BeforeCurrent, AfterCurrent, AtEnd }

/**
 * The lasso selection on screen: stroke [ids], and with a canvas (M4) also [objects] and how many
 * locked items the lasso left out.
 */
data class Selection(
    val ids: List<String>,
    val bounds: InkRect,
    val objects: List<String> = emptyList(),
    val lockedSkipped: Int = 0,
) {
    val canvas: CanvasSelection get() = CanvasSelection(ids, objects, lockedSkipped)
    val size: Int get() = ids.size + objects.size
}

/** Short notices the editor shows as a toast. */
enum class EditorMessage {
    Undone, Redone, NothingToUndo, EraserPrecise, EraserWholeStroke, PageAdded, PageDeleted, Bookmarked, BookmarkRemoved, SaveFailed,

    /** M4: edits refused on a locked page or layer (PAG-20, PEN-20), and a scribble that erased. */
    PageLocked, LayerLocked, Scribbled,

    /** Live math was turned on, but nothing here can read handwriting (AUD-21 T1). */
    LiveMathNoReader,

    /** A sum ending in "=" was written while live math is off: the one-time "Turn on live math?" (owner, 2026-11-27). */
    LiveMathOffSum,

    /** Live math is on but the reader failed on the page's handwriting; once per page until it is reopened. */
    LiveMathCouldntRead,
}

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
    /** The highlighter panel's "Fill within lines" instead of "Stroke" (PEN-32). */
    val highlighterFill: Boolean = false,
    /** The paper of each page by id (flow 2, Templates A1); white lined A4 when missing. */
    val papers: Map<String, PagePaper> = emptyMap(),
    /** Deleted pages, kept 30 days (PAG-08); the newest first. */
    val deletedPages: List<DeletedPage> = emptyList(),
    /** Headings found in the handwriting (flow 2, Pages A4), read when the pages panel opens. */
    val headings: List<HandwritingHeading> = emptyList(),
    /** The notebook's reading direction, `ltr` or `rtl` (Notebook settings). */
    val direction: String = "ltr",
    /** How the pages follow each other (PAG-09, #199): a notebook setting that syncs. */
    val flowDirection: FlowDirection = FlowDirection.Vertical,
    /**
     * Bumped each time another device's strokes or objects land on the page on screen, for
     * TalkBack's "New content from …" (UI-20).
     */
    val remoteArrivals: Int = 0,
) {
    val currentPage: PageSummary get() = pages[currentIndex]
    val penStyle: StrokeStyle get() = styles.getValue(lastPen)
}

/** What "Recognize this page" is doing on a page (UI-20 item 8). */
sealed interface PageRecognition {
    val pageId: String

    data class Started(override val pageId: String) : PageRecognition

    /** [text] is null when the recognizer found no handwriting on the page. */
    data class Finished(override val pageId: String, val text: String?) : PageRecognition

    /** The recognizer failed: no model for the languages, or an engine error. */
    data class Failed(override val pageId: String) : PageRecognition
}

/**
 * Runs page saves off the main thread, at most one pending save per key. The default waits
 * [delayMs] after the last edit (PEN-01: 500 ms).
 */
interface SaveScheduler {
    fun schedule(key: String, delayMs: Long, task: () -> Unit)
    fun flush()
    fun shutdown()

    /** Runs [task] after every save queued before this call has finished. */
    fun afterFlush(task: () -> Unit) {
        flush()
        task()
    }

    /** The saving code tells each save's result, so it can be told whether anything is still unsaved. */
    fun saved(key: String, ok: Boolean) {}
}

class ExecutorSaveScheduler(
    private val executor: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor { r ->
        Thread(r, "inkstead-save").apply { priority = Thread.MIN_PRIORITY; isDaemon = true }
    },
) : SaveScheduler {
    private val pending = HashMap<String, Pair<ScheduledFuture<*>, () -> Unit>>()
    private var running = 0
    private val failed = HashSet<String>()

    init {
        // Every save thread of the app, wherever it was made (notebooks, notes, PDF ink, ink blocks, inserted pages).
        synchronized(every) { every += this }
    }

    /**
     * A save leaves [pending] and counts as [running] in one step, under this lock, so [unsaved] never sees a gap
     * between the two: not when it starts on its own, and not when [flush] hands it to the save thread.
     */
    @Synchronized
    override fun schedule(key: String, delayMs: Long, task: () -> Unit) {
        pending.remove(key)?.first?.cancel(false)
        lateinit var future: ScheduledFuture<*>
        future = executor.schedule({
            // Waits for this method to return, so [future] is set.
            synchronized(this) {
                if (pending[key]?.first === future) pending.remove(key)
                running++
            }
            finishing(key, task)
        }, delayMs, TimeUnit.MILLISECONDS)
        pending[key] = future to task
    }

    /**
     * Runs [task], already counted as running, and counts it off when it ends. A task that throws marks [key] as
     * failed, so a saver that doesn't report through [saved] still counts as unsaved.
     */
    private fun finishing(key: String, task: () -> Unit) {
        try {
            task()
        } catch (e: Throwable) {
            synchronized(this) { failed.add(key) }
            throw e
        } finally {
            synchronized(this) { running-- }
        }
    }

    /**
     * Runs every pending save now, still on the save thread. A save handed over counts as running at once; one that
     * already started stays in [pending] until it counts itself as running.
     */
    @Synchronized
    override fun flush() {
        for ((key, entry) in pending.toList()) {
            val (future, task) = entry
            if (future.cancel(false)) {
                pending.remove(key)
                running++
                try {
                    executor.execute { finishing(key, task) }
                } catch (_: RejectedExecutionException) {
                    failed.add(key)
                    running--
                }
            }
        }
    }

    @Synchronized
    override fun saved(key: String, ok: Boolean) {
        if (ok) failed.remove(key) else failed.add(key)
    }

    /** True while a save waits or runs, or the last save of any key failed: something may not be on disk. */
    @Synchronized
    fun unsaved(): Boolean = pending.isNotEmpty() || running > 0 || failed.isNotEmpty()

    companion object {
        /** Every save thread made in this process, while it is in use (weak: a closed one goes with its editor). */
        private val every: MutableSet<ExecutorSaveScheduler> = java.util.Collections.newSetFromMap(java.util.WeakHashMap())

        private fun all(): List<ExecutorSaveScheduler> = synchronized(every) { every.toList() }

        /** Runs every waiting save of every save thread now. Doesn't wait for them. */
        fun flushAll() = all().forEach { it.flush() }

        /** True while any save thread of the app has a save waiting or running, or a save that failed. */
        fun anyUnsaved(): Boolean = all().any { it.unsaved() }
    }

    @Synchronized
    override fun afterFlush(task: () -> Unit) {
        flush()
        try {
            executor.execute(task)
        } catch (_: RejectedExecutionException) {
            task()
        }
    }

    @Synchronized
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
    val library: InkLibraryHandle,
    private val notebook: InkNotebookHandle,
    private val saver: SaveScheduler,
    /** Where save results are reported; the main thread in the app. */
    private val callbackExecutor: Executor,
    private val saveDelayMs: Long = 500,
    /**
     * The M4 canvas of the same core, or null for the M1 tools only (the PDF reader). With it,
     * every stroke edit goes through [CanvasPage], so changes carry objects and layers.
     */
    val canvas: CanvasSupport? = null,
    /** Where "Recognize this page" runs the recognizer; a thread of its own in the app. */
    private val background: Executor = Executor { Thread(it, "inkstead-recognize").start() },
    /**
     * The page to open on, such as a restored tab or a search hit; the first page when null or
     * gone. Opening there directly reads one page, not the first page and then this one (#183).
     */
    startPageId: String? = null,
) {
    val scene = PageScene()

    /** Who waits for each page's next save ([savePageNow]), with the token of the save that will answer them. */
    private val saveWaiters = HashMap<String, Pair<Any, List<(Boolean) -> Unit>>>()

    /** The library this notebook lives in, for screens that open more of it (ink blocks). */
    val libraryHandle: InkLibraryHandle get() = library

    /** The notebook's canvas side (layers, outline, export), when there is a canvas. */
    val canvasNotebook: CanvasNotebook? = canvas?.let { runCatching { it.notebook(notebook) }.getOrNull() }

    /** The library's canvas side (links, stickers, planners), when there is a canvas. */
    val canvasLibrary: CanvasLibrary? = canvas?.let { runCatching { it.library(library) }.getOrNull() }

    /** The notebook's path in the library, set by the screen that opened it (links and backlinks). */
    var notebookPath: String = ""

    val notebookId: String get() = notebook.id

    /** The notebook's core handle, for the audio side (M5). */
    val notebookHandle: InkNotebookHandle get() = notebook

    /** The full style for the next stroke; the canvas controller adds line style, nib and fill. */
    var penStyleFor: (StrokeStyle) -> PenStyle = { PenStyle.of(it) }

    /** Scribble, mirror and ruler for the next stroke (M4). */
    var commitOptions: () -> CommitOptions = { CommitOptions() }

    /** Told when an eraser motion removed ink, for the two-finger undo tip (flow 11). */
    var onErased: () -> Unit = {}

    /** Told what each pen-up did, for the ruler length and the scribble notice (M4). */
    var onCommitted: (CommitResult) -> Unit = {}

    /**
     * Gets every finished stroke first and returns true to take it instead of committing it, as
     * a check mark drawn over a checkbox does (LRN-01).
     */
    var consumeStroke: (List<InkPoint>) -> Boolean = { false }

    /** "Erase only" (PEN-11). */
    var eraseFilter: EraseFilter = EraseFilter.None

    /** Lasso rule and what it picks up (PEN-13). */
    var lassoMostly: Boolean = true

    /** The lasso selects with a rectangle from where the pen went down to where it lifts (PEN-13). */
    var lassoRect: Boolean = false

    /** Told how many locked items a loop left out when it took nothing else (PAG-20). */
    var onLockedSkipped: (Int) -> Unit = {}
    var lassoKinds: SelectKinds = SelectKinds.All

    var state: EditorState
        private set

    private val openPages = HashMap<String, InkPageHandle>()
    private val canvasPages = HashMap<String, CanvasPage?>()
    private val stateListeners = ArrayList<(EditorState) -> Unit>()
    private val sceneListeners = ArrayList<() -> Unit>()
    var onMessage: (EditorMessage) -> Unit = {}

    /** Called with the page id each time a page comes on screen, for "continue where you left off". */
    var onPageShown: (String) -> Unit = {}

    /** Also called with the page id each time a page comes on screen: page turns while recording (AUD-01). */
    var onPageTurned: (String) -> Unit = {}

    /** Called just before another page comes on screen, while the one leaving still is (shapes T10). */
    var onLeavingPage: () -> Unit = {}

    init {
        // Text in a font the library keeps shows in that font (UI-27).
        CatalogFonts.keep(runCatching { library.keptFonts() }.getOrDefault(emptyList()))
        val presets = runCatching { library.penPresets() }.getOrDefault(PenDefaults.presets)
        state = EditorState(
            notebookTitle = notebook.title,
            pages = (canvasNotebook?.let { runCatching { it.pages() }.getOrNull() } ?: notebook.pages()).ifEmpty { listOf(notebook.addPage(0, "lined")) },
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
        state = state.copy(
            papers = runCatching { paper.pagePapers() }.getOrDefault(emptyMap()),
            direction = runCatching { paper.direction() }.getOrDefault("ltr"),
            flowDirection = PageFlows.direction(notebook),
            deletedPages = runCatching { notebook.deletedPages() }.getOrDefault(emptyList()),
        )
        loadPage(startPageId?.let { id -> state.pages.indexOfFirst { it.id == id } }?.takeIf { it >= 0 } ?: 0)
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

    /** Paper options, notebook settings and handwriting headings (Paper.kt). */
    val paper: NotebookPaper by lazy { PaperBridge.of(notebook) }

    private fun pageHandle(id: String): InkPageHandle = openPages.getOrPut(id) { notebook.openPage(id) }


    private fun canvasOf(id: String): CanvasPage? {
        val support = canvas ?: return null
        return canvasPages.getOrPut(id) { runCatching { support.page(pageHandle(id)) }.getOrNull() }
    }

    /** The canvas side of the page on screen, or null without a canvas. */
    val canvasPage: CanvasPage? get() = canvasOf(state.currentPage.id)

    /** The M1 handle of the page on screen, for saving and the summary. */
    val pageHandle: InkPageHandle get() = page

    private fun canUndoNow(): Boolean = canvasPage?.canUndo() ?: page.canUndo()
    private fun canRedoNow(): Boolean = canvasPage?.canRedo() ?: page.canRedo()

    private fun readPages(): List<PageSummary> = canvasNotebook?.let { runCatching { it.pages() }.getOrNull() } ?: notebook.pages()

    private fun loadPage(index: Int) {
        val summary = state.pages[index]
        val handle = pageHandle(summary.id)
        val c = canvasOf(summary.id)
        // The strokes read below already hold what other devices sent; drop it from the queue so
        // it is not applied a second time.
        runCatching { c?.takeRemoteChange() ?: handle.takeRemoteChange() }
        scene.reset(summary.takeIf { c != null } ?: handle.summary(), c?.strokes() ?: handle.strokes(), c?.objects().orEmpty())
        update { it.copy(currentIndex = index, selection = null, canUndo = c?.canUndo() ?: handle.canUndo(), canRedo = c?.canRedo() ?: handle.canRedo()) }
        sceneChanged()
        onPageShown(summary.id)
        onPageTurned(summary.id)
        // Null while the constructor runs; set once the live math fields exist (see below).
        liveMathHook?.invoke()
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

    /**
     * Takes the tool, pens and eraser of another controller (an inserted page in the PDF reader
     * writes with the reader's tray, flow 4).
     */
    fun followTools(from: EditorState) = update {
        it.copy(tool = from.tool, styles = from.styles, lastPen = from.lastPen, eraserMode = from.eraserMode, eraserSize = from.eraserSize, activePresetId = from.activePresetId)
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

    /** Hold to reorder in the pen box (flow 2, Pen settings A4). */
    fun movePreset(from: Int, to: Int) {
        val moved = org.inkstead.app.editor.PresetOrder.move(state.presets, from, to)
        if (moved !== state.presets) storePresets(moved)
    }

    /** The saved pen's name, edited in the pen box; a blank name keeps the old one. */
    fun renamePreset(id: String, name: String) {
        val clean = org.inkstead.app.editor.PresetOrder.cleanName(name) ?: return
        if (state.presets.none { it.id == id && it.name != clean }) return
        storePresets(state.presets.map { if (it.id == id) it.copy(name = clean) else it })
    }

    private fun storePresets(presets: List<PenPreset>) {
        update { it.copy(presets = presets) }
        runCatching { library.setPenPresets(presets) }
    }

    // Ink

    /** The outline of the stroke being written, for the wet layer. */
    fun liveOutline(points: List<InkPoint>): FloatArray =
        if (points.isEmpty()) FloatArray(0) else core.strokeOutline(state.penStyle, points)

    /** True when the page on screen takes no edits (PAG-20); tells the user once per try. */
    fun refuseLocked(): Boolean {
        if (!state.currentPage.locked) return false
        onMessage(EditorMessage.PageLocked)
        return true
    }

    /** Commits the pen's stroke; [strokeId] is the id made at pen-down (pencil T3), or null. */
    fun commitStroke(points: List<InkPoint>, strokeId: String? = null): StrokeView? {
        if (points.isEmpty()) return null
        if (refuseLocked()) return null
        if (consumeStroke(points)) return null
        val c = canvasPage
        if (c != null) {
            val result = try {
                c.commit(penStyleFor(state.penStyle), points, commitOptions().copy(strokeId = strokeId))
            } catch (e: IllegalStateException) {
                // The active layer is locked or hidden (PEN-20): the stroke is not kept.
                onMessage(EditorMessage.LayerLocked)
                return null
            }
            applyChange(result.change)
            if (result.kind == "scribble") onMessage(EditorMessage.Scribbled)
            onCommitted(result)
            return result.change.added.firstOrNull()
        }
        val view = page.addStroke(state.penStyle, points)
        applyChange(PageChange(added = listOf(view), removed = emptyList()))
        return view
    }

    /** One eraser motion, down to up: one undo step (PEN-10). */
    fun erase(path: List<InkPoint>) {
        if (path.isEmpty()) return
        if (refuseLocked()) return
        val radius = state.eraserSize / 2
        val c = canvasPage
        val change = when {
            c != null && state.eraserMode == EraserMode.Precise -> c.erasePartialFiltered(path, radius, eraseFilter)
            c != null -> c.eraseStrokesFiltered(path, radius, eraseFilter)
            state.eraserMode == EraserMode.Precise -> page.erasePartial(path, radius)
            else -> page.eraseStrokesAt(path, radius)
        }
        applyChange(change)
        if (change.removed.isNotEmpty() || change.removedObjects.isNotEmpty()) onErased()
    }

    /** Selects what the closed loop [polygon] encloses. Returns true when something was picked. */
    fun lasso(polygon: FloatArray): Boolean {
        val c = canvasPage
        if (c != null && polygon.size >= 2 && isTap(polygon)) {
            // A lasso tap selects the item under the pen, the topmost object first (PAG-19).
            val hit = runCatching { c.hit(polygon[0], polygon[1], LASSO_TAP_PT) }.getOrNull()
            if (hit != null && !hit.isEmpty) {
                val one = if (hit.objects.isNotEmpty()) CanvasSelection(emptyList(), listOf(hit.objects.last())) else CanvasSelection(listOf(hit.strokes.last()), emptyList())
                return select(one)
            }
        }
        if (polygon.size < 6) {
            clearSelection()
            return false
        }
        if (c != null) {
            val box = if (lassoRect) rectangle(polygon) else null
            val picked = if (box != null) c.selectRect(box, lassoMostly, lassoKinds) else c.select(polygon, lassoMostly, lassoKinds)
            // Locked items are left out; the count tag says so, or this when nothing else was taken.
            if (picked.isEmpty && picked.lockedSkipped > 0) onLockedSkipped(picked.lockedSkipped)
            return select(picked)
        }
        val ids = page.selectLasso(polygon)
        val bounds = scene.boundsOf(ids)
        update { it.copy(selection = if (ids.isEmpty() || bounds == null) null else Selection(ids, bounds)) }
        return state.selection != null
    }

    /** The rectangle lasso's box: from the first point of [polygon] to its last. */
    private fun rectangle(polygon: FloatArray): InkRect {
        val x0 = polygon[0]
        val y0 = polygon[1]
        val x1 = polygon[polygon.size - 2]
        val y1 = polygon[polygon.size - 1]
        return InkRect(minOf(x0, x1), minOf(y0, y1), kotlin.math.abs(x1 - x0), kotlin.math.abs(y1 - y0))
    }

    private fun isTap(polygon: FloatArray): Boolean {
        var minX = Float.MAX_VALUE; var maxX = -Float.MAX_VALUE; var minY = Float.MAX_VALUE; var maxY = -Float.MAX_VALUE
        for (i in 0 until polygon.size / 2) {
            minX = minOf(minX, polygon[2 * i]); maxX = maxOf(maxX, polygon[2 * i])
            minY = minOf(minY, polygon[2 * i + 1]); maxY = maxOf(maxY, polygon[2 * i + 1])
        }
        return maxX - minX <= LASSO_TAP_PT && maxY - minY <= LASSO_TAP_PT
    }

    /** Selects the topmost unlocked object at a point, for a finger long press (PAG-19). */
    fun selectObjectAt(x: Float, y: Float): Boolean {
        // A finger near an object's edge still takes it (flow 2: holding an object opens its menu).
        val o = scene.objects().lastOrNull { !it.locked && it.visualBounds.inset(-HOLD_SLOP_PT).contains(x, y) } ?: return false
        return select(CanvasSelection(emptyList(), listOf(o.id)))
    }

    /** Shows [sel] as the selection (M4: rectangle lasso, taps, "select mirror group"). */
    fun select(sel: CanvasSelection): Boolean {
        val bounds = scene.boundsOf(sel.strokes + sel.objects)
        update {
            it.copy(selection = if (sel.isEmpty || bounds == null) null else Selection(sel.strokes, bounds, sel.objects, sel.lockedSkipped))
        }
        return state.selection != null
    }

    fun clearSelection() = update { it.copy(selection = null) }

    /** Moves or scales the selection; the whole drag is one undo step. */
    fun transformSelection(m: Affine) {
        val sel = state.selection ?: return
        if (m.isIdentity) return
        if (refuseLocked()) return
        val c = canvasPage
        if (c != null) {
            applyChange(c.transformItems(sel.canvas, m))
            reselect(sel)
            return
        }
        val change = page.transform(sel.ids, m)
        applyChange(change)
        val ids = change.added.map { it.id }.ifEmpty { sel.ids }
        val bounds = scene.boundsOf(ids)
        update { it.copy(selection = bounds?.let { b -> Selection(ids, b) }) }
    }

    /** Selects the same items again after an edit moved them (their ids stay). */
    fun reselect(sel: Selection) {
        val strokes = sel.ids.filter { scene[it] != null }
        val objects = sel.objects.filter { scene.objectOf(it) != null }
        val bounds = scene.boundsOf(strokes + objects)
        update { it.copy(selection = bounds?.let { b -> Selection(strokes, b, objects) }) }
    }

    fun deleteSelection() {
        val sel = state.selection ?: return
        if (refuseLocked()) return
        val c = canvasPage
        applyChange(if (c != null) c.delete(sel.ids + sel.objects) else page.delete(sel.ids))
    }

    fun undo() {
        // Undo during a lasso selection clears the selection first (PEN-14).
        clearSelection()
        if (!canUndoNow()) {
            onMessage(EditorMessage.NothingToUndo)
            return
        }
        applyChange(canvasPage?.undo() ?: page.undo())
        onMessage(EditorMessage.Undone)
    }

    fun redo() {
        clearSelection()
        if (!canRedoNow()) return
        applyChange(canvasPage?.redo() ?: page.redo())
        onMessage(EditorMessage.Redone)
    }

    /** Puts a change from the core on screen, refreshes undo and schedules a save. */
    fun applyChange(change: PageChange) {
        scene.apply(change)
        update {
            it.copy(
                selection = null,
                canUndo = canUndoNow(),
                canRedo = canRedoNow(),
            )
        }
        sceneChanged()
        if (!change.isEmpty) {
            scheduleSave(state.currentPage.id)
            fitEndlessPage()
        }
    }

    /** Reads the pages again, for example after a lock, a planner jump or a whiteboard page (M4). */
    fun reloadPages(selectId: String? = state.currentPage.id) = refreshPages(selectId)

    /** Reads the page on screen again from the core (after a layer merge or a move to another page). */
    fun reloadPage() = loadPage(state.currentIndex)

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
        onLeavingPage()
        org.inkstead.app.perf.PerfFrames.begin("go to page")
        scheduleSave(state.currentPage.id, now = true, edited = false)
        trimEndlessPage(state.currentPage.id)
        loadPage(index)
        org.inkstead.app.perf.PerfFrames.endAtNextFrame("go to page")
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

    /** The page Delete page moved to Deleted pages last, for the toast's Undo (PAG-08). */
    var lastDeletedPage: String? = null

    /** The number the last deleted page had, for "Page 48 deleted" (flow 2, `e2_toast`). */
    var lastDeletedPageNumber: Int = 0
        private set

    /** Moves a page to Deleted pages; its ink is saved first, so it comes back as it was. */
    fun deletePage(index: Int) {
        val id = state.pages.getOrNull(index)?.id ?: return
        openPages[id]?.let { runCatching { it.save() } }
        notebook.deletePage(id)
        lastDeletedPage = id
        lastDeletedPageNumber = index + 1
        openPages.remove(id)
        canvasPages.remove(id)
        val next = state.pages.getOrNull(index + 1)?.id ?: state.pages.getOrNull(index - 1)?.id
        refreshPages(selectId = next)
        onMessage(EditorMessage.PageDeleted)
    }

    /** Moves several pages to Deleted pages (the overview's Delete); the caller offers Undo. */
    fun deletePages(ids: List<String>) {
        if (ids.isEmpty()) return
        val current = state.currentPage.id
        for (id in ids.reversed()) {
            openPages[id]?.let { runCatching { it.save() } }
            notebook.deletePage(id)
            openPages.remove(id)
            canvasPages.remove(id)
        }
        val keep = if (current in ids) state.pages.firstOrNull { it.id !in ids }?.id else current
        refreshPages(selectId = keep)
    }

    /** Puts several deleted pages back in their places. */
    fun restorePages(ids: List<String>) {
        for (id in ids) notebook.restorePage(id)
        refreshPages(selectId = ids.firstOrNull())
    }

    /** The notebooks the overview can move pages to: every other one, newest first. */
    fun otherNotebooks(): List<NotebookInfo> =
        runCatching { library.listNotebooks() }.getOrDefault(emptyList())
            .filter { it.id != notebook.id }
            .sortedByDescending { it.modifiedMs }

    /**
     * The overview's Move to (PAG-08): the pages go to the end of [to] and wait in this notebook's
     * Deleted pages. Returns the copies, for [undoMovePages].
     */
    fun movePages(ids: List<String>, to: String): List<String> {
        if (ids.isEmpty()) return emptyList()
        for (id in ids) openPages[id]?.let { runCatching { it.save() } }
        val current = state.currentPage.id
        val copies = library.movePages(notebook.id, ids, to)
        for (id in ids) {
            openPages.remove(id)
            canvasPages.remove(id)
        }
        val keep = if (current in ids) state.pages.firstOrNull { it.id !in ids }?.id else current
        refreshPages(selectId = keep)
        return copies
    }

    fun undoMovePages(ids: List<String>, to: String, copies: List<String>) {
        library.undoMovePages(notebook.id, ids, to, copies)
        refreshPages(selectId = ids.firstOrNull())
    }

    /** Copies several pages, each right after itself (the overview's Duplicate). */
    fun duplicatePages(ids: List<String>) {
        for (id in ids.reversed()) {
            openPages[id]?.let { runCatching { it.save() } }
            notebook.duplicatePage(id)
        }
        refreshPages(selectId = state.currentPage.id)
    }

    /**
     * Turns pages a quarter, clockwise when [quarters] is positive (PAG-28, Rotate left and Rotate
     * right in the overview and the page menu); everything on them turns with them. Returns the pages
     * that turned (whiteboards don't); turning them by `-quarters` undoes it.
     */
    fun rotatePages(ids: List<String>, quarters: Int): List<String> {
        val turnable = state.pages.filter { it.id in ids && !it.isWhiteboard }.map { it.id }
        if (turnable.isEmpty() || Math.floorMod(quarters, 4) == 0) return emptyList()
        for (id in turnable) openPages[id]?.let { runCatching { it.save() } }
        notebook.rotatePages(turnable, quarters)
        refreshPages(selectId = state.currentPage.id)
        return turnable
    }

    /** Bookmarks several pages, or removes their bookmarks (the overview's Bookmark). */
    fun setBookmarks(ids: List<String>, on: Boolean) {
        for (p in state.pages) if (p.id in ids && p.bookmarked != on) notebook.setBookmark(p.id, on)
        refreshPages(selectId = state.currentPage.id)
    }

    /** Puts a deleted page back in its old place and opens it (PAG-08). */
    fun restorePage(id: String) {
        val back = notebook.restorePage(id)
        if (lastDeletedPage == id) lastDeletedPage = null
        refreshPages(selectId = back.id)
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

    // Paper options and notebook settings (flow 2)

    private fun insertAt(position: AddPosition): Int = when (position) {
        AddPosition.BeforeCurrent -> state.currentIndex
        AddPosition.AfterCurrent -> state.currentIndex + 1
        AddPosition.AtEnd -> state.pages.size
    }

    /** The paper a page added at [position] gets: the notebook's paper, or the page before. */
    fun newPagePaper(position: AddPosition = AddPosition.AfterCurrent): PagePaper =
        runCatching { paper.newPagePaper(insertAt(position)) }
            .getOrDefault(PagePaper(template = state.currentPage.template))

    /** Adds a page of [chosen]; with [useForNewPages] it also becomes the paper for new pages. */
    fun addPage(chosen: PagePaper, position: AddPosition = AddPosition.AfterCurrent, useForNewPages: Boolean = false) {
        if (useForNewPages) paper.setPageDefaults(chosen)
        val added = paper.addPage(insertAt(position), chosen)
        refreshPages(selectId = added.id)
        onMessage(EditorMessage.PageAdded)
    }

    /** "Change paper": the template and color of one page; ink stays where it is (PAG-04). */
    fun setPaper(index: Int, template: String, color: String) {
        val id = state.pages.getOrNull(index)?.id ?: return
        paper.setPagePaper(id, template, color)
        bumpSaved(id)
        refreshPages(selectId = state.currentPage.id)
        sceneChanged()
    }

    fun paperOf(pageId: String): PagePaper =
        state.papers[pageId] ?: PagePaper(template = state.pages.firstOrNull { it.id == pageId }?.template ?: "blank")

    fun pageDefaults(): PagePaper? = runCatching { paper.pageDefaults() }.getOrNull()

    fun setPageDefaults(chosen: PagePaper?) = paper.setPageDefaults(chosen)

    val isRightToLeft: Boolean get() = state.direction == "rtl"

    /** Vertical or horizontal page flow for this notebook (#199). */
    fun setFlowDirection(direction: FlowDirection) {
        if (direction == state.flowDirection) return
        PageFlows.setDirection(notebook, direction)
        update { it.copy(flowDirection = PageFlows.direction(notebook)) }
        sceneChanged()
    }

    fun setRightToLeft(rtl: Boolean) {
        if (rtl == isRightToLeft) return
        scheduleSave(state.currentPage.id, now = true, edited = false)
        paper.setDirection(if (rtl) "rtl" else "ltr")
        update { it.copy(direction = paper.direction()) }
        state.pages.forEach { bumpSaved(it.id) }
        sceneChanged()
    }

    private fun bumpSaved(id: String) =
        update { it.copy(savedVersions = it.savedVersions + (id to (it.savedVersions[id] ?: 0) + 1)) }

    /** Reads the headings in the handwriting again (the pages panel opens). */
    fun refreshHeadings() {
        val found = runCatching { paper.handwritingHeadings() }.getOrDefault(emptyList())
        update { it.copy(headings = found) }
    }

    /** The pages panel's groups: the outline's headings, or else the largest handwritten ones. */
    fun groupHeadings(outline: List<Pair<String, String>>): List<Pair<String, String>> =
        outline.ifEmpty { state.headings.filter { it.level == 0 }.map { it.pageId to it.title } }

    /** Grows the open endless page under its ink (after each edit). */
    private fun fitEndlessPage() {
        val id = state.currentPage.id
        if (state.papers[id]?.isEndless != true) return
        val grown = runCatching { paper.fitEndlessPage(id, trim = false) }.getOrNull() ?: return
        replaceSummary(grown)
    }

    /** Trims an endless page back to its ink when it is left. */
    private fun trimEndlessPage(id: String) {
        if (state.papers[id]?.isEndless != true) return
        val trimmed = runCatching { paper.fitEndlessPage(id, trim = true) }.getOrNull() ?: return
        replaceSummary(trimmed)
    }

    private fun replaceSummary(summary: PageSummary) {
        val at = state.pages.indexOfFirst { it.id == summary.id }
        if (at < 0) return
        update { it.copy(pages = it.pages.toMutableList().also { list -> list[at] = it.pages[at].copy(width = summary.width, height = summary.height) }) }
        bumpSaved(summary.id)
        if (summary.id == state.currentPage.id) {
            scene.updateSummary(state.currentPage)
            sceneChanged()
        }
    }

    fun toggleBookmark(index: Int = state.currentIndex) {
        val p = state.pages.getOrNull(index) ?: return
        notebook.setBookmark(p.id, !p.bookmarked)
        refreshPages(selectId = state.currentPage.id)
        onMessage(if (p.bookmarked) EditorMessage.BookmarkRemoved else EditorMessage.Bookmarked)
    }

    private fun refreshPages(selectId: String?) {
        val pages = readPages()
        val index = pages.indexOfFirst { it.id == selectId }.takeIf { it >= 0 }
            ?: state.currentIndex.coerceAtMost(pages.lastIndex)
        val pageChanged = pages[index].id != state.currentPage.id
        if (pageChanged) onLeavingPage()
        val papers = runCatching { paper.pagePapers() }.getOrDefault(state.papers)
        val deleted = runCatching { notebook.deletedPages() }.getOrDefault(state.deletedPages)
        update { it.copy(pages = pages, currentIndex = index, papers = papers, deletedPages = deleted) }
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
        val pages = runCatching { readPages() }.getOrNull()?.takeIf { it.isNotEmpty() } ?: return
        // The page flow may have been changed there too.
        val flow = PageFlows.direction(notebook)
        if (flow != state.flowDirection) {
            update { it.copy(flowDirection = flow) }
            sceneChanged()
        }
        val currentId = state.currentPage.id
        if (pages != state.pages) {
            val index = pages.indexOfFirst { it.id == currentId }
            openPages.keys.retainAll(pages.map { it.id }.toSet())
            canvasPages.keys.retainAll(pages.map { it.id }.toSet())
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
        takeRemoteStrokes()
        sceneChanged()
    }

    /**
     * Brings in strokes and objects other devices added to the open pages, without reading the
     * page list. The editor calls it every second while sync is on, so ink from another device
     * shows even when a change event did not reach this screen.
     */
    fun pollRemote() {
        if (takeRemoteStrokes()) sceneChanged()
    }

    /**
     * Applies the remote changes of the open pages; true when there were any. Strokes from
     * [fromOtherDevice] bump [EditorState.remoteArrivals].
     */
    private fun takeRemoteStrokes(fromOtherDevice: Boolean = true): Boolean {
        val currentId = state.currentPage.id
        val touched = ArrayList<String>()
        for ((id, handle) in openPages.toList()) {
            val c = canvasOf(id)
            val change = runCatching { c?.takeRemoteChange() ?: handle.takeRemoteChange() }.getOrNull() ?: continue
            if (change.isEmpty) continue
            touched += id
            if (id == currentId) {
                scene.apply(change)
                val selection = state.selection?.takeUnless { sel -> sel.ids.any { it in change.removed } || sel.objects.any { it in change.removedObjects } }
                val arrived = fromOtherDevice && (change.added.isNotEmpty() || change.addedObjects.isNotEmpty())
                update {
                    it.copy(
                        selection = selection, canUndo = c?.canUndo() ?: handle.canUndo(), canRedo = c?.canRedo() ?: handle.canRedo(),
                        remoteArrivals = it.remoteArrivals + if (arrived) 1 else 0,
                    )
                }
            }
        }
        if (touched.isNotEmpty()) {
            update { st -> st.copy(savedVersions = st.savedVersions + touched.associateWith { (st.savedVersions[it] ?: 0) + 1 }) }
        }
        return touched.isNotEmpty()
    }

    /** Reloads the pen box after another device changed the presets (SYN-10). */
    fun presetsChanged() {
        val presets = runCatching { library.penPresets() }.getOrNull() ?: return
        update { it.copy(presets = presets, activePresetId = it.activePresetId?.takeIf { id -> presets.any { p -> p.id == id } }) }
    }

    fun pageSvg(pageId: String): String = runCatching { notebook.pageSvg(pageId) }.getOrDefault("")

    // "Recognize this page" (UI-20 item 8)

    private val recognizedTexts = HashMap<String, Pair<Int, String?>>()
    private val recognizing = HashSet<String>()
    private val recognitionListeners = ArrayList<(PageRecognition) -> Unit>()

    fun addRecognitionListener(l: (PageRecognition) -> Unit) { recognitionListeners += l }
    fun removeRecognitionListener(l: (PageRecognition) -> Unit) { recognitionListeners -= l }

    /**
     * The handwriting the core recognized on the page on screen, while it still matches the ink.
     * Read again when the page was saved, not on every stroke.
     */
    fun recognizedText(): String? {
        val id = state.currentPage.id
        val version = state.savedVersions[id] ?: 0
        recognizedTexts[id]?.takeIf { it.first == version }?.let { return it.second }
        val text = runCatching { page.recognizedText() }.getOrNull()
        recognizedTexts[id] = version to text
        return text
    }

    /** True while the page on screen has ink, no current recognized text, and a recognizer to read it. */
    val canRecognizePage: Boolean
        get() = scene.size > 0 && state.currentPage.id !in recognizing &&
            runCatching { page.canRecognize }.getOrDefault(false) && recognizedText().isNullOrBlank()

    /**
     * Recognizes the page on screen now, as background recognition for search would, and stores
     * the result next to it. Listeners hear when it starts and what it found.
     */
    fun recognizePage() {
        if (!canRecognizePage) return
        val id = state.currentPage.id
        val handle = page
        recognizing += id
        recognitionListeners.toList().forEach { it(PageRecognition.Started(id)) }
        background.execute {
            val result = runCatching { handle.recognizePage()?.trim()?.takeIf { it.isNotEmpty() } }
            callbackExecutor.execute {
                recognizing -= id
                val event = result.fold(
                    onSuccess = { text ->
                        recognizedTexts[id] = (state.savedVersions[id] ?: 0) to text
                        PageRecognition.Finished(id, text)
                    },
                    onFailure = { PageRecognition.Failed(id) },
                )
                recognitionListeners.toList().forEach { it(event) }
            }
        }
    }

    // M10: finger modifiers (PEN-31), fill within lines (PEN-32) and live math (AUD-21)

    /** The core's ink tools for this library; the stub without the M10 core. */
    val inkTools: org.inkstead.app.inktools.InkToolsApi by lazy { org.inkstead.app.inktools.InkToolsBridge.of(library) }

    /** The synced finger modifier settings, read when the editor opens and after Settings. */
    var fingerModifiers: org.inkstead.app.inktools.FingerModifiers = org.inkstead.app.inktools.FingerModifiers()
        private set

    /** Gap closing for fills, mm (synced `pen.fillGapMm`). */
    var fillGapMm: Float = 2f
        private set

    fun reloadInkToolSettings() {
        fingerModifiers = runCatching { inkTools.fingerModifiers() }.getOrDefault(org.inkstead.app.inktools.FingerModifiers())
        fillGapMm = runCatching { inkTools.fillGapMm() }.getOrDefault(2f)
    }

    fun setFillGapMm(mm: Float) {
        fillGapMm = mm.coerceIn(0f, 5f)
        runCatching { inkTools.setFillGapMm(fillGapMm) }
    }

    /** "Stroke" or "Fill within lines" in the highlighter panel. */
    fun setHighlighterFill(fill: Boolean) = update { it.copy(highlighterFill = fill) }

    /** The second behavior a held finger gives [tool] now, `nothing` when there is none. */
    fun modifierFor(tool: EditorTool, fingerDrawing: Boolean, readMode: Boolean): String =
        runCatching { inkTools.behaviorFor(fingerModifiers, tool.name.lowercase(), fingerDrawing, readMode) }
            .getOrDefault(org.inkstead.app.inktools.FingerModifiers.NOTHING)

    /** Starts a fill at the pen's first point (pt), looking at [view]; null when the core can't fill. */
    fun beginFill(x: Float, y: Float, view: InkRect): org.inkstead.app.inktools.FillSession? {
        val widthMm = state.styles[PenTool.Highlighter]?.width?.let { it / PenDefaults.PT_PER_MM } ?: 12f
        return runCatching { inkTools.beginFill(page, x, y, view, widthMm.coerceAtLeast(1f), fillGapMm) }.getOrNull()
    }

    /** Keeps a fill under the ink of the active layer, in the highlighter's color. One undo step. */
    fun commitFill(fill: org.inkstead.app.inktools.FillSession): Boolean {
        if (refuseLocked()) return false
        val style = state.styles[PenTool.Highlighter] ?: return false
        val color = style.color.take(7)
        val opacity = (InkColor.toArgb(style.color) ushr 24 and 0xFF) / 255f * FILL_OPACITY
        val ok = runCatching { inkTools.commitFill(page, fill, color, opacity) }.getOrDefault(false)
        if (ok) {
            val id = state.currentPage.id
            val c = canvasOf(id)
            val h = pageHandle(id)
            scene.reset(state.currentPage.takeIf { c != null } ?: h.summary(), c?.strokes() ?: h.strokes(), c?.objects().orEmpty())
            update { it.copy(selection = null, canUndo = canUndoNow(), canRedo = canRedoNow()) }
            sceneChanged()
            scheduleSave(id)
        }
        return ok
    }

    /** An eraser motion with the other mode (the eraser's finger modifier). */
    fun eraseOther(path: List<InkPoint>) {
        val mode = state.eraserMode
        state = state.copy(eraserMode = if (mode == EraserMode.Precise) EraserMode.WholeStroke else EraserMode.Precise)
        try {
            erase(path)
        } finally {
            state = state.copy(eraserMode = mode)
        }
    }

    /** A lasso loop that adds to ([add]) or takes away from the current selection (the lasso's finger modifier). */
    fun lassoModify(polygon: FloatArray, add: Boolean, before: Selection? = state.selection): Boolean {
        lasso(polygon)
        val picked = state.selection
        if (before == null) {
            if (!add) clearSelection()
            return add && picked != null
        }
        val strokes = LinkedHashSet(before.ids)
        val objects = LinkedHashSet(before.objects)
        if (picked != null) {
            if (add) { strokes += picked.ids; objects += picked.objects } else { strokes -= picked.ids.toSet(); objects -= picked.objects.toSet() }
        }
        return select(CanvasSelection(strokes.toList(), objects.toList()))
    }

    private val liveMathListeners = ArrayList<(org.inkstead.app.inktools.LiveMathPage) -> Unit>()
    fun addLiveMathListener(l: (org.inkstead.app.inktools.LiveMathPage) -> Unit) { liveMathListeners += l }
    fun removeLiveMathListener(l: (org.inkstead.app.inktools.LiveMathPage) -> Unit) { liveMathListeners -= l }

    /** The live math of the page on screen; empty while it is off. */
    var liveMath: org.inkstead.app.inktools.LiveMathPage = org.inkstead.app.inktools.LiveMathPage()
        private set
    private var liveMathPage: String? = null
    private var liveMathRun = 0

    /** The page menu's switch for the page on screen. */
    fun liveMathMode(): org.inkstead.app.inktools.LiveMathMode =
        runCatching { inkTools.liveMathMode(notebook, state.currentPage.id) }.getOrDefault(org.inkstead.app.inktools.LiveMathMode.Off)

    fun setLiveMathMode(mode: org.inkstead.app.inktools.LiveMathMode, reportMissingReader: Boolean = true) {
        runCatching { inkTools.setLiveMathMode(notebook, state.currentPage.id, mode) }
        // Turned on with nothing to read the handwriting: say so instead of doing nothing (T1).
        if (reportMissingReader && org.inkstead.app.inktools.liveMathNeedsReader(mode, canReadLiveMath)) onMessage(EditorMessage.LiveMathNoReader)
        refreshLiveMath(recognize = true)
    }

    /** True when live math can read the page on screen: the core's ink tools and a handwriting recognizer. */
    val canReadLiveMath: Boolean
        get() = inkTools.isNative && runCatching { page.canRecognize }.getOrDefault(false)

    /**
     * Reads the live math of the page on screen again, off the main thread: when [recognize] is
     * set and the page has a recognizer, its handwriting is read first (AUD-21: about a second
     * after the pen lifts). Listeners hear the result on the main thread.
     */
    fun refreshLiveMath(recognize: Boolean = false, settings: org.inkstead.app.inktools.LiveMathSettings = liveMathSettings()) {
        val id = state.currentPage.id
        val handle = page
        val run = ++liveMathRun
        // The off tip reads the page's last strokes; taken here, on the main thread.
        val lastStrokes = if (offSumCheck) runCatching { scene.strokes().takeLast(OFF_SUM_STROKES).map { it.id } }.getOrDefault(emptyList()) else emptyList()
        background.execute {
            val on = runCatching { inkTools.liveMathMode(notebook, id) != org.inkstead.app.inktools.LiveMathMode.Off }.getOrDefault(false)
            if (on && recognize && runCatching { handle.canRecognize }.getOrDefault(false)) {
                // The recognizer's model first: a read during its download got nothing (beta "werkt niet").
                org.inkstead.app.recognize.HandwritingModel.ensure()
                val read = runCatching { handle.save(); handle.recognizePage() }
                // "Couldn't read the sum. Write it a bit larger." once per page while it stays open; nothing is guessed.
                if (read.isFailure && couldntReadSaid.add(id)) callbackExecutor.execute { onMessage(EditorMessage.LiveMathCouldntRead) }
            } else if (!on && recognize && offSumCheck) {
                offSumOnPage(handle, lastStrokes)
            }
            val result = runCatching { inkTools.liveMath(handle, settings) }.getOrDefault(org.inkstead.app.inktools.LiveMathPage())
            callbackExecutor.execute {
                if (run != liveMathRun) return@execute
                deliverLiveMath(id, result)
            }
        }
    }

    private fun deliverLiveMath(id: String, result: org.inkstead.app.inktools.LiveMathPage) {
        if (id != state.currentPage.id) return
        // A page turn starts afresh: no "changed" toast for the page that came on screen.
        liveMath = if (liveMathPage == id) result else result.copy(changed = emptyList(), updated = emptyList())
        liveMathPage = id
        liveMathListeners.toList().forEach { it(liveMath) }
    }

    /**
     * Shows [result] as the live math of the page on screen, as if the core had just read it; a
     * reading still under way is dropped. For tests of what the page shows, without a recognizer.
     */
    fun showLiveMath(result: org.inkstead.app.inktools.LiveMathPage) {
        liveMathRun++
        deliverLiveMath(state.currentPage.id, result)
    }

    private var liveMathHook: (() -> Unit)? = null

    /** Pages that said "Couldn't read the sum" since they were opened. */
    private val couldntReadSaid: MutableSet<String> = java.util.Collections.synchronizedSet(HashSet())

    /**
     * Whether a written sum is looked for while live math is off; the editor sets it while the one-time tip may still
     * show (tips on, not seen on this device) and turns it off once it has.
     */
    @Volatile
    var offSumCheck = false

    /**
     * Off tip: the page's last handwriting, read only when the recognizer's model is already here (a tip never starts a
     * download), ends in a sum and "=". On the recognize thread.
     */
    private fun offSumOnPage(handle: InkPageHandle, last: List<String>) {
        if (!org.inkstead.app.recognize.HandwritingModel.ready && org.inkstead.app.recognize.HandwritingReaders.platform?.hasModel(
                org.inkstead.app.recognize.HandwritingReaders.preferredLanguages(),
            ) != true
        ) {
            return
        }
        if (last.isEmpty()) return
        val text = runCatching { handle.readStrokes(last) }.getOrNull() ?: return
        if (looksLikeSum(text)) callbackExecutor.execute {
            if (offSumCheck) onMessage(EditorMessage.LiveMathOffSum)
        }
    }

    init {
        reloadInkToolSettings()
        liveMathHook = { refreshLiveMath(recognize = true) }
    }

    /** AUD-18's decimals, angle unit and separator, as the math sheets keep them. */
    var liveMathSettings: () -> org.inkstead.app.inktools.LiveMathSettings = {
        val m = org.inkstead.app.math.MathPrefs.settings
        org.inkstead.app.inktools.LiveMathSettings(m.decimals, m.degrees, m.separator)
    }

    // Saving

    private fun scheduleSave(pageId: String, now: Boolean = false, edited: Boolean = true) {
        val handle = openPages[pageId] ?: return
        // The page's handwriting is read for search again once writing stops (flow 5).
        if (edited) org.inkstead.app.search.HandwritingQueueEdits.edited(notebook.id, notebookPath)
        // This save answers everyone waiting for this page's next save. A save scheduled later takes them over, so
        // only a save that started after they asked can answer them.
        val token = Any()
        synchronized(saveWaiters) { saveWaiters[pageId] = token to saveWaiters[pageId]?.second.orEmpty() }
        saver.schedule(pageId, if (now) 0 else saveDelayMs) {
            val ok = runCatching { handle.save() }.isSuccess
            saver.saved(pageId, ok)
            callbackExecutor.execute {
                val waiting = synchronized(saveWaiters) {
                    saveWaiters[pageId]?.takeIf { it.first === token }?.also { saveWaiters.remove(pageId) }?.second.orEmpty()
                }
                waiting.forEach { it(ok) }
                if (ok) {
                    update { it.copy(savedVersions = it.savedVersions + (pageId to (it.savedVersions[pageId] ?: 0) + 1)) }
                    // Live math reads the page again once writing stops (AUD-21).
                    if (edited && pageId == state.currentPage.id && (liveMath.on || offSumCheck)) refreshLiveMath(recognize = true)
                } else {
                    onMessage(EditorMessage.SaveFailed)
                }
            }
        }
    }

    /** The notebook's version history (ORG-12), when the core has it; null for a PDF's ink. */
    val versionHistory: org.inkstead.app.history.VersionSource? by lazy {
        org.inkstead.app.history.PageHistoryBridge.forNotebook(notebook)
    }

    /** A page was restored from version history: shows the change, on that page. */
    fun pageRestored(pageId: String?) {
        reloadPages()
        // The restored page is this device's own change: no "New content from …".
        if (takeRemoteStrokes(fromOtherDevice = false)) sceneChanged()
        if (pageId != null && pageId != state.currentPage.id) goToPageId(pageId)
    }

    /** The open handle of page [pageId], for the background queue of search: it reads what is on screen. */
    fun openPageHandle(pageId: String): InkPageHandle? = openPages[pageId]

    /**
     * Saves page [pageId] now and tells [done] whether that save worked, on the callback executor. Only a save that
     * started after this call answers, so it covers every change made before it. False when the page isn't open.
     * [done] is never called when the editor closes first: callers wait with a time limit.
     */
    fun savePageNow(pageId: String, done: (Boolean) -> Unit) {
        if (openPages[pageId] == null) {
            done(false)
            return
        }
        synchronized(saveWaiters) {
            val (token, list) = saveWaiters[pageId] ?: (Any() to emptyList())
            saveWaiters[pageId] = token to (list + done)
        }
        scheduleSave(pageId, now = true)
    }

    /** Writes every open page now, for example when the app goes to the background. */
    fun saveAll() {
        openPages.keys.forEach { scheduleSave(it, now = true, edited = false) }
        saver.flush()
    }

    fun close() {
        saveAll()
        stateListeners.clear()
        sceneListeners.clear()
        recognitionListeners.clear()
    }
}

/** How far beside an object a held finger still selects it, in page points. */
private const val HOLD_SLOP_PT = 8f

/** The last strokes read for the off tip: enough for a short sum such as "12 + 30 =". */
private const val OFF_SUM_STROKES = 12

/** "12 + 30 =", "3.5 × 4=": digits, an operator and a closing "=" on the last line (the off tip). */
internal fun looksLikeSum(text: String): Boolean {
    val line = text.trim().lines().lastOrNull()?.trim().orEmpty()
    if (!line.endsWith("=")) return false
    val body = line.dropLast(1)
    return body.any { it.isDigit() } && body.any { it in "+-−×x*/÷^" } && body.length <= 40
}
