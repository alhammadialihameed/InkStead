// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

class EditorControllerTest {

    /** Runs saves only when asked, so tests can check what was scheduled. */
    private class ManualSaver : SaveScheduler {
        val pending = LinkedHashMap<String, () -> Unit>()
        val delays = HashMap<String, Long>()
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) {
            delays[key] = delayMs
            pending[key] = task
        }
        override fun flush() { val t = pending.values.toList(); pending.clear(); t.forEach { it() } }
        override fun shutdown() = flush()
    }

    private lateinit var saver: ManualSaver
    private lateinit var controller: EditorController
    private val messages = ArrayList<EditorMessage>()

    private fun line(y: Float, x0: Float = 0f, x1: Float = 100f) =
        (0..20).map { InkPoint(x0 + (x1 - x0) * it / 20, y, 0.5f, Float.NaN, Float.NaN, it * 4) }

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Biology").id)
        saver = ManualSaver()
        controller = EditorController(core, lib, nb, saver, { it.run() })
        controller.onMessage = { messages += it }
    }

    /** A camera photo is deleted only after its page's save: only a save that started after the call answers. */
    @Test
    fun savePageNowIsAnsweredOnlyByALaterSave() {
        assertNotNull(controller.commitStroke(line(50f)))
        val page = controller.state.currentPage.id
        val earlier = saver.pending.getValue(page)
        assertTrue(saver.delays.getValue(page) > 0L)
        val answers = ArrayList<Boolean>()
        controller.savePageNow(page) { answers += it }
        assertEquals(0L, saver.delays.getValue(page))
        earlier()
        assertTrue(answers.isEmpty())
        saver.flush()
        assertEquals(listOf(true), answers)
        assertNotNull(controller.commitStroke(line(75f)))
        saver.flush()
        assertEquals(listOf(true), answers)
    }

    @Test
    fun savePageNowReportsAFailedWriteToItsCaller() {
        val core = StubCore()
        val library = core.openLibrary("fails", null)
        val notebook = library.openNotebook(library.createNotebook("Failure").id)
        val failingNotebook = object : InkNotebookHandle by notebook {
            override fun openPage(id: String): InkPageHandle {
                val page = notebook.openPage(id)
                return object : InkPageHandle by page {
                    override fun save() {
                        throw java.io.IOException("The page could not be written")
                    }
                }
            }
        }
        val editor = EditorController(core, library, failingNotebook, saver, { it.run() })
        val answers = mutableListOf<Boolean>()
        editor.savePageNow(editor.state.currentPage.id) { answers += it }
        saver.flush()
        assertEquals(listOf(false), answers)
        assertTrue(editor.state.savedVersions.isEmpty())
    }

    @Test
    fun savePageNowOnAPageThatIsNotOpenSaysNo() {
        val answers = ArrayList<Boolean>()
        controller.savePageNow("gone") { answers += it }
        assertEquals(listOf(false), answers)
    }

    @Test
    fun startsOnTheFirstPageWithTheBallpoint() {
        val s = controller.state
        assertEquals("Biology", s.notebookTitle)
        assertEquals(1, s.pages.size)
        assertEquals(EditorTool.Ballpoint, s.tool)
        assertEquals(6, s.presets.size)
        assertEquals(listOf("blank", "lined", "dotted", "grid"), s.templates)
    }

    @Test
    fun strokeUndoRedo() {
        var sceneChanges = 0
        controller.addSceneListener { sceneChanges++ }
        assertNotNull(controller.commitStroke(line(50f)))
        assertEquals(1, controller.scene.size)
        assertTrue(controller.state.canUndo)
        assertTrue(sceneChanges > 0)
        controller.undo()
        assertEquals(0, controller.scene.size)
        assertTrue(controller.state.canRedo)
        controller.redo()
        assertEquals(1, controller.scene.size)
        assertEquals(listOf(EditorMessage.Undone, EditorMessage.Redone), messages)
        controller.undo(); controller.undo()
        assertEquals(EditorMessage.NothingToUndo, messages.last())
    }

    @Test
    fun savesAfterEditsAndReportsTheVersion() {
        controller.commitStroke(line(50f))
        val id = controller.state.currentPage.id
        assertTrue(saver.pending.containsKey(id))
        saver.flush()
        assertEquals(1, controller.state.savedVersions[id])
    }

    @Test
    fun penStylesArePerPen() {
        controller.setColor("#D62828")
        controller.selectTool(EditorTool.Highlighter)
        assertEquals("#FFE14DFF", controller.state.penStyle.color)
        controller.setWidth(1000f)
        assertEquals(PenDefaults.widthRange(PenTool.Highlighter).endInclusive, controller.state.penStyle.width, 1e-3f)
        controller.selectTool(EditorTool.Ballpoint)
        assertEquals("#D62828FF", controller.state.penStyle.color)
        // The eraser keeps the last pen for the color row.
        controller.selectTool(EditorTool.Eraser)
        assertEquals(PenTool.Ballpoint, controller.state.lastPen)
    }

    @Test
    fun presetsApplyAndSave() {
        val mark = controller.state.presets.last()
        controller.applyPreset(mark)
        assertEquals(EditorTool.Highlighter, controller.state.tool)
        assertEquals(mark.id, controller.state.activePresetId)
        val saved = controller.saveCurrentAsPreset("Mine")
        assertNotNull(saved)
        assertEquals(7, controller.state.presets.size)
        controller.deletePreset(saved!!.id)
        assertEquals(6, controller.state.presets.size)
        assertNull(controller.state.activePresetId)
    }

    @Test
    fun eraserModes() {
        controller.commitStroke(line(50f))
        controller.selectTool(EditorTool.Eraser)
        controller.toggleEraserMode()
        assertEquals(EraserMode.WholeStroke, controller.state.eraserMode)
        controller.erase(listOf(InkPoint(50f, 50f, 0.5f, 0f, 0f, 0)))
        assertEquals(0, controller.scene.size)
        controller.undo()
        assertEquals(1, controller.scene.size)
    }

    @Test
    fun lassoMoveIsOneUndoStep() {
        controller.commitStroke(line(50f, 10f, 40f))
        controller.selectTool(EditorTool.Lasso)
        assertTrue(controller.lasso(floatArrayOf(0f, 0f, 60f, 0f, 60f, 100f, 0f, 100f)))
        val before = controller.state.selection!!.bounds
        controller.transformSelection(Affine.translate(0f, 100f))
        val after = controller.state.selection!!.bounds
        assertEquals(before.y + 100f, after.y, 1e-3f)
        controller.undo()
        assertNull(controller.state.selection)
        val back = controller.scene.boundsOf(listOf(controller.scene.renderOrder().single().id))!!
        assertEquals(before.y, back.y, 1e-3f)
        assertFalse(controller.lasso(floatArrayOf(500f, 500f, 510f, 500f, 510f, 510f)))
    }

    @Test
    fun pagesAndBookmarks() {
        controller.commitStroke(line(50f))
        controller.addPage("grid", AddPosition.AfterCurrent)
        assertEquals(2, controller.state.pages.size)
        assertEquals(1, controller.state.currentIndex)
        assertEquals("grid", controller.scene.summary!!.template)
        assertEquals(0, controller.scene.size)
        controller.addPage("blank", AddPosition.BeforeCurrent)
        assertEquals(1, controller.state.currentIndex)
        assertEquals("blank", controller.state.currentPage.template)
        controller.toggleBookmark()
        assertTrue(controller.state.currentPage.bookmarked)
        controller.goToPage(0)
        assertEquals(1, controller.scene.size)
        // Undo history stays with its page.
        assertTrue(controller.state.canUndo)
        controller.movePage(0, 2)
        assertEquals(2, controller.state.currentIndex)
        controller.duplicatePage(2)
        assertEquals(4, controller.state.pages.size)
        assertEquals(1, controller.scene.size)
        controller.setTemplate(controller.state.currentIndex, "dotted")
        assertEquals("dotted", controller.scene.summary!!.template)
        repeat(4) { controller.deletePage(controller.state.currentIndex) }
        assertEquals(1, controller.state.pages.size)
    }

    /** A notebook whose pages report strokes "from another device" that the test queues. */
    private class RemoteNotebook(private val nb: InkNotebookHandle) : InkNotebookHandle by nb {
        val queued = HashMap<String, PageChange>()

        override fun openPage(pageId: String): InkPageHandle {
            val page = nb.openPage(pageId)
            return object : InkPageHandle by page {
                override fun takeRemoteChange(): PageChange = queued.remove(pageId) ?: PageChange.None
            }
        }

        /** What the core does when an update arrives: change the page, then queue the change. */
        fun remoteStroke(pageId: String, points: List<InkPoint>) {
            val view = nb.openPage(pageId).addStroke(StrokeStyle(PenTool.Ballpoint, "#000000", 1f), points)
            queued[pageId] = PageChange(added = listOf(view), removed = emptyList())
        }
    }

    @Test
    fun remoteStrokesAndPagesArrive() {
        val core = StubCore()
        val lib = core.openLibrary("r", null)
        val nb = RemoteNotebook(lib.openNotebook(lib.createNotebook("Shared").id))
        val c = EditorController(core, lib, nb, ManualSaver(), { it.run() })
        val shown = ArrayList<String>()
        c.onPageShown = { shown += it }
        val first = c.state.currentPage.id

        nb.remoteStroke(first, line(40f))
        c.remoteChanged()
        assertEquals(1, c.scene.size)
        assertEquals(1, c.state.savedVersions[first])

        // TalkBack hears "New content from …" once per arrival (UI-20).
        assertEquals(1, c.state.remoteArrivals)

        // Nothing new: nothing changes.
        c.remoteChanged()
        assertEquals(1, c.scene.size)
        assertEquals(1, c.state.remoteArrivals)

        // A page added on the other device shows up, and can be opened by id.
        val added = nb.addPage(1, "grid")
        c.remoteChanged()
        assertEquals(2, c.state.pages.size)
        assertTrue(c.goToPageId(added.id))
        assertEquals(added.id, shown.last())
        assertFalse(c.goToPageId("missing"))
    }

    @Test
    fun aRestoredPageIsNotNewsFromAnotherDevice() {
        val core = StubCore()
        val lib = core.openLibrary("v", null)
        val nb = RemoteNotebook(lib.openNotebook(lib.createNotebook("Shared").id))
        val c = EditorController(core, lib, nb, ManualSaver(), { it.run() })
        val first = c.state.currentPage.id
        // Version history writes the page and the core queues it like any change.
        nb.remoteStroke(first, line(40f))
        c.pageRestored(first)
        assertEquals(1, c.scene.size)
        assertEquals(0, c.state.remoteArrivals)
    }

    @Test
    fun deletedPageOnScreenFallsBackToANeighbour() {
        val core = StubCore()
        val lib = core.openLibrary("d", null)
        val nb = RemoteNotebook(lib.openNotebook(lib.createNotebook("Shared").id))
        nb.addPage(1, "lined")
        val c = EditorController(core, lib, nb, ManualSaver(), { it.run() })
        c.goToPage(1)
        val gone = c.state.currentPage.id
        nb.deletePage(gone)
        c.remoteChanged()
        assertEquals(1, c.state.pages.size)
        assertTrue(c.state.currentPage.id != gone)
    }

    /** A notebook whose pages have a recognizer that answers [answer], or throws when it is null. */
    private class RecognizingNotebook(inner: InkNotebookHandle) : InkNotebookHandle by inner {
        var answer: (() -> String?)? = { "Shopping list\nmilk" }
        var recognized = 0
        private val base = inner

        override fun openPage(pageId: String): InkPageHandle = object : InkPageHandle by base.openPage(pageId) {
            override val canRecognize = true
            override fun recognizePage(): String? {
                recognized++
                return (answer ?: error("no model"))()
            }
        }
    }

    /** Runs background work only when asked, so a test can look while recognition runs. */
    private class ManualBackground : java.util.concurrent.Executor {
        val pending = ArrayList<Runnable>()
        override fun execute(r: Runnable) { pending += r }
        fun run() { val p = pending.toList(); pending.clear(); p.forEach { it.run() } }
    }

    @Test
    fun recognizeThisPageRunsOnceAndKeepsTheText() {
        val core = StubCore()
        val lib = core.openLibrary("rec", null)
        val nb = RecognizingNotebook(lib.openNotebook(lib.createNotebook("Notes").id))
        val background = ManualBackground()
        val c = EditorController(core, lib, nb, ManualSaver(), { it.run() }, background = background)
        val events = ArrayList<PageRecognition>()
        c.addRecognitionListener { events += it }

        // An empty page has nothing to read.
        assertFalse(c.canRecognizePage)
        c.recognizePage()
        assertTrue(events.isEmpty())

        c.commitStroke(line(50f))
        assertTrue(c.canRecognizePage)
        c.recognizePage()
        val page = c.state.currentPage.id
        assertEquals(listOf<PageRecognition>(PageRecognition.Started(page)), events)
        // Not offered twice while it runs.
        assertFalse(c.canRecognizePage)
        c.recognizePage()
        assertEquals(1, background.pending.size)

        background.run()
        assertEquals(PageRecognition.Finished(page, "Shopping list\nmilk"), events.last())
        assertEquals("Shopping list\nmilk", c.recognizedText())
        // Recognized: no longer offered.
        assertFalse(c.canRecognizePage)
        assertEquals(1, nb.recognized)
    }

    @Test
    fun recognizeThisPageSaysWhenItFindsNothingOrFails() {
        val core = StubCore()
        val lib = core.openLibrary("rec2", null)
        val nb = RecognizingNotebook(lib.openNotebook(lib.createNotebook("Notes").id))
        val c = EditorController(core, lib, nb, ManualSaver(), { it.run() }, background = { it.run() })
        val events = ArrayList<PageRecognition>()
        c.addRecognitionListener { events += it }
        c.commitStroke(line(50f))
        val page = c.state.currentPage.id

        nb.answer = { "  " }
        c.recognizePage()
        assertEquals(PageRecognition.Finished(page, null), events.last())
        // Nothing found: it can be tried again.
        assertTrue(c.canRecognizePage)

        nb.answer = null
        c.recognizePage()
        assertEquals(PageRecognition.Failed(page), events.last())
        assertTrue(c.canRecognizePage)
    }

    @Test
    fun recognizeThisPageNeedsARecognizer() {
        // The stub's pages, like the app until the core engine comes (AUD-12), have none.
        controller.commitStroke(line(50f))
        assertFalse(controller.canRecognizePage)
    }

    /** Live math T1: without the core's ink tools there is no reader, so turning it on says so. */
    @Test
    fun turningLiveMathOnWithoutAReaderSaysSo() {
        assertFalse(controller.canReadLiveMath)
        controller.setLiveMathMode(org.inkstead.app.inktools.LiveMathMode.Page)
        assertEquals(listOf(EditorMessage.LiveMathNoReader), messages)
        messages.clear()
        controller.setLiveMathMode(org.inkstead.app.inktools.LiveMathMode.Notebook, reportMissingReader = false)
        assertTrue(messages.isEmpty())
        controller.setLiveMathMode(org.inkstead.app.inktools.LiveMathMode.Off)
        assertTrue(messages.isEmpty())
    }

    /** Records which pages the editor opens. */
    private class Opened(private val inner: InkNotebookHandle) : InkNotebookHandle by inner {
        val pages = ArrayList<String>()
        override fun openPage(pageId: String): InkPageHandle = inner.openPage(pageId).also { pages += pageId }
    }

    @Test
    fun opensOnTheStartPageWithoutReadingTheFirstPage() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Chemistry").id)
        nb.addPage(1, "lined")
        nb.addPage(2, "lined")
        val third = nb.pages()[2].id
        val opened = Opened(nb)
        val c = EditorController(core, lib, opened, ManualSaver(), { it.run() }, startPageId = third)
        assertEquals(2, c.state.currentIndex)
        assertEquals(listOf(third), opened.pages)
    }

    @Test
    fun aStartPageThatIsGoneOpensTheFirstPage() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Physics").id)
        val c = EditorController(core, lib, nb, ManualSaver(), { it.run() }, startPageId = "gone")
        assertEquals(0, c.state.currentIndex)
    }
}
