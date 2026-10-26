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
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) { pending[key] = task }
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
}
