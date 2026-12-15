// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.editor

import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import androidx.activity.ComponentActivity
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createAndroidComposeRule
import androidx.compose.ui.test.longClick
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTouchInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.ink.EditorController
import org.inkstead.app.ink.ExecutorSaveScheduler
import org.inkstead.app.ink.PageSummary
import org.inkstead.app.ink.StubCanvas
import org.inkstead.app.ink.StubCore
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * The note's menus on Android (docs/spec/tools/note-menu.md): every item of the page menu and of More
 * does what it says (T3), Delete page is dimmed on the only page (T5), holding a page shows Lock page
 * and Live math (T2, with the native core), and on a phone the page menu is a bottom sheet that Back
 * closes (T7).
 */
@RunWith(AndroidJUnit4::class)
class NoteMenuTest {

    @get:Rule
    val compose = createAndroidComposeRule<ComponentActivity>()

    private val context get() = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var controller: EditorController
    private var dir: File? = null

    @After
    fun tearDown() {
        dir?.deleteRecursively()
    }

    private fun show() {
        compose.setContent { LumenTestTheme { NotebookEditorScreen(controller, onBack = {}) } }
        compose.waitForIdle()
    }

    private fun openStub() {
        TouchTestSettings.reset(context)
        val core = StubCore()
        val lib = core.openLibrary("test", null)
        val nb = lib.openNotebook(lib.createNotebook("Menus").id)
        compose.runOnUiThread {
            controller = EditorController(core, lib, nb, ExecutorSaveScheduler(), { compose.activity.runOnUiThread(it) }, canvas = StubCanvas)
        }
        show()
    }

    private val isPhone get() = context.resources.configuration.screenWidthDp < 600

    private fun pages(): List<PageSummary> {
        var list = emptyList<PageSummary>()
        compose.runOnUiThread { list = controller.state.pages }
        return list
    }

    private fun exists(tag: String) = compose.onAllNodes(hasTestTag(tag)).fetchSemanticsNodes().isNotEmpty()

    private fun waitFor(tag: String) = compose.waitUntil(5_000) { exists(tag) }

    /** Holds page [index] in the Pages panel; the panel opens first when it is closed. */
    private fun openPageMenu(index: Int = 0) {
        if (!exists("pageThumb-$index")) {
            compose.onNodeWithTag("togglePanel").performClick()
            compose.waitForIdle()
        }
        compose.onNodeWithTag("pageThumb-$index").performTouchInput { longClick() }
        waitFor("pageMenuDelete")
    }

    /** Taps a row of the page menu. */
    private fun pageMenu(tag: String, index: Int = 0) {
        openPageMenu(index)
        compose.onNodeWithTag(tag).performScrollTo().performClick()
        compose.waitForIdle()
    }

    /** The system Back, to the window in front (a menu's popup or a sheet). */
    private fun pressBack() {
        InstrumentationRegistry.getInstrumentation().sendKeyDownUpSync(KeyEvent.KEYCODE_BACK)
        compose.waitForIdle()
    }

    private fun more(tag: String) {
        compose.onNodeWithTag("more").performClick()
        waitFor(tag)
        compose.onNodeWithTag(tag).performScrollTo().performClick()
        compose.waitForIdle()
    }

    /** T5: on the only page Delete page is dimmed in More and in the page menu; with two pages it isn't. */
    @Test
    fun deletePageIsDimmedOnTheOnlyPage() {
        openStub()
        assertEquals(1, pages().size)
        compose.onNodeWithTag("more").performClick()
        waitFor("deletePage")
        compose.onNodeWithTag("deletePage").performScrollTo().assertIsNotEnabled()
        pressBack()
        compose.waitForIdle()
        openPageMenu()
        compose.onNodeWithTag("pageMenuDelete").performScrollTo().assertIsNotEnabled()
        compose.onNodeWithTag("pageMenuDuplicate").performClick()
        compose.waitForIdle()
        assertEquals(2, pages().size)
        openPageMenu()
        compose.onNodeWithTag("pageMenuDelete").performScrollTo().assertIsEnabled()
    }

    /** T3: Duplicate, Bookmark, Lock page and Read mode in the page menu each do what they say. */
    @Test
    fun eachPageMenuItemDoesWhatItSays() {
        openStub()
        pageMenu("pageMenuDuplicate")
        assertEquals("Duplicate made no copy", 2, pages().size)
        pageMenu("pageMenuBookmark")
        assertTrue("Bookmark didn't mark the page", pages()[0].bookmarked)
        pageMenu("pageMenuLock")
        assertTrue("Lock page didn't lock it", pages()[0].locked)
        pageMenu("pageMenuLock")
        assertTrue("Unlock page didn't unlock it", !pages()[0].locked)
        pageMenu("pageMenuRead")
        // Read mode hides the Pages panel, also where it covers the page on a phone (the page showed blank there).
        waitFor("readModePill")
        assertTrue("the page isn't shown in read mode", exists("inkSurface"))
    }

    /** T3: Add page, Bookmark and Read mode in More each do what they say. */
    @Test
    fun eachMoreItemDoesWhatItSays() {
        openStub()
        more("addPage")
        waitFor("templateConfirm")
        compose.onNodeWithTag("templateConfirm").performClick()
        compose.waitForIdle()
        assertEquals("Add page added none", 2, pages().size)
        more("bookmark")
        var current = 0
        compose.runOnUiThread { current = controller.state.currentIndex }
        assertTrue("Bookmark didn't mark the page on screen", pages()[current].bookmarked)
        more("moreReadMode")
        waitFor("readModePill")
        // Read mode keeps the title bar with "Read only" (Ali 2026-11-26, A5); Edit writes again.
        waitFor("readOnlyChip")
        assertTrue("the title bar went in read mode", exists("notebookTitle"))
        compose.onNodeWithTag("readModeEdit").performClick()
        compose.waitUntil(5_000) { !exists("readModePill") }
    }

    /** T2: holding a page shows Lock page and Live math (Live math needs the native core). */
    @Test
    fun holdingAPageShowsLockPageAndLiveMath() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        TouchTestSettings.reset(context)
        val root = File(context.filesDir, "notemenu-test-${System.nanoTime()}").apply { mkdirs() }
        dir = root
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(root, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        val id = repository.createNotebook("Menus").id
        compose.runOnUiThread { controller = repository.openEditor(id) }
        show()
        openPageMenu()
        assertTrue("no Lock page in the page menu", exists("pageMenuLock"))
        assertTrue("no Live math in the page menu", exists("liveMathItem"))
    }

    /** T7: on a phone the page menu is a bottom sheet, and Back closes it. */
    @Test
    fun onAPhoneThePageMenuIsASheetThatBackCloses() {
        assumeTrue("needs a phone-width window", isPhone)
        openStub()
        openPageMenu()
        assertTrue("the page menu is not a sheet", exists("pageMenuSheet"))
        pressBack()
        compose.waitUntil(5_000) { !exists("pageMenuSheet") }
        // Back closed only the sheet: the editor and its Pages panel (over the page on a phone) stay.
        assertTrue("the editor closed with the sheet", exists("notebookEditor"))
        assertTrue("the Pages panel closed with the sheet", exists("pageThumb-0"))
    }
}
