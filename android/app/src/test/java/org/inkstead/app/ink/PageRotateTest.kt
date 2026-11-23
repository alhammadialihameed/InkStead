// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ink

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test

/**
 * Rotating pages on Android (docs/spec/tools/rotate-pages.md): Rotate right turns every selected
 * page (T1), a turned portrait page shows as landscape (T2), a touch on a turned page lands in page
 * coordinates (T3), and turning back undoes it (T4).
 */
class PageRotateTest {

    private class NowSaver : SaveScheduler {
        override fun schedule(key: String, delayMs: Long, task: () -> Unit) = task()
        override fun flush() = Unit
        override fun shutdown() = Unit
    }

    private lateinit var controller: EditorController

    @Before
    fun setUp() {
        val core = StubCore()
        val lib = core.openLibrary("t", null)
        val nb = lib.openNotebook(lib.createNotebook("Physics lab").id)
        controller = EditorController(core, lib, nb, NowSaver(), { it.run() })
    }

    private fun rotation(id: String) = controller.state.pages.first { it.id == id }.rotation

    @Test
    fun rotateRightTurnsEverySelectedPage() {
        controller.addPage("lined")
        val ids = controller.state.pages.take(2).map { it.id }
        controller.rotatePages(listOf(ids[1]), 1)
        val turned = controller.rotatePages(ids, 1)
        assertEquals(ids, turned)
        assertEquals(90, rotation(ids[0]))
        assertEquals("each page turns from its own rotation", 180, rotation(ids[1]))
        assertEquals("a whole turn changes nothing", emptyList<String>(), controller.rotatePages(ids, 4))
    }

    @Test
    fun aTurnedPortraitPageShowsAsLandscape() {
        val a4 = PageTurn(90, 595.28f, 841.89f)
        assertEquals(841.89f, a4.width, 0.001f)
        assertEquals(595.28f, a4.height, 0.001f)
        assertEquals(270, PageTurn(-90, 1f, 1f).rotation)
        assertEquals(0, PageTurn.turned(270, 1))
        val id = controller.state.currentPage.id
        controller.rotatePages(listOf(id), 1)
        val page = controller.state.currentPage
        assertEquals("the page keeps its own size", 595.28f, page.width, 0.01f)
        assertEquals(page.height, page.turn.width, 0.001f)
    }

    @Test
    fun aTouchOnATurnedPageLandsInPageCoordinates() {
        val turn = PageTurn(90, 595.28f, 841.89f)
        val view = ViewTransform(2f, 30f, 40f, turn)
        for ((x, y) in listOf(0f to 0f, 100f to 200f, 595.28f to 841.89f)) {
            val (sx, sy) = view.toScreen(x, y)
            val (px, py) = view.toPage(sx, sy)
            assertEquals(x, px, 0.01f)
            assertEquals(y, py, 0.01f)
        }
        // The page's top left corner shows at the top right of the turned page.
        val (sx, sy) = view.toScreen(0f, 0f)
        assertEquals(30f + 841.89f * 2, sx, 0.01f)
        assertEquals(40f, sy, 0.01f)
        // Zooming keeps the turn.
        assertEquals(turn, view.zoom(1.5f, 0f, 0f, 0.1f, 8f).turn)
        // What is on screen, in page coordinates: the turned outline.
        val visible = view.toPageRect(30f, 40f, 841.89f * 2, 595.28f * 2)
        assertEquals(0f, visible.x, 0.01f)
        assertEquals(595.28f, visible.width, 0.01f)
        assertEquals(841.89f, visible.height, 0.01f)
    }

    @Test
    fun undoTurnsThePagesBack() {
        val id = controller.state.currentPage.id
        val turned = controller.rotatePages(listOf(id), -1)
        assertEquals(270, rotation(id))
        controller.rotatePages(turned, 1)
        assertEquals(0, rotation(id))
        assertTrue(controller.state.pages.all { it.rotation == 0 })
    }
}
