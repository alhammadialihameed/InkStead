// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.Handler
import android.os.Looper
import android.view.ViewTreeObserver
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.audio.AudioBridge
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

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

    private var library: File? = null

    @After
    fun deleteTheLibrary() {
        library?.deleteRecursively()
    }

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

    /**
     * The page draws on a surface of its own, so a scroll has nothing to draw in the window around it.
     * The audio overlay took the page's transform for its long-press menu even with that menu closed,
     * so every step of a scroll laid out and drew the whole window again, on the thread that also draws
     * the page (#1263). The stub core has no audio, so this one needs the native core.
     */
    @Test
    fun aScrollDrawsNothingInTheWindowAroundThePage() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        TouchTestSettings.reset(context)
        assertTrue("needs the native core", CoreBridge.core.isNative)
        val dir = File(context.cacheDir, "page-scroll-${System.nanoTime()}").apply { mkdirs() }
        library = dir
        val main = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, dir.path, null, { null }, { main.post(it) })
        val id = repository.createNotebook("Scroll").id
        lateinit var controller: EditorController
        compose.runOnUiThread {
            controller = repository.openEditor(id)
            // More than one page, so there is something to scroll on a phone too.
            repeat(2) { controller.addPage(controller.state.templates.first()) }
            controller.goToPage(0)
        }
        assertNotNull("this notebook has no audio, so no audio overlay", AudioBridge.support?.notebook(controller.notebookHandle))
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()

        val touches = SurfaceTouches(compose)
        val start = touches.transform()
        var draws = 0
        val count = ViewTreeObserver.OnDrawListener { draws++ }
        val steps = 40
        compose.runOnUiThread { compose.activity.window.decorView.viewTreeObserver.addOnDrawListener(count) }
        for (step in 1..steps) {
            compose.runOnUiThread { touches.surface().showTransform(start.pan(0f, -2f * step)) }
            compose.waitForIdle()
        }

        assertEquals("the page did not scroll", start.offsetY - 2f * steps, touches.transform().offsetY, 0.5f)
        // The page number over the page may still come and go, at most twice a second.
        assertTrue("the window was drawn $draws times for $steps steps of a scroll", draws < steps / 4)
    }
}
