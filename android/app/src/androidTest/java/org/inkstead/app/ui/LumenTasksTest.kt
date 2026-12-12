// SPDX-License-Identifier: GPL-3.0-or-later

package org.inkstead.app.ui

import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.assertIsOff
import androidx.compose.ui.test.assertIsOn
import androidx.compose.ui.test.hasContentDescription
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.assertTextContains
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performImeAction
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.ext.junit.runners.AndroidJUnit4
import java.time.LocalDate
import kotlinx.coroutines.runBlocking
import org.inkstead.app.R
import org.inkstead.app.design.InksteadTheme
import org.inkstead.app.knowledge.know
import org.inkstead.app.lumen.LumenArea
import org.inkstead.app.tasks.TasksScreen
import org.junit.After
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class LumenTasksTest {
    @get:Rule val compose = createComposeRule()
    private val library = FlowLibrary("lumen-tasks")

    @After
    fun cleanUp() = library.delete()

    private fun show(lumen: Boolean) {
        val settings = AppSettings.inMemory().also { it.lumen.set(LumenArea.Tasks, lumen) }
        compose.setContent {
            CompositionLocalProvider(LocalAppSettings provides settings, LocalNewAsFab provides true) {
                InksteadTheme { TasksScreen(library.repository, onOpenPath = { _, _ -> }) }
            }
        }
        compose.waitForTag("tasksScreen")
    }

    @Test
    fun flagOffKeepsTheOriginalHeaderAndDialog() {
        show(false)
        compose.onNodeWithTag("tasksSubtitle").assertIsDisplayed()
        compose.onNodeWithTag("lumenTasks").assertDoesNotExist()
        compose.onNodeWithTag("quickTaskText").assertDoesNotExist()
        compose.onNodeWithTag("newButton").performClick()
        compose.waitForTag("newTaskText")
    }

    @Test
    fun filtersFitWithoutHorizontalScrolling() {
        show(true)
        compose.waitForTag("lumenTasksEmpty")
        val pane = compose.onNodeWithTag("taskList").fetchSemanticsNode().boundsInRoot
        for (tag in listOf("filterSource", "filterFolder", "filterTag", "filterPriority", "showDone", "taskSort")) {
            val chip = compose.onNodeWithTag(tag, useUnmergedTree = true).fetchSemanticsNode()
            val left = chip.positionInRoot.x
            assertTrue(tag, left >= pane.left && left + chip.size.width <= pane.right)
        }
    }

    @Test
    fun quickAddAndCompletionUseTheSameLibrary() {
        show(true)
        compose.waitForTag("lumenTasksEmpty")
        compose.onNodeWithTag("quickTaskAdd").assertIsNotEnabled()
        val title = "Collect lab notes"
        compose.onNodeWithTag("quickTaskText").performTextInput(title)
        compose.onNodeWithTag("quickTaskText").performImeAction()
        compose.waitForText(title)
        compose.onNodeWithTag("showDone").performScrollTo().performClick()
        val checkbox = hasContentDescription(title)
        compose.onNode(checkbox and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, text(R.string.kb_task_open)))
            .assertIsOff().performClick()
        compose.waitForText(text(R.string.kb_checked_off))
        compose.onNode(checkbox and SemanticsMatcher.expectValue(SemanticsProperties.StateDescription, text(R.string.kb_task_done)))
            .assertIsOn()
    }

    @Test
    fun overdueHasWordsAndTheDateOpensThePicker() {
        val day = LocalDate.now().minusDays(1)
        runBlocking { library.repository.know { todoAdd("todo.txt", "Return library books due:$day") } }
        show(true)
        compose.waitForTag("editTask")
        compose.onNodeWithTag("editTask").assertTextContains(text(R.string.kb_overdue), substring = true).performScrollTo().performClick()
        compose.waitForTag("taskPicker")
    }
}
