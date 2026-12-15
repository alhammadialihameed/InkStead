// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.performScrollToNode
import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.io.File
import org.inkstead.app.core.CoreBridge
import org.inkstead.app.lumen.LumenTestTheme
import org.inkstead.app.editor.InkRepository
import org.inkstead.app.editor.LocalInkRepository
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * New as a FAB on the phone screens that make things (#312, decision P3 A): All notes and its
 * folders, Today and Tasks. The phone layout is composed at any window width, so this runs on
 * the tablet emulator too.
 */
@RunWith(AndroidJUnit4::class)
class PhoneNewFabTest {

    @get:Rule
    val compose = createComposeRule()

    private val version = CoreBridge.Version("9.9.9", isNative = true)

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private lateinit var dir: File

    /** Today and Tasks read the library the app provides, so the test provides one too. */
    @Before
    fun phone() {
        dir = File(context.filesDir, "fab-test-${System.nanoTime()}").apply { mkdirs() }
        val handler = Handler(Looper.getMainLooper())
        val repository = InkRepository(CoreBridge.core, File(dir, "Library").apply { mkdirs() }.path, null, { null }, { handler.post(it) })
        compose.setContent {
            CompositionLocalProvider(LocalInkRepository provides repository) {
                LumenTestTheme { AppFrame(AppLayout.BottomBar) { version } }
            }
        }
        waitForTag("notesHome")
    }

    @After
    fun tearDown() {
        if (::dir.isInitialized) dir.deleteRecursively()
    }

    private fun waitForTag(tag: String) = compose.waitUntil(5_000) {
        compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()
    }

    private fun tab(label: String) =
        compose.onNodeWithTag("tab-$label").performClick()

    @Test
    fun allNotesHasTheFabAndNoPlusInItsToolbar() {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("library")
        // One New: the FAB, not a + in the toolbar as well.
        assertEquals(1, compose.onAllNodesWithTag("newButton").fetchSemanticsNodes().size)
        compose.onNodeWithTag("newButton").performClick()
        waitForTag("newMenu")
        val order = listOf("new-Notebook", "new-Note", "new-Whiteboard", "new-Folder", "new-More")
        order.forEach { compose.onNode(hasTestTag(it) and hasAnyAncestor(hasTestTag("newMenu"))).assertIsDisplayed() }
        // In the iPad's order, top to bottom.
        val tops = order.map { tag ->
            compose.onNode(hasTestTag(tag) and hasAnyAncestor(hasTestTag("newMenu"))).fetchSemanticsNode().boundsInRoot.top
        }
        assertEquals(tops.sorted(), tops)
    }

    @Test
    fun aFolderFromTheFabOpensIt() {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("library")
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Folder").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        // Create opens the new, empty folder (flow 1).
        compose.waitUntil(5_000) { compose.onAllNodesWithText("New in this folder").fetchSemanticsNodes().isNotEmpty() }
        compose.leaveNewFolder("Physics")
    }

    @Test
    fun tasksAddsANewTaskFromTheList() {
        tab("Tasks")
        waitForTag("tasksScreen")
        compose.waitForTag("taskTileToday")
        if (compose.onAllNodesWithTag("taskTileGrid").fetchSemanticsNodes().isNotEmpty()) {
            compose.onNodeWithTag("taskTileAll").performScrollTo().performClick()
        }
        compose.waitForTag("quickTaskText")
        compose.onNodeWithTag("newTask").assertDoesNotExist()
        val name = "Buy graph paper"
        compose.onNodeWithTag("quickTaskText").performScrollTo().performTextInput(name)
        compose.onNodeWithTag("quickTaskAdd").performScrollTo().performClick()
        compose.waitForTag("editTask")
        compose.onNodeWithTag("taskList").performScrollToNode(hasContentDescription(name))
    }

    @Test
    fun todayHasTodaysNoteWriteAndTypeInItsFabMenu() {
        tab("Today")
        waitForTag("todayLumen")
        compose.onNodeWithTag("newButton").performClick()
        waitForTag("newMenu")
        listOf("new-Daily", "new-Write", "new-Type").forEach { compose.onNodeWithTag(it).assertIsDisplayed() }
    }

    /** #313 on the phone: Select all, the count and Done in the bar; the actions where the tabs were. */
    @Test
    fun selectOnThePhoneTakesTheTabBarsPlace() {
        compose.onNodeWithTag("home-allNotes").performClick()
        waitForTag("library")
        // A note, since All notes lists notes (flow 1).
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Note").performClick()
        waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement("Physics")
        compose.onNodeWithTag("nameConfirm").performClick()
        waitForTag("noteBack")
        compose.onNodeWithTag("noteBack").performClick()
        waitForTag("item-Physics")

        compose.onNodeWithTag("selectButton").performClick()
        waitForTag("selectionBar")
        compose.waitUntil(5_000) { compose.onAllNodesWithTag("bottomBar").fetchSemanticsNodes().isEmpty() }
        assertTrue(compose.onAllNodesWithTag("newButton").fetchSemanticsNodes().isEmpty())
        compose.onNodeWithTag("item-Physics").performClick()
        compose.onNodeWithTag("selectCount").assertTextEquals("1 selected")
        // Select all comes first on the phone, Done last.
        val left = compose.onNodeWithTag("selectAll").fetchSemanticsNode().boundsInRoot.left
        val done = compose.onNodeWithTag("selectDone").fetchSemanticsNode().boundsInRoot.left
        assertTrue(left < done)

        compose.onNodeWithTag("selectDone").performClick()
        waitForTag("bottomBar")
        waitForTag("newButton")
    }
}
