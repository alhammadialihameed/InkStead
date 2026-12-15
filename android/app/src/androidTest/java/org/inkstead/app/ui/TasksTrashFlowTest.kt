// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.ui.test.performScrollToNode
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.hasAnyAncestor
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.hasTestTag
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.compose.ui.test.performTextReplacement
import androidx.test.ext.junit.runners.AndroidJUnit4
import org.inkstead.app.R
import org.inkstead.app.core.CoreBridge
import org.junit.After
import org.junit.Assume.assumeTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Phase 4, flows 9 (Tasks) and 13 (Other: Trash), their prototypes' main paths as Apple's testFlow9 and testFlow13
 * walk them, on the phone, the tablet and the foldable. On the native core, in an empty library of its own.
 */
@RunWith(AndroidJUnit4::class)
class TasksTrashFlowTest {
    @get:Rule
    val compose = createComposeRule()

    private lateinit var library: FlowLibrary

    @Before
    fun setUp() {
        assumeTrue("needs the native core", CoreBridge.core.isNative)
        library = FlowLibrary("tasks-trash-flow")
    }

    @After
    fun tearDown() {
        if (::library.isInitialized) library.delete()
    }

    private fun exists(tag: String) = compose.onAllNodesWithTag(tag).fetchSemanticsNodes().isNotEmpty()

    /** Tasks → New task → a name → Add task → the task is listed → its box ticks it off. */
    @Test
    fun flow9NewTaskIsListedAndTicked() {
        compose.startApp(library)
        compose.openPlace("Tasks", text(R.string.tasks))
        compose.waitForTag("tasksScreen")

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
        // The row's box is a checkbox named after the task; ticking it says so.
        val box = hasContentDescription(name) and SemanticsMatcher.keyIsDefined(SemanticsProperties.Role)
        compose.waitUntil(10_000) { compose.onAllNodes(box).fetchSemanticsNodes().isNotEmpty() }
        val open = text(R.string.kb_task_open)
        val done = text(R.string.kb_task_done)
        compose.onNode(box and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, open)).performScrollTo().performClick()
        compose.waitUntil(10_000) {
            compose.onAllNodes(box and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, done)).fetchSemanticsNodes().isNotEmpty() ||
                compose.onAllNodes(box).fetchSemanticsNodes().isEmpty()
        }
    }

    /** A new note → More › Move to trash → Trash lists it → Restore → All notes lists it again. */
    @Test
    fun flow13DeleteThenRestoreFromTrash() {
        val name = "Lab notes"
        compose.startApp(library)
        compose.openAllNotes()
        compose.onNodeWithTag("newButton").performClick()
        compose.onNodeWithTag("new-Note").performClick()
        compose.waitForTag("nameField")
        compose.onNodeWithTag("nameField").performTextReplacement(name)
        compose.onNodeWithTag("nameConfirm").performClick()
        compose.waitForTag("markdownEditor")

        compose.onNodeWithTag("noteMore").performClick()
        compose.waitForTag("noteTrash")
        compose.onNodeWithTag("noteTrash").performClick()
        compose.waitForNoTag("markdownEditor")
        compose.waitForTag("library")

        // Trash: the last row of Notes' home on a phone, the last place in the sidebar beside it.
        if (exists("bottomBar")) {
            compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
            compose.waitForTag("home-trash")
            compose.onNodeWithTag("home-trash").performScrollTo().performClick()
        } else {
            compose.openSidebar()
            compose.onNode(hasText(text(R.string.trash)) and hasAnyAncestor(hasTestTag("sidebar"))).performScrollTo().performClick()
        }
        compose.waitForTag("trash-$name")
        compose.onNodeWithTag("restore").performClick()
        compose.waitForNoTag("trash-$name")

        if (exists("bottomBar")) {
            compose.onNode(hasText(text(R.string.notes)) and hasAnyAncestor(hasTestTag("bottomBar"))).performClick()
        }
        compose.openAllNotes()
        compose.waitUntil(10_000) { compose.onAllNodes(hasTagStarting("item-$name")).fetchSemanticsNodes().isNotEmpty() }
    }
}
