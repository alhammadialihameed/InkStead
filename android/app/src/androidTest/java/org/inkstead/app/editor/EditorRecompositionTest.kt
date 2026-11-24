// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.InkPoint
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Writing must not recompose the editor around the page (#182). A stroke used to restart the whole
 * screen because the screen read the stroke count, and its autosave half a second later did it
 * again because the saved versions were part of the screen's state.
 */
@RunWith(AndroidJUnit4::class)
class EditorRecompositionTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun strokesAndTheirAutosavesRecomposeNeitherTheScreenNorTheTitleBar() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Recompose").id)
        lateinit var controller: EditorController
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, saveDelayMs = 100, canvas = StubCanvas)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        val page = controller.state.currentPage.id

        fun writeAndSave(k: Int) {
            val before = controller.state.savedVersions[page] ?: 0
            compose.runOnUiThread {
                controller.commitStroke((0..30).map { j -> InkPoint(60f + j * 12f, 80f + k * 30f, 0.5f, Float.NaN, Float.NaN, j * 8) })
            }
            compose.waitUntil(5_000) { (controller.state.savedVersions[page] ?: 0) > before }
            compose.waitForIdle()
        }

        // The first stroke turns Undo on, which the title bar has to show.
        writeAndSave(0)
        val screen = EditorCompositions.screen
        val body = EditorCompositions.body
        val titleBar = EditorCompositions.titleBar
        for (k in 1..3) writeAndSave(k)

        assertEquals("the screen recomposed for 3 strokes and their saves", 0, EditorCompositions.screen - screen)
        assertEquals("the editor body recomposed for 3 strokes and their saves", 0, EditorCompositions.body - body)
        assertEquals("the title bar recomposed for 3 strokes and their saves", 0, EditorCompositions.titleBar - titleBar)
    }

    /**
     * Scrolling goes from page to page, and each page change ran the whole editor screen again because the screen read
     * the editor's state as one value (the phone emulator, 24 November 2026). What depends on the page now reads it in
     * its own scope.
     */
    @Test
    fun aPageChangeDoesNotRecomposeTheScreen() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Pages").id)
        lateinit var controller: EditorController
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
            controller.addPage("lined")
            controller.addPage("lined")
            controller.goToPage(0)
        }
        compose.setContent { InksteadTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        val screen = EditorCompositions.screen
        for (i in listOf(1, 2, 1, 0)) {
            compose.runOnUiThread { controller.goToPage(i) }
            compose.waitForIdle()
        }
        assertEquals("the screen recomposed for 4 page changes", 0, EditorCompositions.screen - screen)
    }
}
