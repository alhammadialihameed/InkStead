// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.canvas

import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.EditorTool
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.SaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * The lasso with a held finger (lasso T10, held-finger.md): a loop drawn while a finger is held adds
 * what it picks to the selection there was, or takes it away; without a selection to start from,
 * taking away selects nothing.
 */
class LassoHeldFingerTest {
    private object NoSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() {}
        override fun shutdown() {}
    }

    private lateinit var editor: EditorController

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Lasso").id)
        editor = EditorController(core, lib, nb, NoSaver, { it.run() }, canvas = StubCanvas)
        CanvasController(editor).refreshLayers()
    }

    private fun line(y: Float): String {
        editor.selectTool(EditorTool.Ballpoint)
        val points = (0..30).map { i -> InkPoint(100f + i * 5, y, 0.5f, Float.NaN, Float.NaN, i * 8) }
        return editor.commitStroke(points)!!.id
    }

    /** A loop around the band from [y0] to [y1], wider than the lines. */
    private fun loop(y0: Float, y1: Float) = floatArrayOf(80f, y0, 290f, y0, 290f, y1, 80f, y1, 80f, y0)

    @Test
    fun aHeldFingerAddsToTheSelectionOrTakesFromIt() {
        val a = line(600f)
        val b = line(700f)
        val c = line(800f)
        assertTrue(editor.lasso(loop(580f, 620f)))
        assertEquals(listOf(a), editor.state.selection?.ids)
        // A second loop with a finger held adds b; the first pick stays.
        assertTrue(editor.lassoModify(loop(680f, 720f), add = true))
        assertEquals(setOf(a, b), editor.state.selection?.ids?.toSet())
        // Taking away a loop around a leaves b, and c, never picked, stays out.
        editor.lassoModify(loop(580f, 620f), add = false)
        assertEquals(listOf(b), editor.state.selection?.ids)
        assertFalse(editor.state.selection?.ids.orEmpty().contains(c))
    }

    @Test
    fun takingAwayWithNothingSelectedSelectsNothing() {
        line(600f)
        editor.clearSelection()
        assertFalse(editor.lassoModify(loop(580f, 620f), add = false, before = null))
        assertNull(editor.state.selection)
    }
}
