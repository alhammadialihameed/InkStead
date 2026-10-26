// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class StubCoreTest {

    private val style = StrokeStyle(PenTool.Ballpoint, "#1A1A1AFF", 2f)

    private fun line(y: Float, x0: Float = 0f, x1: Float = 100f, n: Int = 21) =
        (0 until n).map { InkPoint(x0 + (x1 - x0) * it / (n - 1), y, 0.5f, Float.NaN, Float.NaN, it * 4) }

    private fun newPage(): Pair<InkNotebookHandle, InkPageHandle> {
        val lib = StubCore().openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Test").id)
        return nb to nb.openPage(nb.pages().first().id)
    }

    @Test
    fun addUndoRedo() {
        val (_, page) = newPage()
        val s = page.addStroke(style, line(50f))
        assertEquals(1, page.strokes().size)
        assertTrue(page.canUndo())
        assertEquals(listOf(s.id), page.undo().removed)
        assertTrue(page.strokes().isEmpty())
        assertEquals(s.id, page.redo().added.single().id)
        assertFalse(page.canRedo())
    }

    @Test
    fun wholeStrokeEraser() {
        val (_, page) = newPage()
        page.addStroke(style, line(50f))
        page.addStroke(style, line(200f))
        val change = page.eraseStrokesAt(listOf(InkPoint(50f, 51f, 0.5f, 0f, 0f, 0)), 3f)
        assertEquals(1, change.removed.size)
        assertEquals(1, page.strokes().size)
        page.undo()
        assertEquals(2, page.strokes().size)
    }

    @Test
    fun preciseEraserSplitsAStroke() {
        val (_, page) = newPage()
        page.addStroke(style, line(50f))
        val change = page.erasePartial(listOf(InkPoint(50f, 40f, 0.5f, 0f, 0f, 0), InkPoint(50f, 60f, 0.5f, 0f, 0f, 8)), 4f)
        assertEquals(1, change.removed.size)
        assertEquals(2, change.added.size)
        // One eraser motion is one undo step.
        page.undo()
        assertEquals(1, page.strokes().size)
    }

    @Test
    fun lassoTransformAndDelete() {
        val (_, page) = newPage()
        val a = page.addStroke(style, line(50f, 10f, 40f))
        page.addStroke(style, line(300f))
        val loop = floatArrayOf(0f, 0f, 60f, 0f, 60f, 100f, 0f, 100f)
        assertEquals(listOf(a.id), page.selectLasso(loop))
        val moved = page.transform(listOf(a.id), Affine.translate(100f, 0f))
        assertEquals(a.id, moved.added.single().id)
        assertEquals(a.bbox.x + 100f, moved.added.single().bbox.x, 1e-3f)
        page.delete(listOf(a.id))
        assertEquals(1, page.strokes().size)
        page.undo(); page.undo()
        assertEquals(a.bbox.x, page.strokes().first { it.id == a.id }.bbox.x, 1e-3f)
    }

    @Test
    fun pageOperations() {
        val (nb, page) = newPage()
        page.addStroke(style, line(50f))
        val first = nb.pages().single()
        assertEquals("lined", first.template)
        val added = nb.addPage(1, "grid")
        assertEquals(1, added.index)
        val copy = nb.duplicatePage(first.id)
        assertEquals(3, nb.pages().size)
        assertEquals(1, nb.openPage(copy.id).strokes().size)
        nb.movePage(0, 2)
        assertEquals(first.id, nb.pages()[2].id)
        nb.setBookmark(added.id, true)
        nb.setTemplate(added.id, "dotted")
        assertTrue(nb.pages().first { it.id == added.id }.bookmarked)
        assertEquals("dotted", nb.pages().first { it.id == added.id }.template)
        nb.pages().forEach { nb.deletePage(it.id) }
        // A notebook always keeps one page.
        assertEquals(1, nb.pages().size)
    }

    @Test
    fun presets() {
        val lib = StubCore().openLibrary("p", null)
        assertEquals(6, lib.penPresets().size)
        lib.setPenPresets(lib.penPresets().take(2))
        assertEquals(2, lib.penPresets().size)
    }
}
