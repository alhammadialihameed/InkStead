// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Scrolling through a notebook goes from page to page (InkSurfaceView calls goToPage as the next
 * page takes over the screen). The editor screen read the editor's state as one value, so each
 * page change composed the whole screen and its body again: the main scroll cost left on a phone
 * (page frames of 38–56 ms on the emulator, 24 November 2026). Only what shows the page may
 * compose again: the title bar and the small scopes that read the page.
 */
@RunWith(AndroidJUnit4::class)
class PageScrollRecompositionTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    @Test
    fun scrollingToOtherPagesComposesNeitherTheScreenNorItsBody() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        context.getSharedPreferences("inkstead", 0).edit().putBoolean("penSeen", true).commit()
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Scroll").id)
        lateinit var controller: EditorController
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, saveDelayMs = 100, canvas = StubCanvas)
            // Four pages to scroll through.
            repeat(3) { controller.addPage(controller.state.templates.first()) }
            controller.goToPage(0)
        }
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
        assertEquals(4, controller.state.pages.size)

        val screen = EditorCompositions.screen
        val body = EditorCompositions.body
        // Down through the notebook and back up, as a scroll does.
        for (i in listOf(1, 2, 3, 2, 1, 0)) {
            compose.runOnUiThread { controller.goToPage(i) }
            compose.waitForIdle()
            assertEquals(i, controller.state.currentIndex)
        }

        assertEquals("the editor screen composed again for 6 page changes", 0, EditorCompositions.screen - screen)
        assertEquals("the editor body composed again for 6 page changes", 0, EditorCompositions.body - body)
    }
}
